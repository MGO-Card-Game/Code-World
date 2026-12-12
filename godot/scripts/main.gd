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
const Catalog = preload("res://scripts/data/content_catalog.gd")
const Inspect = preload("res://scripts/ui/inspect_overlay.gd")
const ShopCasino = preload("res://scripts/ui/shop_casino_overlay.gd")
const Scenery = preload("res://scripts/ui/lobby_scenery.gd")
const Lobby = preload("res://scripts/ui/lobby_screen.gd")
const WaitingRoom = preload("res://scripts/ui/waiting_room_panel.gd")

@onready var lobby_scenery: Scenery = $LobbyScenery
@onready var top_glow: ColorRect = $TopGlow
@onready var status_row: HBoxContainer = $StatusRow
@onready var status_chip: PanelContainer = $StatusRow/StatusChip
@onready var status_dot: ColorRect = $StatusRow/StatusChip/Row/Dot
@onready var connection_status: Label = $StatusRow/StatusChip/Row/ConnectionStatus
@onready var notice_banner: PanelContainer = $NoticeBanner
@onready var notice: Label = $NoticeBanner/Notice
@onready var lobby_panel: Lobby = $Margin/Root/Screens/Lobby
@onready var room_panel: WaitingRoom = $Margin/Root/Screens/Room
@onready var game_panel: Control = $Game

var player_name: LineEdit
var room_code_input: LineEdit
var create_button: Button
var join_button: Button
var solo_debug_button: Button
var local_button: Button
var waiting_code: Label
var waiting_members: HBoxContainer
var start_button: Button

@onready var turn_label: Label = $Game/Header/Turn
@onready var game_room_code: Label = $Game/Header/RoomCode
@onready var game_connection: Label = $Game/Header/Connection
@onready var game_leave: Button = $Game/Header/Leave
@onready var region_title: Button = $Game/Header/Region/Title
@onready var region_prev: Button = $Game/Header/Region/Previous
@onready var region_next: Button = $Game/Header/Region/Next
@onready var journal_toggle: Button = $Game/Header/JournalToggle
@onready var roster: Roster = $Game/Roster
@onready var board: Board = $Game/Board
@onready var router: Router = $Game/ActionDock
@onready var overlay_host: ColorRect = $OverlayHost
@onready var debug_seat: Label = $OverlayHost/DebugSeat
@onready var battle_panel: Battle = $OverlayHost/BattlePanel
@onready var outcome_overlay: Outcome = $OverlayHost/OutcomeOverlay
@onready var trade_overlay: Trade = $OverlayHost/TradeOverlay
@onready var shop_casino_overlay: ShopCasino = $OverlayHost/ShopCasinoOverlay
@onready var map_event_overlay: MapEvent = $OverlayHost/MapEventOverlay
@onready var inspect_overlay: Inspect = $OverlayHost/InspectOverlay
@onready var decision_modals: Array[Modal] = [outcome_overlay, trade_overlay, shop_casino_overlay, map_event_overlay]

var _inspect_battle_instance := -1
var _space_fast := false
var _minimized_decision_key := ""
var _current_room: Dictionary = {}
var _notice_timeout := -1.0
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


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_SPACE:
		if not event.pressed and _space_fast:
			_space_fast = false
			get_viewport().set_input_as_handled()
			return
		if playback.is_playing() and is_instance_valid(battle_panel) and battle_panel.is_visible_in_tree() and not inspect_overlay.visible:
			_space_fast = event.pressed
			get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and inspect_overlay.is_visible_in_tree():
		_close_inspect()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and (outcome_overlay.skip.is_visible_in_tree() or map_event_overlay.skip.is_visible_in_tree()):
		_skip_playback()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and game_panel.visible and not overlay_host.visible:
		if playback.is_playing():
			_skip_playback()
			get_viewport().set_input_as_handled()
			return
		if journal_toggle.button_pressed or region_title.button_pressed:
			_close_map_tools()
			get_viewport().set_input_as_handled()
			return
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

	player_name = lobby_panel.player_name
	room_code_input = lobby_panel.room_code_input
	create_button = lobby_panel.create_button
	join_button = lobby_panel.join_button
	solo_debug_button = lobby_panel.solo_debug_button
	local_button = lobby_panel.local_button
	waiting_code = room_panel.code_label
	waiting_members = room_panel.members_row
	start_button = room_panel.start_button

	lobby_panel.set_player_name(GameClient.load_player_name())
	var muted := GameClient.load_muted()
	lobby_panel.set_muted(muted)
	_apply_mute(muted)
	lobby_scenery.traveler_count = lobby_panel.selected_capacity()

	lobby_panel.create_requested.connect(_on_create_room)
	lobby_panel.player_name_saved.connect(GameClient.save_player_name)
	lobby_panel.join_requested.connect(_on_join_room)
	lobby_panel.local_requested.connect(GameClient.start_local_game)
	lobby_panel.solo_debug_requested.connect(_on_solo_debug)
	lobby_panel.capacity_changed.connect(_on_capacity_changed)
	lobby_panel.mute_toggled.connect(_on_mute_toggled)
	room_panel.start_requested.connect(GameClient.start_game)
	room_panel.leave_requested.connect(_on_leave_room)
	room_panel.copy_code_requested.connect(_on_copy_room_code)
	game_leave.pressed.connect(_on_leave_room)
	board.region_tabs = $Game/RegionTabs
	board.region_changed.connect(func(region_name: String) -> void: region_title.text = region_name)
	board.region_chosen.connect(_close_map_tools)
	board.gui_input.connect(_on_ground_input)
	region_prev.pressed.connect(_cycle_region.bind(-1))
	region_next.pressed.connect(_cycle_region.bind(1))
	region_title.toggled.connect(_toggle_map_tool.bind(region_title))
	journal_toggle.icon = Sprites.scaled("scroll", 24)
	journal_toggle.toggled.connect(_toggle_map_tool.bind(journal_toggle))
	roster.card_peeked.connect(_show_card_detail)
	router.skip_requested.connect(_skip_playback)
	battle_panel.speed.button_pressed = GameClient.load_fast_battle()
	battle_panel.speed.toggled.connect(GameClient.save_fast_battle)
	battle_panel.inspected.connect(_inspect_combatant)
	get_window().focus_exited.connect(func() -> void: _space_fast = false)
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
	top_glow.color = THEME_FACTORY.TOP_GLOW
	$OverlayHost.color = THEME_FACTORY.OVERLAY_DIM
	# 棋盘和战斗正文用平涂字色，带硬阴影的标题和卡名各自指定偏移。
	var plain_body := Theme.new()
	plain_body.set_color("font_shadow_color", &"Label", Color.TRANSPARENT)
	game_panel.theme = plain_body
	battle_panel.theme = plain_body
	for button: Button in [region_prev, region_title, region_next, journal_toggle, game_leave]:
		THEME_FACTORY.style_map_button(button, THEME_FACTORY.TEXT if button == region_title else THEME_FACTORY.MUTED)
	for label: Label in [game_room_code, game_connection, turn_label]:
		THEME_FACTORY.apply_text_shadow(label, 1)
	var chip_style := THEME_FACTORY.flat_box(THEME_FACTORY.LOBBY_CHIP_BG, THEME_FACTORY.LOBBY_CHIP_LINE, THEME_FACTORY.UNIT, 4)
	chip_style.content_margin_left = 8
	chip_style.content_margin_right = 8
	status_chip.add_theme_stylebox_override("panel", chip_style)
	notice_banner.add_theme_stylebox_override("panel", THEME_FACTORY.pixel_box(THEME_FACTORY.TOAST_ERR_BG, THEME_FACTORY.TOAST_ERR_LINE, 6))


func _cycle_region(step: int) -> void:
	board.cycle_region(step)
	_close_map_tools()


func _toggle_map_tool(open: bool, source: Button) -> void:
	if open:
		var other := journal_toggle if source == region_title else region_title
		other.set_pressed_no_signal(false)
	_sync_map_center()


func _close_map_tools() -> void:
	journal_toggle.set_pressed_no_signal(false)
	region_title.set_pressed_no_signal(false)
	_sync_map_center()


func _on_ground_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_close_map_tools()


func _show_card_detail(detail: String) -> void:
	router.show_card_detail(detail)
	_sync_map_center()


## 掷骰时只清空棋盘中央的其他内容，保留顶部信息、四角旅者和手牌。
func _sync_map_center() -> void:
	var playing := playback.is_playing()
	var modal_open := overlay_host.visible and not inspect_overlay.visible
	var receiving := outcome_overlay.showing_rewards() or map_event_overlay.showing_rewards() or shop_casino_overlay.showing_rewards()
	# 领奖卡面和操作按钮下方不再重复显示刚发放的手牌。收起结果即恢复原页。
	roster.hand_list.visible = not receiving
	var locked := playing or router.choices.visible or modal_open
	for button: Button in [journal_toggle, region_title, region_prev, region_next]:
		button.disabled = locked
	if locked:
		journal_toggle.set_pressed_no_signal(false)
		region_title.set_pressed_no_signal(false)
	roster.journal.visible = journal_toggle.button_pressed
	board.region_tabs.visible = region_title.button_pressed
	var reading := roster.journal.visible or board.region_tabs.visible
	router.extras.visible = not modal_open and not board.region_tabs.visible and not board.rolling_own_die()
	var roll_event: bool = playback.queue.current_event().get("type") == "movementRolled"
	# 领奖背景透明，收起下层重复的阶段标题、旁白和位置，最小化后恢复。
	router.sync_info(modal_open or reading or board.travel.visible or roll_event, board.is_preview())
	board.set_center_occupied(modal_open or reading or router.info.visible or router.movement_die.visible)


func _on_create_room(name_text: String, selected_capacity: int) -> void:
	_clear_notice()
	GameClient.create_room(name_text, selected_capacity)


func _on_join_room(raw_code: String, name_text: String) -> void:
	_clear_notice()
	var code := raw_code.strip_edges().to_upper()
	if code.length() != 5:
		_show_notice("请输入 5 位房间码")
		return
	GameClient.join_room(code, name_text)


func _on_solo_debug() -> void:
	_clear_notice()
	GameClient.create_room(player_name.text, 2, true)


func _on_capacity_changed(selected_capacity: int) -> void:
	lobby_scenery.traveler_count = selected_capacity


func _on_mute_toggled(muted: bool) -> void:
	GameClient.save_muted(muted)
	_apply_mute(muted)


func _apply_mute(muted: bool) -> void:
	event_audio.volume_linear = 0.0 if muted else 1.0


func _on_copy_room_code(code: String) -> void:
	if code.is_empty() or code == "-----":
		return
	DisplayServer.clipboard_set(code)
	_show_notice("已复制房间码 %s" % code, true, 2.4)


func _on_leave_room() -> void:
	GameClient.leave_room()
	_current_room = {}
	_show_lobby()


func _on_status_changed(next_status: String) -> void:
	status_chip.visible = next_status != "idle"
	connection_status.text = str(STATUS_LABELS.get(next_status, next_status))
	status_dot.color = THEME_FACTORY.STATUS_DOTS.get(next_status, THEME_FACTORY.MUTED)
	connection_status.add_theme_color_override("font_color", THEME_FACTORY.STATUS_TEXTS.get(next_status, THEME_FACTORY.TEXT))
	game_connection.text = "已断线，等待重连" if next_status == "offline" else connection_status.text
	game_connection.tooltip_text = connection_status.text
	game_connection.visible = next_status not in ["online", "local"]
	lobby_panel.set_busy(next_status == "connecting")


func _on_room_changed(next_room: Dictionary) -> void:
	_clear_notice()
	if next_room.get("seat") != _current_room.get("seat"):
		event_audio.reset()
		_close_map_tools()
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
	lobby_scenery.visible = true
	lobby_scenery.show_camp = true
	top_glow.visible = false
	status_row.visible = true
	lobby_panel.visible = true
	room_panel.visible = false
	game_panel.visible = false


func _show_waiting_room() -> void:
	_reset_presentation()
	lobby_scenery.visible = true
	lobby_scenery.show_camp = false
	top_glow.visible = false
	status_row.visible = true
	lobby_panel.visible = false
	room_panel.visible = true
	game_panel.visible = false
	room_panel.sync_room(_current_room)


func _process(delta: float) -> void:
	# Polled because Window.size_changed stays silent when only the integer factor's
	# remainder changes, e.g. 960×540 to 1280×720.
	_fill_window()
	if _notice_timeout > 0.0:
		_notice_timeout -= delta
		if _notice_timeout <= 0.0:
			_clear_notice()
	if playback.is_playing():
		if _advance_playback(delta * 1000.0):
			_show_game(_current_room.state)
		else:
			var progress := playback.queue.progress()
			board.animate(progress)
			roster.animate(progress)
			battle_panel.animate(playback.queue.current_event(), progress)
			_present_audio()


func _advance_playback(delta_ms: float) -> bool:
	if not _space_fast and not battle_panel.speed.button_pressed:
		return playback.advance(delta_ms)
	var changed := false
	# A long frame can cross from combat to the map. Charge time at each event's own rate.
	while delta_ms > 0 and playback.is_playing():
		var rate := 1.0 if playback.lingering_battle.is_empty() else 2.0
		var step := minf(delta_ms, float(playback.queue.remaining_ms()) / rate)
		changed = playback.advance(step * rate) or changed
		delta_ms -= step
	return changed


func _present_audio() -> void:
	event_audio.present(playback.queue.current_event(), playback.queue.progress(), battle_panel.visible, battle_panel.viewer_side)


func _skip_playback() -> void:
	battle_panel.dismiss_opening_names()
	var events := playback.queue.pending_events()
	events.push_front(playback.queue.current_event())
	var destination := board.region_after_skip(events)
	if playback.drain():
		event_audio.reset()
		_show_game(_current_room.state, destination)
		roster.finish_handoff()
		for modal in [outcome_overlay, map_event_overlay, shop_casino_overlay]:
			modal.loot.finish_reveal()


## 回合数和席位标记优先保留。昵称按当前字体宽度截断，悬停可看原文。
func _update_turn_label(turn: int, nickname: String, mine: bool, first_battle_done: bool) -> void:
	var prefix := "第 %d 回合 · " % turn
	var suffix := ("（你）" if mine else "") + (" · 首战完成" if first_battle_done else "")
	THEME_FACTORY.fit_player_name(turn_label, prefix, nickname, suffix, turn_label.size.x)


func _show_game(state: Dictionary, board_region := "") -> void:
	lobby_scenery.visible = false
	top_glow.visible = false
	status_row.visible = false
	lobby_panel.visible = false
	room_panel.visible = false
	game_panel.visible = true
	var players: Dictionary = state.get("players", {})
	var active_player_id := str(state.get("activePlayerId", ""))
	var active_player: Dictionary = players.get(active_player_id, {})
	var viewer: String = _current_room.get("seat", "")
	var first_battle_done: bool = _current_room.get("localFirstBattle", false) and state.turn == 2 and state.phase.kind == "awaitingRoll"
	_update_turn_label(int(state.get("turn", 0)), active_player.get("name", "旅者"), viewer == active_player_id, first_battle_done)
	var solo_debug: bool = _current_room.get("soloDebug", false)
	debug_seat.visible = solo_debug
	battle_panel.reserve_seat_banner(solo_debug)
	if solo_debug:
		var local: bool = _current_room.get("localFirstBattle", false)
		var seat_name := "%s席 %s" % ["一" if viewer == "player1" else "二", players[viewer].name]
		debug_seat.text = "%s · %s" % ["本机双席" if local else "单人调试", seat_name]
		game_room_code.text = "%s · %s" % ["本机" if local else "调试", seat_name]
	else:
		game_room_code.text = "房间 %s" % str(_current_room.get("code", "-----"))
	game_room_code.tooltip_text = debug_seat.text if solo_debug else game_room_code.text
	var map_view := playback.map_view(state)
	roster.set_game_state(map_view, viewer, playback)
	roster.journal.set_game_state(state, str(_current_room.get("code", "")), viewer, playback)
	board.set_game_state(map_view, board_region, playback, viewer)
	var had_choices := router.choices.visible
	router.set_game_state(state, viewer, playback)
	if inspect_overlay.visible and router.choices.visible and not had_choices:
		inspect_overlay.dismiss()
	if first_battle_done:
		router.guidance.text = "首战完成 · 已交接回合"
	battle_panel.set_game_state(state, viewer, playback)
	outcome_overlay.set_game_state(state, viewer, playback, router, solo_debug or viewer == _current_room.get("hostSeat", ""))
	trade_overlay.set_game_state(state, viewer, playback)
	shop_casino_overlay.set_game_state(state, viewer, playback)
	map_event_overlay.set_game_state(state, viewer, playback, router)
	_sync_overlay_visibility(state, viewer)
	_sync_map_center()
	_present_audio()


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
	var battle_detail := battle_panel.visible and _inspect_battle_instance == playback.battle_instance
	if inspect_overlay.visible and ((_inspect_battle_instance >= 0 and not battle_detail) or (decision_open and not battle_detail) or state.phase.kind == "scrollTargetChoice"):
		inspect_overlay.dismiss()
	if not inspect_overlay.visible:
		_inspect_battle_instance = -1
	if not battle_panel.visible:
		_space_fast = false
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


func _inspect_combatant(side: String) -> void:
	var battle := playback.lingering_battle
	if not battle_panel.is_visible_in_tree() or inspect_overlay.visible or battle.is_empty():
		return
	var player_id: String = battle.get(side + "PlayerId", "")
	if not player_id.is_empty():
		inspect_overlay.open_resources(player_id)
	elif battle.kind == "boss":
		var region_id: String = battle.get("stageId", "")
		if region_id.is_empty():
			for region: Dictionary in _current_room.state.map.regions:
				if region.bossEnemyId == battle.enemyId:
					region_id = region.id
					break
		inspect_overlay.open_boss(region_id)
	else:
		inspect_overlay.open_enemy(Catalog.enemy_info(battle.enemyId), battle.enemyId)
	_inspect_battle_instance = playback.battle_instance
	_set_overlay_visible(true)
	inspect_overlay.close_button.grab_focus()


func _can_inspect() -> bool:
	return game_panel.visible and not overlay_host.visible and not board.rolling_own_die() \
		and _current_room.state.phase.kind != "scrollTargetChoice"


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
	battle_panel.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if inspect_overlay.visible else Control.MOUSE_BEHAVIOR_INHERITED
	battle_panel.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if inspect_overlay.visible else Control.FOCUS_BEHAVIOR_INHERITED
	$Margin.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if is_open else Control.FOCUS_BEHAVIOR_INHERITED
	game_panel.focus_behavior_recursive = $Margin.focus_behavior_recursive


func _reset_presentation() -> void:
	_space_fast = false
	_inspect_battle_instance = -1
	event_audio.reset()
	_minimized_decision_key = ""
	roster.journal.reset()
	roster.reset_seating()
	router.show_card_detail("")
	_close_map_tools()
	inspect_overlay.dismiss()
	router.restore.hide()
	playback.reset()
	map_event_overlay.set_game_state({}, "", playback, router)
	battle_panel.set_game_state({}, "", playback)
	outcome_overlay.set_game_state({}, "", playback, router)
	trade_overlay.set_game_state({}, "", playback)
	shop_casino_overlay.set_game_state({}, "", playback)
	_set_overlay_visible(false)


func _show_notice(message: String, info := false, auto_clear := -1.0) -> void:
	notice.text = message
	var has_message := not message.is_empty()
	notice.visible = has_message
	notice_banner.visible = has_message
	_notice_timeout = auto_clear if has_message else -1.0
	if has_message:
		var fill := THEME_FACTORY.TOAST_INFO_BG if info else THEME_FACTORY.TOAST_ERR_BG
		var line := THEME_FACTORY.TOAST_INFO_LINE if info else THEME_FACTORY.TOAST_ERR_LINE
		var style := THEME_FACTORY.pixel_box(fill, line, 6)
		style.content_margin_left = 12
		style.content_margin_right = 12
		notice_banner.add_theme_stylebox_override("panel", style)
		notice.add_theme_color_override("font_color", THEME_FACTORY.HEALING if info else THEME_FACTORY.DANGER)


func _clear_notice() -> void:
	_notice_timeout = -1.0
	notice_banner.visible = false
	notice.visible = false
	notice.text = ""
