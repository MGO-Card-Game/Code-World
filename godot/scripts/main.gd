extends Control

## Renders the active seat's RoomView and sends GameActions to its host.

const THEME_FACTORY = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")

const STATUS_LABELS := {
	"idle": "未连接",
	"connecting": "连接中…",
	"online": "服务器在线",
	"local": "本机对局",
	"offline": "连接已断开，正在等待重连",
}

const Board = preload("res://scripts/ui/mountain_board.gd")
const Roster = preload("res://scripts/ui/roster_panel.gd")
const Router = preload("res://scripts/ui/phase_overlay_router.gd")
const Playback = preload("res://scripts/anim/playback_controller.gd")
const EventAudio = preload("res://scripts/anim/event_audio.gd")
const Battle = preload("res://scripts/ui/battle_panel.gd")
const Outcome = preload("res://scripts/ui/outcome_overlay.gd")
const Trade = preload("res://scripts/ui/trade_overlay.gd")
const Modal = preload("res://scripts/ui/phase_modal.gd")
const MapEvent = preload("res://scripts/ui/map_event_overlay.gd")
const Inspect = preload("res://scripts/ui/inspect_overlay.gd")
const ShopCasino = preload("res://scripts/ui/shop_casino_overlay.gd")

@onready var connection_status: Label = $Margin/Root/Topbar/ConnectionStatus
@onready var notice: Label = $Margin/Root/Notice
@onready var lobby_panel: PanelContainer = $Margin/Root/Screens/Lobby
@onready var room_panel: PanelContainer = $Margin/Root/Screens/Room
@onready var game_panel: VBoxContainer = $Margin/Root/Screens/Game

@onready var player_name: LineEdit = $Margin/Root/Screens/Lobby/Margin/Content/PlayerName
@onready var capacity: OptionButton = $Margin/Root/Screens/Lobby/Margin/Content/CapacityRow/Capacity
@onready var room_code_input: LineEdit = $Margin/Root/Screens/Lobby/Margin/Content/RoomCode
@onready var create_button: Button = $Margin/Root/Screens/Lobby/Margin/Content/CreateRoom
@onready var join_button: Button = $Margin/Root/Screens/Lobby/Margin/Content/JoinRoom
@onready var solo_debug_button: Button = $Margin/Root/Screens/Lobby/Margin/Content/SoloDebug
@onready var local_button: Button = $Margin/Root/Screens/Lobby/Margin/Content/LocalGame

@onready var waiting_code: Label = $Margin/Root/Screens/Room/Margin/Content/Code
@onready var waiting_members: VBoxContainer = $Margin/Root/Screens/Room/Margin/Content/Members
@onready var start_button: Button = $Margin/Root/Screens/Room/Margin/Content/StartGame

@onready var topbar: HBoxContainer = $Margin/Root/Topbar
@onready var turn_label: Label = $Margin/Root/Screens/Game/StatusBar/Margin/Content/Info/Turn
@onready var game_room_code: Label = $Margin/Root/Screens/Game/StatusBar/Margin/Content/Info/RoomCode
@onready var game_connection: Label = $Margin/Root/Screens/Game/StatusBar/Margin/Content/Connection
@onready var game_leave: Button = $Margin/Root/Screens/Game/StatusBar/Margin/Content/Leave
@onready var roster: Roster = $Margin/Root/Screens/Game/Body/RosterCard
@onready var board: Board = $Margin/Root/Screens/Game/Body/BoardCard/Margin/Board
@onready var router: Router = $Margin/Root/Screens/Game/ActionDock
@onready var overlay_host: ColorRect = $OverlayHost
@onready var debug_seat: Label = $OverlayHost/DebugSeat
@onready var battle_panel: Battle = $OverlayHost/BattlePanel
@onready var outcome_overlay: Outcome = $OverlayHost/OutcomeOverlay
@onready var trade_overlay: Trade = $OverlayHost/TradeOverlay
@onready var shop_casino_overlay: ShopCasino = $OverlayHost/ShopCasinoOverlay
@onready var map_event_overlay: MapEvent = $OverlayHost/MapEventOverlay
@onready var inspect_overlay: Inspect = $OverlayHost/InspectOverlay
@onready var decision_modals: Array[Modal] = [outcome_overlay, trade_overlay, shop_casino_overlay, map_event_overlay]

var _minimized_decision_key := ""
var _current_room: Dictionary = {}
var playback := Playback.new()
var event_audio := EventAudio.new()


const SMALL_WINDOW := Vector2i(960, 540)


## The canvas is drawn at low resolution and scaled by a whole number. Godot keeps the
## base size and letterboxes the remainder, so grow the canvas to cover the window.
func _fill_window() -> void:
	var window := get_window()
	var base := Vector2i(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"),
	)
	var factor := maxi(1, mini(window.size.x / base.x, window.size.y / base.y))
	var canvas := (window.size / factor).max(base)
	if window.content_scale_size != canvas:
		window.content_scale_size = canvas


## The default window is 1920×1080 (2×); screens that cannot hold it start at 1×.
func _fit_window() -> void:
	var window := get_window()
	if DisplayServer.get_name() == "headless" or window.mode != Window.MODE_WINDOWED:
		return
	var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
	var title_bar := 48
	if window.size.x > usable.size.x or window.size.y + title_bar > usable.size.y:
		window.size = SMALL_WINDOW
		window.position = usable.position + (usable.size - SMALL_WINDOW) / 2


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		var window := get_window()
		window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		get_viewport().set_input_as_handled()


func _ready() -> void:
	add_child(event_audio)
	playback.queue.restarted.connect(event_audio.reset)
	_fit_window()
	_fill_window()
	theme = THEME_FACTORY.build()
	_apply_surface_styles()
	capacity.add_item("2 人", 2)
	capacity.add_item("3 人", 3)
	capacity.add_item("4 人", 4)
	capacity.select(2)
	player_name.text = GameClient.load_player_name()

	create_button.pressed.connect(_on_create_room)
	solo_debug_button.pressed.connect(_on_solo_debug)
	local_button.pressed.connect(GameClient.start_local_game)
	join_button.pressed.connect(_on_join_room)
	start_button.pressed.connect(GameClient.start_game)
	$Margin/Root/Screens/Room/Margin/Content/LeaveRoom.pressed.connect(_on_leave_room)
	game_leave.pressed.connect(_on_leave_room)
	$Margin/Root/Screens/Game/StatusBar/Margin/Content/BrandIcon.texture = Sprites.scaled("crown", 24)
	board.region_tabs = $Margin/Root/Screens/Game/StatusBar/Margin/Content/RegionTabs
	roster.card_peeked.connect(router.show_card_detail)
	router.skip_requested.connect(_skip_playback)
	battle_panel.skip_requested.connect(_skip_playback)
	outcome_overlay.skip_requested.connect(_skip_playback)
	trade_overlay.skip_requested.connect(_skip_playback)
	battle_panel.action_requested.connect(router.dispatch_action)
	outcome_overlay.action_requested.connect(router.dispatch_action)
	trade_overlay.action_requested.connect(router.dispatch_action)
	shop_casino_overlay.action_requested.connect(router.dispatch_action)
	map_event_overlay.action_requested.connect(router.dispatch_action)
	map_event_overlay.skip_requested.connect(_skip_playback)
	inspect_overlay.action_requested.connect(router.dispatch_action)
	inspect_overlay.close_requested.connect(_close_inspect)
	inspect_overlay.restore_requested.connect(_restore_decision)
	router.restore_requested.connect(_restore_decision)
	for modal: Modal in decision_modals:
		modal.minimize_requested.connect(_minimize_decision.bind(modal))
	roster.player_inspected.connect(_open_resources)
	roster.scroll_configure_requested.connect(func(id: String) -> void: _open_resources(_current_room.seat, id))
	board.boss_inspected.connect(_open_boss)
	router.camp_shop_requested.connect(_set_camp_shop_open.bind(true))
	shop_casino_overlay.camp_exit_requested.connect(_set_camp_shop_open.bind(false))

	GameClient.status_changed.connect(_on_status_changed)
	GameClient.room_changed.connect(_on_room_changed)
	GameClient.error_received.connect(_show_notice)
	GameClient.room_closed.connect(_on_room_closed)
	_on_status_changed(GameClient.status)
	_show_lobby()


func _apply_surface_styles() -> void:
	RenderingServer.set_default_clear_color(THEME_FACTORY.CLEAR_BACKGROUND)
	$Background.texture.gradient.colors = PackedColorArray(THEME_FACTORY.BACKGROUND_GRADIENT)
	$TopGlow.color = THEME_FACTORY.TOP_GLOW
	$OverlayHost.color = THEME_FACTORY.OVERLAY_DIM
	$Margin/Root/Topbar/BrandMark.add_theme_stylebox_override(
		"panel",
		THEME_FACTORY.panel_style(THEME_FACTORY.BRAND_FRAME, true),
	)
	$Margin/Root/Screens/Game/StatusBar.add_theme_stylebox_override(
		"panel",
		THEME_FACTORY.panel_style(THEME_FACTORY.STATUS_FRAME, false),
	)
	$Margin/Root/Screens/Game/Body/BoardCard.add_theme_stylebox_override(
		"panel",
		THEME_FACTORY.panel_style(THEME_FACTORY.BOARD_FRAME, false),
	)
	$Margin/Root/Screens/Game/ActionDock.add_theme_stylebox_override(
		"panel",
		THEME_FACTORY.panel_style(THEME_FACTORY.DOCK_FRAME, true),
	)


func _on_create_room() -> void:
	_clear_notice()
	var selected_capacity := capacity.get_item_id(capacity.selected)
	GameClient.create_room(player_name.text, selected_capacity)


func _on_join_room() -> void:
	_clear_notice()
	var code := room_code_input.text.strip_edges().to_upper()
	if code.length() != 5:
		_show_notice("请输入 5 位房间码")
		return
	GameClient.join_room(code, player_name.text)


func _on_solo_debug() -> void:
	_clear_notice()
	GameClient.create_room(player_name.text, 2, true)


func _on_leave_room() -> void:
	GameClient.leave_room()
	_current_room = {}
	_show_lobby()


func _on_status_changed(next_status: String) -> void:
	connection_status.text = str(STATUS_LABELS.get(next_status, next_status))
	game_connection.text = connection_status.text
	game_connection.visible = next_status not in ["online", "local"]
	create_button.disabled = next_status == "connecting"
	join_button.disabled = next_status == "connecting"
	solo_debug_button.disabled = next_status == "connecting"
	local_button.disabled = next_status == "connecting"


func _on_room_changed(next_room: Dictionary) -> void:
	_clear_notice()
	if next_room.get("seat") != _current_room.get("seat"):
		event_audio.reset()
		inspect_overlay.dismiss()
		_minimized_decision_key = ""
		var incoming = next_room.get("state")
		playback.change_viewer(incoming.get("lastEvents", []) if incoming is Dictionary else [])
		if next_room.get("soloDebug", false):
			shop_casino_overlay.close_camp_shop()
	if next_room.get("code") != _current_room.get("code"):
		_reset_presentation()
		board.reset_selection()
		router.reset_phase()
	_current_room = next_room
	var state = next_room.get("state")
	if state is Dictionary:
		playback.sync_state(state)
		_show_game(state as Dictionary)
	else:
		_show_waiting_room()


func _on_room_closed(reason: String) -> void:
	_current_room = {}
	_show_lobby()
	_show_notice(reason)


func _show_lobby() -> void:
	_reset_presentation()
	topbar.visible = true
	lobby_panel.visible = true
	room_panel.visible = false
	game_panel.visible = false


func _show_waiting_room() -> void:
	_reset_presentation()
	topbar.visible = true
	lobby_panel.visible = false
	room_panel.visible = true
	game_panel.visible = false
	waiting_code.text = str(_current_room.get("code", "-----"))

	var members = _current_room.get("members", [])
	while waiting_members.get_child_count() > members.size():
		var last := waiting_members.get_child(-1)
		waiting_members.remove_child(last)
		last.queue_free()
	for index in members.size():
		var member: Dictionary = members[index]
		var row: Label
		if index == waiting_members.get_child_count():
			row = Label.new()
			row.add_theme_font_size_override("font_size", THEME_FACTORY.FONT_SIZE)
			waiting_members.add_child(row)
		else:
			row = waiting_members.get_child(index)
		var crown := "房主 · " if str(member.get("seat", "")) == str(_current_room.get("hostSeat", "")) else ""
		var connection := "在线" if bool(member.get("connected", false)) else "掉线"
		row.text = "%s%s  ·  %s" % [crown, str(member.get("name", "旅者")), connection]

	var viewer_is_host := str(_current_room.get("seat", "")) == str(_current_room.get("hostSeat", ""))
	var everyone_online := true
	for member in members:
		if member is Dictionary and not bool(member.get("connected", false)):
			everyone_online = false
	start_button.visible = viewer_is_host
	start_button.disabled = members.size() < 2 or not everyone_online


func _process(delta: float) -> void:
	# Polled because Window.size_changed stays silent when only the integer factor's
	# remainder changes, e.g. 960×540 to 1280×720.
	_fill_window()
	if playback.is_playing():
		if playback.advance(delta * 1000.0):
			_show_game(_current_room.state)
		else:
			var progress := playback.queue.progress()
			board.animate(progress)
			battle_panel.animate(playback.queue.current_event(), progress)
			event_audio.present(playback.queue.current_event(), progress)


func _skip_playback() -> void:
	var events := playback.queue.pending_events()
	events.push_front(playback.queue.current_event())
	var destination := board.region_after_skip(events)
	if playback.drain():
		event_audio.reset()
		_show_game(_current_room.state, destination)


func _show_game(state: Dictionary, board_region := "") -> void:
	# 对局界面自带标题栏
	topbar.visible = false
	lobby_panel.visible = false
	room_panel.visible = false
	game_panel.visible = true
	var players: Dictionary = state.get("players", {})
	var active_player_id := str(state.get("activePlayerId", ""))
	var active_player: Dictionary = players.get(active_player_id, {})
	turn_label.text = "第 %d 回合 · %s" % [int(state.get("turn", 0)), str(active_player.get("name", "旅者"))]
	var viewer: String = _current_room.get("seat", "")
	var solo_debug: bool = _current_room.get("soloDebug", false)
	debug_seat.visible = solo_debug
	if solo_debug:
		var mode := "本机双席" if _current_room.get("localFirstBattle", false) else "单人调试"
		debug_seat.text = "%s · %s席 %s" % [mode, "一" if viewer == "player1" else "二", players[viewer].name]
		game_room_code.text = debug_seat.text
	else:
		game_room_code.text = "房间 %s" % str(_current_room.get("code", "-----"))
	roster.set_game_state(state, viewer, playback)
	roster.journal.set_game_state(state, str(_current_room.get("code", "")), viewer, playback)
	board.set_game_state(state, board_region, playback)
	router.set_game_state(state, viewer, playback)
	if _current_room.get("localFirstBattle", false) and state.turn == 2 and state.phase.kind == "awaitingRoll":
		router.guidance.text = "首战完成 · 已交接回合"
	battle_panel.set_game_state(state, viewer, playback)
	outcome_overlay.set_game_state(state, viewer, playback, router, solo_debug or viewer == _current_room.get("hostSeat", ""))
	trade_overlay.set_game_state(state, viewer, playback)
	shop_casino_overlay.set_game_state(state, viewer, playback)
	map_event_overlay.set_game_state(state, viewer, playback, router)
	_sync_overlay_visibility(state, viewer)
	event_audio.present(playback.queue.current_event(), playback.queue.progress())


func _sync_overlay_visibility(state: Dictionary, viewer: String) -> void:
	var pending_key := ""
	var restore_label := ""
	var decision_open := battle_panel.visible
	for modal: Modal in decision_modals:
		var label: String = "" if modal.phase_key.is_empty() else Router.RESTORE_LABELS.get(modal.phase_key[0], "")
		modal.minimize.visible = not label.is_empty()
		if not label.is_empty():
			pending_key = JSON.stringify(modal.phase_key)
			if pending_key == _minimized_decision_key:
				if modal.visible:
					restore_label = label
				modal.hide()
		decision_open = decision_open or modal.visible
	if pending_key != _minimized_decision_key:
		_minimized_decision_key = ""
	router.restore.text = restore_label
	router.restore.visible = not restore_label.is_empty()
	if inspect_overlay.visible and (decision_open or state.phase.kind == "scrollTargetChoice"):
		inspect_overlay.dismiss()
	inspect_overlay.sync(state, viewer, playback, router.restore.visible)
	_set_overlay_visible(decision_open or inspect_overlay.visible)


func _minimize_decision(modal: Modal) -> void:
	if modal.minimize.is_visible_in_tree():
		_minimized_decision_key = JSON.stringify(modal.phase_key)
		_show_game(_current_room.state)


func _restore_decision() -> void:
	if _minimized_decision_key.is_empty():
		return
	_minimized_decision_key = ""
	inspect_overlay.dismiss()
	_show_game(_current_room.state)


func _can_inspect() -> bool:
	return game_panel.visible and not overlay_host.visible and _current_room.state.phase.kind != "scrollTargetChoice"


func _open_resources(player_id: String, selected_id := "") -> void:
	if _can_inspect():
		inspect_overlay.open_resources(player_id, selected_id)
		_set_overlay_visible(true)


func _open_boss(region_id: String) -> void:
	if _can_inspect():
		inspect_overlay.open_boss(region_id)
		_set_overlay_visible(true)


func _close_inspect() -> void:
	inspect_overlay.dismiss()
	_show_game(_current_room.state)


func _set_camp_shop_open(open: bool) -> void:
	if open:
		shop_casino_overlay.open_camp_shop(_current_room.state)
	else:
		shop_casino_overlay.close_camp_shop()
	_show_game(_current_room.state)


func _set_overlay_visible(is_open: bool) -> void:
	overlay_host.visible = is_open
	$Margin.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if is_open else Control.FOCUS_BEHAVIOR_INHERITED


func _reset_presentation() -> void:
	event_audio.reset()
	_minimized_decision_key = ""
	roster.journal.reset()
	router.show_card_detail("")
	inspect_overlay.dismiss()
	router.restore.hide()
	playback.reset()
	map_event_overlay.set_game_state({}, "", playback, router)
	battle_panel.set_game_state({}, "", playback)
	outcome_overlay.set_game_state({}, "", playback, router)
	trade_overlay.set_game_state({}, "", playback)
	shop_casino_overlay.set_game_state({}, "", playback)
	_set_overlay_visible(false)


func _show_notice(message: String) -> void:
	notice.text = message
	notice.visible = not message.is_empty()


func _clear_notice() -> void:
	notice.visible = false
	notice.text = ""
