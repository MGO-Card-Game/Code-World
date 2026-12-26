extends Node

## _input 只观察输入方式。快捷键仍由主场景按原顺序交给本节点处理。
signal menu_requested(open: bool)
signal debug_requested
signal skip_requested
signal selection_cleared
signal fullscreen_requested

const Client = preload("res://scripts/client/net/game_client.gd")
const Overlays = preload("res://scripts/client/app/overlay_coordinator.gd")
const Board = preload("res://scripts/client/ui/board/mountain_board.gd")
const BoardControls = preload("res://scripts/client/ui/board/board_controls.gd")
const Roster = preload("res://scripts/client/ui/board/roster_panel.gd")
const Router = preload("res://scripts/client/ui/overlays/phase_overlay_router.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const MapUse = preload("res://scripts/client/ui/board/map_scroll_use.gd")
const LocalMenu = preload("res://scripts/client/ui/lobby/local_game_menu.gd")

var client: Client
var playback: Playback
var game_panel: Control
var board: Board
var roster: Roster
var router: Router
var overlay_host: Overlays
var board_controls: BoardControls
var game_menu: Button
var room_actions: Control
var local_menu: LocalMenu
var space_fast := false
var _using_pointer := false
var _read_room: Callable
var room: Dictionary:
	get: return _read_room.call()


func bind_game(game_client: Client, read_room: Callable, controller: Playback, game: Control,
		map_board: Board, players: Roster, actions: Router, overlays: Overlays) -> void:
	client = game_client
	_read_room = read_room
	playback = controller
	game_panel = game
	board = map_board
	roster = players
	router = actions
	overlay_host = overlays
	game.get_window().focus_exited.connect(release_fast)
	overlays.battle_hidden.connect(release_fast)
	roster.scroll_configure_requested.connect(_configure_scroll)
	overlays.inspect_overlay.destination_requested.connect(_configure_scroll)
	router.movement_pick_requested.connect(_choose_movement)
	board.movement_picker.cancelled.connect(cancel_movement_pick)
	board.movement_picker.chosen.connect(_confirm_movement_pick)


func bind_tools(controls: BoardControls, menu: Button, actions: Control, local: LocalMenu) -> void:
	board_controls = controls
	game_menu = menu
	room_actions = actions
	local_menu = local


func release_fast() -> void:
	space_fast = false


func _ready() -> void:
	get_viewport().gui_focus_changed.connect(_on_focus_changed)


func _input(event: InputEvent) -> void:
	# 留边不参与点空白收起菜单或取消选点，拖出画布时仍要收到松开事件。
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed \
			and not get_viewport().get_visible_rect().has_point(event.position):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		if not event.relative.is_zero_approx():
			_set_pointer_mode(true)
	elif event.is_pressed():
		if event is InputEventMouseButton or event is InputEventScreenTouch:
			_set_pointer_mode(true)
		elif event is InputEventKey or event is InputEventJoypadButton:
			# 用 Esc 关档案时沿用当前输入方式，鼠标打开的档案返回后不弹出键盘提示。
			if event.is_action_pressed("ui_cancel") and overlay_host != null and overlay_host.inspect_overlay.is_visible_in_tree():
				return
			_set_pointer_mode(false)


func _set_pointer_mode(pointer: bool) -> void:
	if _using_pointer == pointer:
		return
	_using_pointer = pointer
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null:
		# 在同一控件上切换只改变焦点框，保留 Tab 顺序，也不会再次触发 focus_entered。
		focused.grab_focus(pointer)
		if focused is Roster.PlayerCard:
			focused.sync_focus_hint()
		elif focused is Board.BoardTile:
			board.sync_gate_hint()


func _on_focus_changed(control: Control) -> void:
	# 弹窗打开和返回时的 grab_focus() 默认显示焦点框。
	if _using_pointer and control.has_focus(true):
		control.grab_focus(true)


func handle_input(event: InputEvent) -> bool:
	if board.movement_picker.visible and (event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton \
			and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)):
		cancel_movement_pick()
		return true
	if room_actions.visible:
		if event.is_action_pressed("ui_cancel"):
			room_actions.hide()
			game_menu.grab_focus()
			return true
		if event is InputEventMouseButton and event.pressed and not room_actions.get_global_rect().has_point(event.position) \
				and not game_menu.get_global_rect().has_point(event.position):
			room_actions.hide()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3 and client.can_debug_local():
		if local_menu.visible and local_menu.debug_panel != null and local_menu.debug_panel.visible:
			menu_requested.emit(false)
		else:
			debug_requested.emit()
		return true
	if local_menu.visible:
		if event.is_action_pressed("ui_cancel"):
			if local_menu.debug_panel == null or not local_menu.debug_panel.cancel_picker():
				menu_requested.emit(false)
			return true
		elif event is InputEventKey and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
			return true
		return false
	if event is InputEventKey and event.keycode == KEY_SPACE:
		if not event.pressed and space_fast:
			space_fast = false
			return true
		if playback.is_playing() and is_instance_valid(overlay_host.battle_panel) and overlay_host.battle_panel.is_visible_in_tree() and not overlay_host.inspect_overlay.visible:
			# 联机战斗始终跟随房间倍速，空格也不能触发当前聚焦的按钮。
			space_fast = event.pressed and not room.has("fastPlayback")
			return true
	return false


func handle_unhandled_key(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		fullscreen_requested.emit()
		return true
	if not event.is_action_pressed("ui_cancel"):
		return false
	if overlay_host.inspect_overlay.is_visible_in_tree():
		overlay_host.close_inspect()
		return true
	if overlay_host.trade_overlay.cancel_edit():
		return true
	if overlay_host.equipment_sale.cancel_sale() or overlay_host.hand_overlay.cancel_selection():
		return true
	if overlay_host.shop_casino_overlay.counter.market.close_menu():
		return true
	if overlay_host.battle_panel.is_visible_in_tree() and overlay_host.battle_panel.close_popups():
		return true
	if overlay_host.can_finish_playback():
		skip_requested.emit()
		return true
	if overlay_host.outcome_overlay.victory.go_back():
		return true
	if game_panel.visible and not overlay_host.visible:
		if roster.info_card.visible or board_controls.view_tools.visible:
			board_controls.close_popups()
			roster.close_info()
			return true
		if playback.is_playing() and not overlay_host.battle_panel.spectator_minimized:
			skip_requested.emit()
			return true
		if board_controls.journal.button_pressed or board_controls.region_title.button_pressed:
			board_controls.close_map_tools()
			return true
		if board_controls.focus_toggle.button_pressed:
			board_controls.focus_toggle.button_pressed = false
			return true
	if game_panel.visible and client.is_local_game():
		menu_requested.emit(true)
		return true
	return false


func revalidate_movement_pick() -> void:
	if board.movement_picker.visible and not _movement_pick_valid():
		cancel_movement_pick()


func _can_pick_movement() -> bool:
	if not game_panel.visible or local_menu.visible or client.has_pending_action() or playback.is_playing() \
			or client.status in ["offline", "connecting"] or room.get("state") is not Dictionary:
		return false
	return room.state.activePlayerId == room.seat


func _choose_movement() -> void:
	if not _can_pick_movement() or not room.state.phase.has("movementChoice") or not overlay_host.can_inspect():
		return
	board.start_movement_pick()
	roster.set_movement_pick(true)
	board_controls.close_map_tools()


func _movement_card(id: String) -> Dictionary:
	if not _can_pick_movement():
		return {}
	var state: Dictionary = room.state
	var viewer: String = room.seat
	for card: Dictionary in state.players[viewer].scrolls:
		if card.instanceId != id or not card.has("kind"):
			continue
		var info := Catalog.scroll_info(card.kind)
		if MapUse.new(id, info).mode == MapUse.Mode.PICK_TILE and MapUse.disabled_reason(state, viewer, id, info, false).is_empty():
			return card
	return {}


func _configure_scroll(id: String) -> void:
	var card := _movement_card(id)
	if card.is_empty():
		overlay_host.open_resources(room.seat, id)
		return
	if overlay_host.inspect_overlay.visible:
		overlay_host.close_inspect()
	if not overlay_host.can_inspect():
		return
	board.start_movement_pick(card)
	roster.set_movement_pick(true, id)
	board_controls.close_map_tools()


func _movement_pick_valid() -> bool:
	var picker := board.movement_picker
	if not _can_pick_movement() or picker.player_id != room.seat:
		return false
	var state: Dictionary = room.state
	if picker.turn != state.turn or picker.origin != state.players[picker.player_id].position:
		return false
	if not picker.roll_choice.is_empty():
		return state.phase.kind == "awaitingRoll" and state.phase.get("movementChoice") == picker.roll_choice
	return _movement_card(picker.instance_id).get("kind") == picker.kind


func cancel_movement_pick() -> void:
	if board.movement_picker.visible:
		board.stop_movement_pick()
		roster.set_movement_pick(false)
		selection_cleared.emit()


func _confirm_movement_pick(tile_id: int, args: Dictionary) -> void:
	var picker := board.movement_picker
	if not picker.visible or not picker.targets.has(tile_id):
		return
	if not _movement_pick_valid():
		cancel_movement_pick()
		return
	var action := {"type": "rollMovement"} if not picker.roll_choice.is_empty() else {"type": "useMapScroll", "instanceId": picker.instance_id}
	action.merge(args)
	cancel_movement_pick()
	router.dispatch_action(action)
