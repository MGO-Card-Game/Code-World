class_name MountainBoard
extends Control

signal boss_inspected(region_id: String)
signal region_changed(region_name: String)
signal region_chosen

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Route = preload("res://scripts/client/playback/movement_route.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const TravelBanner = preload("res://scripts/client/ui/board/travel_banner.gd")
const MapTrail = preload("res://scripts/client/ui/board/map_trail.gd")
const MapScenery = preload("res://scripts/client/ui/board/map_scenery.gd")
const BoardCamera = preload("res://scripts/client/ui/board/board_camera.gd")
const MovementPicker = preload("res://scripts/client/ui/board/movement_picker.gd")
const TrapMarker = preload("res://scripts/client/ui/board/trap_marker.gd")
const BoardTile = preload("res://scripts/client/ui/board/board_tile.gd")

const TILE_SIZE := BoardTile.TILE_SIZE
const CANVAS := Vector2(960, 540)
# 按规则中的前进顺序排列。xy 是路点中心，zw 是环路内侧的站位中心。
# 分别定位可让转角处的棋子避开邻格，三段地图使用同一条道路。
const ROAD: Array[Vector4] = [
	Vector4(105, 147, 150, 172), Vector4(175, 113, 196, 159), Vector4(247, 103, 247, 151), Vector4(316, 122, 310, 171),
	Vector4(383, 119, 370, 168), Vector4(451, 103, 433, 146), Vector4(521, 98, 525, 145), Vector4(589, 112, 593, 161),
	Vector4(654, 131, 654, 179), Vector4(720, 125, 711, 174), Vector4(790, 113, 765, 162), Vector4(855, 141, 809, 167),
	Vector4(895, 188, 844, 211), Vector4(901, 245, 845, 255), Vector4(881, 299, 833, 299), Vector4(899, 351, 836, 343),
	Vector4(848, 395, 792, 350), Vector4(777, 398, 748, 334), Vector4(709, 378, 702, 325), Vector4(643, 374, 642, 328),
	Vector4(577, 391, 580, 347), Vector4(507, 404, 507, 357), Vector4(438, 398, 438, 351), Vector4(371, 379, 365, 334),
	Vector4(305, 383, 305, 334), Vector4(237, 397, 240, 348), Vector4(167, 397, 190, 351), Vector4(99, 376, 145, 332),
	Vector4(58, 332, 101, 325), Vector4(77, 282, 123, 279), Vector4(65, 235, 110, 234), Vector4(63, 186, 106, 190),
]

var region_tabs: HBoxContainer

var _state: Dictionary = {}
var _traps := {}
var _positions: Dictionary[String, int] = {}
var _region_id := ""
var _tile_ids: Array[int] = []
var _region_tiles: Array[Dictionary] = []
var _viewer := ""
var _center_occupied := false
var _pawn_points := PackedVector2Array()
var _points := PackedVector2Array()
var _tile_buttons: Array[BoardTile] = []
var _gate_index := -1
var camera := BoardCamera.new()
var movement_picker := MovementPicker.new()
var _shade := ColorRect.new()
var _shade_material := ShaderMaterial.new()
var scenery := MapScenery.new()
var trail := MapTrail.new()
var summary := Label.new()
var _gate_hint := Label.new()
var travel := TravelBanner.new()
var _motion: Dictionary = {}
var _route: Route
var _open_chest := -1


## 当前行动者与角落头像共用金色提示，棋子脚下显示光圈。
class Pawn extends TextureRect:
	var rest_position := Vector2.ZERO
	var active := false
	var tint := Color.WHITE

	func _init() -> void:
		expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var foot := Vector2(size.x * 0.5, size.y - 2)
		draw_set_transform(foot, 0, Vector2(1, 0.32))
		draw_circle(Vector2.ZERO, size.x * 0.37, Color(Palette.INK, 0.7))
		draw_arc(Vector2.ZERO, size.x * 0.37, 0, TAU, 32, Palette.GOLD_BRIGHT if active else tint, 3 if active else 1, true)
		draw_set_transform(Vector2.ZERO)


## 点击地区名展开的阶段列表，右侧画出身在该地区的旅者。
class RegionTab extends Button:
	var travelers := HBoxContainer.new()

	func _init() -> void:
		toggle_mode = true
		custom_minimum_size = Vector2(136, 26)
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		for entry: Array in [
			["normal", Palette.BUTTON_BG, Palette.BUTTON_BORDER],
			["hover", Palette.BUTTON_HOVER_BG, Palette.BUTTON_HOVER_BORDER],
			["pressed", Palette.BUTTON_PRESSED_BG, Palette.BUTTON_PRESSED_BORDER],
		]:
			var style := Palette.pixel_box(entry[1], entry[2], 6)
			style.content_margin_left = 10
			add_theme_stylebox_override(entry[0], style)
		travelers.add_theme_constant_override("separation", -2)
		travelers.alignment = BoxContainer.ALIGNMENT_END
		travelers.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(travelers)
		travelers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		travelers.offset_right = -6

	func show_travelers(colors: Array[Color]) -> void:
		while travelers.get_child_count() > colors.size():
			var last := travelers.get_child(-1)
			travelers.remove_child(last)
			last.queue_free()
		for index in colors.size():
			if index == travelers.get_child_count():
				travelers.add_child(Sprites.icon())
			(travelers.get_child(index) as TextureRect).texture = Sprites.traveler(colors[index], 16)


func set_center_occupied(occupied: bool, showing_text := false) -> void:
	_center_occupied = occupied
	summary.visible = not occupied and not travel.visible and not _selected_region().is_empty()
	_shade_material.set_shader_parameter("center_text", showing_text or travel.visible or summary.visible)


func set_focused(focused: bool) -> void:
	_shade_material.set_shader_parameter("show_corners", not focused)


func is_preview() -> bool:
	return not _viewer.is_empty() and _positions.get(_viewer, -1) not in _tile_ids


## 联机看本席，本机双人看领先者。格号按阶段递增，不受镜头或地区预览影响。
func music_region(local_duo: bool) -> String:
	if local_duo and not _positions.is_empty():
		return _region_of(_positions.values().max())
	return _region_of(_positions.get(_viewer, -1))


func rolling_own_die() -> bool:
	return _motion.get("type") in Visual.MAP_ROLL_TYPES and _motion.get("playerId") == _viewer and _viewer in _positions


func cycle_region(step: int) -> void:
	var regions: Array = _state.get("map", {}).get("regions", [])
	for index in regions.size():
		if regions[index].id == _region_id:
			camera.overview()
			_show_region(regions[posmod(index + step, regions.size())].id)
			scenery.fade_in()
			return


func zoom_by(step: int) -> void:
	# 营地和跨区预览先保留守关门。其余路段以当前旅者为中心放大。
	if camera.zoom == 1 and step > 0:
		var actor_tile: int = _positions.get(_state.get("activePlayerId", ""), -1)
		if _tile_ids.find(actor_tile) <= 1:
			camera.zoom_at(2, size * Vector2(0, 0.18))
		else:
			locate_actor()
		return
	camera.zoom_at(camera.zoom + step, size * 0.5)


func locate_actor() -> void:
	var region := _active_region_id()
	if _region_id != region:
		_show_region(region)
		scenery.fade_in()
	_locate_tile(_positions.get(_state.get("activePlayerId", ""), -1))
	region_chosen.emit()


func _locate_tile(tile_id: int) -> void:
	var index := _tile_ids.find(tile_id)
	if index >= 0 and index < _points.size():
		camera.follow(camera.tracking_offset(_points[index], _pawn_points[index]))


func _ready() -> void:
	add_child(camera)
	camera.add_child(scenery, false, Node.INTERNAL_MODE_FRONT)
	scenery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	camera.add_child(trail, false, Node.INTERNAL_MODE_FRONT)
	gui_input.connect(camera.handle_input.bind(self))
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.color = Palette.OVERLAY_DIM
	_shade.z_index = 2
	_shade_material.shader = preload("res://shaders/board_shade.gdshader")
	_shade.material = _shade_material
	_shade.hide()
	camera.view_changed.connect(func() -> void: _shade.visible = camera.zoom > 1)
	summary.size = Vector2(352, 44)
	summary.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	summary.clip_text = true
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Palette.apply_text_shadow(summary, 1)
	summary.hide()
	add_child(summary)
	_gate_hint.text = "查看首领情报"
	_gate_hint.add_theme_stylebox_override("normal", Palette.pixel_box(Palette.TOOLTIP_BG, Palette.BORDER_WARM, 6))
	_gate_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gate_hint.z_index = 3
	_gate_hint.hide()
	add_child(_gate_hint)
	add_child(travel)
	add_child(movement_picker)
	summary.z_index = 2
	travel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	travel.set_anchor(SIDE_TOP, 0.46, true)
	travel.set_anchor(SIDE_BOTTOM, 0.46, true)
	travel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	travel.grow_vertical = Control.GROW_DIRECTION_BOTH
	clip_contents = true
	resized.connect(_layout_board)
	mouse_filter = Control.MOUSE_FILTER_STOP


func reset_selection() -> void:
	movement_picker.finish()
	camera.overview()
	_region_id = ""
	_motion = {}
	_route = null
	trail.clear_motion()
	travel.hide()


func set_game_state(state: Dictionary, region_id: String = "", playback: Playback = null, viewer := "") -> void:
	# 从其他人的地区接手时，回到自己的环路。主动切换地区仍可查看预览。
	var actor: String = state.get("landingPlayerId", state.get("activePlayerId", ""))
	var spectating: bool = viewer in state.get("finishOrder", [])
	var taking_turn: bool = (viewer == actor or spectating) and (viewer != _viewer
		or actor != _state.get("landingPlayerId", _state.get("activePlayerId")) or state.get("turn") != _state.get("turn"))
	if viewer != _viewer:
		camera.overview()
	_state = state
	_viewer = viewer
	var pending: Array = playback.queue.pending_events() if playback != null else []
	_traps = Visual.visible_traps(state, pending)
	var players: Dictionary = state.get("players", {})
	_positions.clear()
	for id: String in state.get("turnOrder", []):
		_positions[id] = Visual.visual_position(players.get(id, {}), pending)
	var was_playing := not _motion.is_empty()
	var last_mover: String = _motion.get("playerId", "") if _motion.get("type") in ["movementRolled", "playerMoved", "playerRetreated"] else ""
	_motion = playback.queue.current_event() if playback != null else {}
	# 对方退到营地、隧道等无需确认的格子时，没有换席信号。演出结束后让出牌人看回自己的移动骰。
	if was_playing and _motion.is_empty() and actor == viewer and state.get("phase", {}).get("kind") in ["awaitingRoll", "turnComplete"]:
		for event: Dictionary in state.get("lastEvents", []):
			if event.type in ["playerMoved", "playerRetreated"] and event.playerId != viewer:
				taking_turn = true
				break
	if playback != null and region_id.is_empty() and _motion.is_empty() and last_mover in _positions:
		region_id = _region_of(_positions[last_mover])
	_prepare_motion(playback)
	var mover: String = _motion.get("playerId", "")
	if mover in _positions and _motion.get("type") in ["movementRolled", "playerMoved", "playerRetreated"]:
		region_id = _region_of(_positions[mover])
	elif taking_turn and actor in _positions:
		region_id = _region_of(_positions[actor])
	_show_region(region_id)
	if camera.zoom > 1 and (taking_turn or not region_id.is_empty()):
		var target: String = mover if mover in _positions else actor
		_locate_tile(_positions.get(target, -1))
	var rolling := rolling_own_die()
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if rolling else Control.MOUSE_BEHAVIOR_INHERITED
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if rolling else Control.FOCUS_BEHAVIOR_INHERITED
	if playback != null:
		animate(playback.queue.progress())


func _prepare_motion(playback: Playback) -> void:
	_open_chest = -1
	_route = null
	trail.clear_motion()
	travel.hide()
	var arrival := false
	if _motion.get("type") == "narration":
		var preceding := playback.queue.previous_event()
		if preceding.get("type") == "trapPlaced" and not preceding.get("hidden", false):
			# 放置事件为零时长，标记生效后借紧随的旁白收拢齿纹。
			_motion = preceding
		elif preceding.get("type") in ["playerMoved", "playerRetreated"]:
			_motion = preceding
			arrival = true
	var mover: String = _motion.get("playerId", "")
	if mover not in _positions or _motion.get("type") not in ["playerMoved", "playerRetreated"]:
		return
	_route = Route.new(_state.get("map", {}).get("tiles", []), _motion, playback.queue.movement_steps(), arrival)
	if _route.valid():
		_positions[mover] = _route.tile_id


## 取棋子实际越过的格数，保留被门拦停后的步数。抵达旁白与传送没有足音。
func movement_steps() -> Vector2i:
	if _route == null or _route.arrival_only:
		return Vector2i.ZERO
	return Vector2i(_route.passed, absi(_route.steps))


func animate(progress: float) -> void:
	if _motion.get("type") in ["trapPlaced", "trapTriggered"] and not _motion.get("hidden", false):
		var spot := _tile_ids.find(int(_motion.get("tileIndex", -1)))
		if spot >= 0 and spot < _points.size():
			trail.show_trap(_points[spot], _motion.type == "trapTriggered", progress)
		return
	var mover: String = _motion.get("playerId", "")
	if mover not in _positions:
		return
	if _motion.get("type") in Visual.MAP_ROLL_TYPES:
		# 移动骰由全桌观看，操作权仍属于行动席。泉水和事件骰沿用本席演出。
		if _motion.type == "movementRolled" or rolling_own_die():
			travel.show_roll(_motion, progress)
			summary.hide()
		return
	if _route == null or not _route.valid():
		return
	_route.sample(progress)
	var old_id := _positions[mover]
	_positions[mover] = _route.tile_id
	if _route.region != _region_id:
		_show_region(_route.region)
	elif old_id != _route.tile_id:
		for index in _tile_ids.size():
			if _tile_ids[index] in [old_id, _route.tile_id]:
				_update_tile(_tile_buttons[index], _region_tiles[index])
	var index := _tile_ids.find(_route.tile_id)
	if index >= 0:
		_follow_route(index)
		_present_arrival(mover, index)
		_animate_pawn(mover, index)
	travel.show_route(_state.players[mover].get("name", mover), _route)
	summary.hide()


func _follow_route(index: int) -> void:
	if camera.following:
		var offset := camera.tracking_offset(_points[index], _pawn_points[index])
		if _route.steps != 0 and _route.trip < 1.0:
			var next := _tile_ids.find(_route.next_id)
			offset = offset.lerp(camera.tracking_offset(_points[next], _pawn_points[next]), _route.fraction)
		camera.follow(offset)
	if not _route.arrival_only:
		trail.show_motion(_tile_ids.find(int(_route.origin.id)), _points[index], _route)


func _present_arrival(mover: String, index: int) -> void:
	# 相遇可能先于宝箱结算。只在确认到达并进入开箱阶段时短暂换帧。
	if _route.trip >= 1 and _route.destination.type == "treasure" and _state.phase.kind == "treasureReward" \
			and _state.phase.get("notice", {}).get("playerId") == mover and _open_chest != _route.tile_id:
		_open_chest = _route.tile_id
		_update_tile(_tile_buttons[index], _region_tiles[index])


func _animate_pawn(mover: String, index: int) -> void:
	var pawn := _tile_buttons[index].get_node_or_null(NodePath(mover)) as Pawn
	if pawn == null:
		return
	pawn.position = pawn.rest_position
	if _route.steps != 0 and _route.trip < 1.0 and _points.size() == _tile_ids.size():
		var fraction := _route.fraction
		var delta := _pawn_points[_tile_ids.find(_route.next_id)] - (_tile_buttons[index].position + pawn.rest_position + pawn.size * 0.5)
		pawn.position += (delta * fraction - Vector2(0, sin(PI * fraction) * 7)).round()
	elif _route.steps == 0 and _route.trip < 1.0:
		var fade := absf(2 * _route.trip - 1)
		var shift := Vector2(0, -10)
		if _route.jump == "tunnel":
			shift = Vector2(0, 12)
		elif _route.jump == "retreat":
			shift = Vector2(-12 if _route.trip < 0.5 else 12, -4)
		pawn.position += (shift * (1 - fade)).round()
		pawn.modulate = Color(MapTrail.JUMP_COLORS[_route.jump].lerp(Color.WHITE, fade), fade)
	elif not _route.arrival_only:
		pawn.modulate = Color.WHITE
		pawn.position.y -= roundf(3 * _route.landing_pulse)


func _show_region(region_id: String) -> void:
	var next_region := region_id
	if next_region.is_empty():
		next_region = _active_region_id() if _region_id.is_empty() else _region_id
	var game_map: Dictionary = _state.get("map", {})
	var tiles: Array[Dictionary] = []
	var ids: Array[int] = []
	for tile: Dictionary in game_map.get("tiles", []):
		if tile.get("region") == next_region:
			tiles.append(tile)
			ids.append(int(tile.id))

	var rebuild := next_region != _region_id or ids != _tile_ids
	_region_tiles = tiles
	_region_id = next_region
	var region := _selected_region()
	var gate_index := ids.find(int(region.get("gateIndex", -1)))
	if rebuild or gate_index != _gate_index:
		_tile_ids = ids
		_gate_index = gate_index
		_rebuild_nodes()
		_layout_board()
		region_changed.emit(region.get("name", next_region))
	else:
		scenery.set_details(_region_tiles, _points, not _motion.is_empty())

	for index in tiles.size():
		_update_tile(_tile_buttons[index], tiles[index])
	_update_summary(region)
	if region_tabs != null:
		_update_tabs(game_map.get("regions", []))


func _update_tabs(regions: Array) -> void:
	while region_tabs.get_child_count() > regions.size():
		_retire(region_tabs.get_child(-1))
	for index in regions.size():
		var region: Dictionary = regions[index]
		var button: RegionTab
		if index == region_tabs.get_child_count():
			button = RegionTab.new()
			button.pressed.connect(_select_tab.bind(button))
			region_tabs.add_child(button)
		else:
			button = region_tabs.get_child(index)
		button.set_meta("region", region.id)
		button.text = region.get("name", region.id)
		button.set_pressed_no_signal(region.id == _region_id)
		var colors: Array[Color] = []
		for id: String in _positions:
			if _region_of(_positions[id]) == region.id:
				colors.append(_player_color(id))
		button.show_travelers(colors)


func _select_tab(button: Button) -> void:
	var changed: bool = _region_id != button.get_meta("region")
	if changed:
		camera.overview()
	_show_region(button.get_meta("region"))
	if changed:
		scenery.fade_in()
	region_chosen.emit()


func _retire(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.queue_free()


func _rebuild_nodes() -> void:
	_gate_hint.hide()
	for button in _tile_buttons:
		_retire(button)
	_tile_buttons.clear()
	for id in _tile_ids:
		var button := BoardTile.new()
		_tile_buttons.append(button)
		camera.add_child(button)
		button.gui_input.connect(camera.handle_input.bind(button))
		button.pressed.connect(_press_tile.bind(id))
	if _gate_index >= 0:
		var gate := _tile_buttons[_gate_index]
		gate.focus_mode = Control.FOCUS_ALL
		gate.focus_entered.connect(sync_gate_hint)
		gate.focus_exited.connect(_gate_hint.hide)
		gate.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func sync_gate_hint() -> void:
	_gate_hint.hide()
	if _gate_index < 0:
		return
	var gate := _tile_buttons[_gate_index]
	if not gate.has_focus(true) or movement_picker.visible or gate.disabled or gate.is_hovered():
		return
	if not get_global_rect().encloses(gate.get_global_rect()):
		camera.overview()
	var rect := gate.get_global_rect()
	_gate_hint.position = (rect.position - global_position + Vector2(rect.size.x + 5, 0)).clamp(
		Vector2.ZERO, size - _gate_hint.get_combined_minimum_size())
	_gate_hint.show()


func start_movement_pick(card: Dictionary = {}) -> void:
	_gate_hint.hide()
	camera.overview()
	if is_preview():
		_show_region(_active_region_id())
	movement_picker.begin(_state, _selected_region(), card)
	_show_region(_region_id)


func stop_movement_pick() -> void:
	movement_picker.finish()
	_show_region(_region_id)


func _press_tile(id: int) -> void:
	if rolling_own_die() or camera.dragging:
		return
	if movement_picker.visible:
		movement_picker.choose_tile(id)
		return
	if _gate_index >= 0 and id == _tile_ids[_gate_index] and not _tile_buttons[_gate_index].disabled:
		_gate_hint.hide()
		boss_inspected.emit(_region_id)


func _update_tile(button: BoardTile, tile: Dictionary) -> void:
	var tile_id := int(tile.id)
	var occupants := _update_occupants(button, tile_id)
	var progress := {}
	# 广播可能已包含尚未演出的宝箱结算。只在空闲时读取本席领取记录。
	if tile.get("type") == "treasure" and _motion.is_empty() and _viewer in _state.players:
		progress = _state.players[_viewer].get("stageProgress", {}).get(tile.region, {})
	button.present(tile, _region_id, tile_id == _open_chest, progress)
	_update_trap(button, tile_id)
	var names := occupants.map(func(id: String) -> String: return _state.players[id].get("name", id))
	var current: bool = _positions.get(_state.get("activePlayerId", ""), -1) == tile_id
	button.present_occupants(names, current, _player_color(occupants[0]) if not occupants.is_empty() else Color.TRANSPARENT)
	var gate := _gate_index >= 0 and button == _tile_buttons[_gate_index]
	button.modulate = Color.WHITE
	if movement_picker.visible:
		movement_picker.mark(button, tile)
	else:
		button.focus_mode = Control.FOCUS_ALL if gate else Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if gate else Control.CURSOR_ARROW
		button.disabled = gate and (_state.phase.kind == "scrollTargetChoice" or _selected_region().get("bossEnemyId", "").is_empty())
		if gate:
			button.tooltip_text += "\n查看首领情报"
	button.accessibility_name = button.tooltip_text


func _update_trap(button: Button, tile_id: int) -> void:
	var marker := button.get_node_or_null("Trap") as TrapMarker
	var trap: Dictionary = _traps.get(str(tile_id), {})
	if trap.is_empty():
		if marker:
			_retire(marker)
		return
	if not marker:
		marker = TrapMarker.new()
		button.add_child(marker)
	marker.present(trap, _state.players[trap.ownerId], _player_color(trap.ownerId), ROAD[_tile_ids.find(tile_id)])
	button.tooltip_text += "\n" + marker.tooltip_text


func _update_summary(region: Dictionary) -> void:
	summary.visible = not region.is_empty() and not _center_occupied and not travel.visible
	if region.is_empty():
		return
	var owner: String = _viewer if not _viewer.is_empty() else _state.get("activePlayerId", "")
	var spectating: bool = owner in _state.get("finishOrder", [])
	if spectating:
		owner = _state.get("landingPlayerId", _state.activePlayerId)
	var tile_id := int(_positions.get(owner, -1))
	var index := _tile_ids.find(tile_id)
	summary.text = "地区预览" if index < 0 else _region_tiles[index].get("label", "")
	if spectating and index >= 0:
		summary.text = "观战中 · " + _state.players[owner].name


func _update_occupants(button: Button, tile_id: int) -> Array[String]:
	var ids: Array[String] = []
	for id: String in _positions:
		if _positions[id] == tile_id:
			ids.append(id)
	for child in button.get_children():
		if child is Pawn and not ids.has(String(child.name)):
			_retire(child)
	for id in ids:
		var pawn := button.get_node_or_null(NodePath(id)) as Pawn
		if pawn == null:
			pawn = Pawn.new()
			pawn.name = id
			pawn.z_index = 1
			button.add_child(pawn)
		pawn.modulate = Color.WHITE
		pawn.tint = _player_color(id)
		pawn.active = id == _state.get("activePlayerId", "") and id not in _state.get("finishOrder", [])
		pawn.queue_redraw()
	if not ids.is_empty():
		_place_pawns(button, _tile_ids.find(tile_id))
	return ids


## 单人用两倍斗篷小人，同格时恢复原尺寸排成两列。
func _place_pawns(button: Button, index: int) -> void:
	if index < 0 or index >= _pawn_points.size():
		return
	var pawns := button.get_children().filter(func(node: Node) -> bool: return node is Pawn)
	var count := pawns.size()
	var side := 32 if count == 1 else 16
	for i in count:
		var pawn: Pawn = pawns[i]
		pawn.texture = Sprites.traveler(pawn.tint, side)
		var offset := Vector2.ZERO
		if count > 1:
			offset.x = -10 if i % 2 == 0 else 10
		if count > 2:
			offset.y = -10 if i < 2 else 10
			if count == 3 and i == 2:
				offset.x = 0
		pawn.size = Vector2.ONE * side
		pawn.rest_position = (_pawn_points[index] + offset - button.position - pawn.size * 0.5).round()
		pawn.position = pawn.rest_position


func _player_color(id: String) -> Color:
	var player: Dictionary = _state.get("players", {}).get(id, {})
	return Palette.player_color(player, Palette.PIECE_FALLBACK)


func _layout_board() -> void:
	camera.fit_viewport(size)
	_shade_material.set_shader_parameter("canvas_size", size)
	_points.clear()
	_pawn_points.clear()
	var factor := size / CANVAS
	for index in _tile_buttons.size():
		var waypoint := ROAD[index % ROAD.size()]
		var center := (Vector2(waypoint.x, waypoint.y) * factor).round()
		_points.append(center)
		_pawn_points.append((Vector2(waypoint.z, waypoint.w) * factor).round())
		var button := _tile_buttons[index]
		button.position = (center - TILE_SIZE * 0.5).round()
		if button.get_child_count() > 1:
			_place_pawns(button, index)
	summary.position = (size * Vector2(0.5, 0.46) - summary.size * 0.5).round()
	scenery.present(_region_id, _points[_gate_index] if _gate_index >= 0 else Vector2.ZERO)
	scenery.set_details(_region_tiles, _points, not _motion.is_empty())
	trail.rebuild(_points, _region_id)
	if camera.following:
		_locate_tile(_positions.get(_state.get("activePlayerId", ""), -1))


func _selected_region() -> Dictionary:
	var game_map: Dictionary = _state.get("map", {})
	for region_value in game_map.get("regions", []):
		if region_value is Dictionary and str(region_value.get("id", "")) == _region_id:
			return region_value
	return {}


func _region_of(position: int) -> String:
	var game_map: Dictionary = _state.get("map", {})
	for tile in game_map.get("tiles", []):
		if tile is Dictionary and int(tile.get("id", -2)) == position:
			return str(tile.get("region", ""))
	return ""


func region_after_skip(events: Array) -> String:
	for index in range(events.size() - 1, -1, -1):
		var event: Dictionary = events[index]
		if event.get("type") in ["playerMoved", "playerRetreated"] and event.has("to"):
			return _region_of(int(event.to))
	return ""


func _active_region_id() -> String:
	var region := _region_of(int(_positions.get(_state.get("activePlayerId", ""), -1)))
	return "foothill" if region.is_empty() else region
