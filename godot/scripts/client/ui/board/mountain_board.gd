class_name MountainBoard
extends Control

signal boss_inspected(region_id: String)
signal region_changed(region_name: String)
signal region_chosen

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const TravelBanner = preload("res://scripts/client/ui/board/travel_banner.gd")
const MapTrail = preload("res://scripts/client/ui/board/map_trail.gd")
const MapScenery = preload("res://scripts/client/ui/board/map_scenery.gd")
const BoardCamera = preload("res://scripts/client/ui/board/board_camera.gd")
const MovementPicker = preload("res://scripts/client/ui/board/movement_picker.gd")
const TrapMarker = preload("res://scripts/client/ui/board/trap_marker.gd")
const RulesData = preload("res://scripts/shared/data/rules_data.gd")
const Forge = preload("res://scripts/shared/rules/forge.gd")

const TILE_EFFECTS := {
	"start": "安全营地 · 经过时回满生命，停留可访问旅商。",
	"gate": "安全区 · 经过时计圈，停留可补给，达标后可挑战首领。",
	"battle": "普通战斗 · 停留时遭遇本区怪物。",
	"elite": "精英战斗 · 战胜强敌可获得额外奖励。",
	"event": "随机事件 · 停留后揭晓。",
	"treasure": "宝箱 · 可重复开启，每次必得奖励。",
	"blessing": "赐福 · 随机获得赐福，槽位已满时可选择替换。",
	"shop": "安全商店 · 进店后可选购商品，离店后货架重置。",
	"tunnel": "安全地道 · 停留时通往另一端，不触发沿途格子。",
	"boss": "首领战 · 挑战本区首领。",
}

const TILE_SIZE := Vector2(42, 42)
const TILE_ICON_SIZE := 24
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
var _tile_buttons: Array[Button] = []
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
var _origin: Dictionary = {}
var _destination: Dictionary = {}
var _steps := 0
var _ring: Array[int] = []
var _showing_arrival := false
var _jump := ""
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
	_steps = playback.queue.movement_steps() if playback != null else 0
	_showing_arrival = false
	_open_chest = -1
	_jump = ""
	trail.clear_motion()
	if _motion.get("type") == "narration":
		var preceding := playback.queue.previous_event()
		if preceding.get("type") in ["playerMoved", "playerRetreated"]:
			_motion = preceding
			_showing_arrival = true
	travel.hide()
	_ring.clear()
	_origin = {}
	_destination = {}
	var mover: String = _motion.get("playerId", "")
	if mover in _positions and _motion.get("type") in ["playerMoved", "playerRetreated"]:
		_prepare_route(state.get("map", {}).get("tiles", []))
		if not _origin.is_empty() and not _destination.is_empty():
			_positions[mover] = int(_destination.id if _showing_arrival else _origin.id)
			if _steps == 0:
				if _motion.type == "playerRetreated":
					_jump = "retreat"
				elif _origin.type == "tunnel" and _destination.type == "tunnel":
					_jump = "tunnel"
				else:
					_jump = "teleport"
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


func _prepare_route(tiles: Array) -> void:
	for tile: Dictionary in tiles:
		if int(tile.id) == int(_motion.from):
			_origin = tile
		if int(tile.id) == int(_motion.to):
			_destination = tile
	if _origin.is_empty() or _destination.is_empty() or _steps == 0:
		return
	for tile: Dictionary in tiles:
		if tile.region == _origin.region:
			_ring.append(int(tile.id))
	var start := _ring.find(int(_origin.id))
	if _ring[posmod(start + _steps, _ring.size())] != int(_destination.id):
		# Older servers omit the shortened step count at an unlocked gate.
		if _steps > 0 and _origin.region == _destination.region:
			_steps = posmod(_ring.find(int(_destination.id)) - start, _ring.size())
		else:
			_steps = 0


func animate(progress: float) -> void:
	var mover: String = _motion.get("playerId", "")
	if mover not in _positions:
		return
	if _motion.get("type") in Visual.MAP_ROLL_TYPES:
		# 移动骰由全桌观看，操作权仍属于行动席。泉水和事件骰沿用本席演出。
		if _motion.type == "movementRolled" or rolling_own_die():
			travel.show_roll(_motion, progress)
			summary.hide()
		return
	if _origin.is_empty() or _destination.is_empty():
		return

	var player_name: String = _state.players[mover].get("name", mover)
	var trip := 1.0 if _showing_arrival else clampf((progress - 0.06) / 0.66, 0, 1)
	var segment := trip * absi(_steps)
	var passed := floori(segment)
	var tile_id := int(_origin.id)
	var next_id := tile_id
	if _steps != 0:
		var index := _ring.find(tile_id) + passed * signi(_steps)
		tile_id = _ring[posmod(index, _ring.size())]
		next_id = _ring[posmod(index + signi(_steps), _ring.size())]
	elif trip >= 0.5:
		tile_id = int(_destination.id)

	var old_id := _positions[mover]
	_positions[mover] = tile_id
	var region: String = _destination.region if tile_id == int(_destination.id) else _origin.region
	if region != _region_id:
		_show_region(region)
	elif old_id != tile_id:
		for index in _tile_ids.size():
			if _tile_ids[index] in [old_id, tile_id]:
				_update_tile(_tile_buttons[index], _region_tiles[index])
	var index := _tile_ids.find(tile_id)
	if index >= 0:
		if camera.following:
			var offset := camera.tracking_offset(_points[index], _pawn_points[index])
			if _steps != 0 and trip < 1.0:
				var next := _tile_ids.find(next_id)
				offset = offset.lerp(camera.tracking_offset(_points[next], _pawn_points[next]), segment - passed)
			camera.follow(offset)
		if not _showing_arrival:
			trail.show_motion(_tile_ids.find(int(_origin.id)), _points[index], _steps, trip, progress, _jump)
		# 相遇可能先于宝箱结算。只在确认到达并进入开箱阶段时短暂换帧。
		if trip >= 1 and _destination.type == "treasure" and _state.phase.kind == "treasureReward" \
				and _state.phase.get("notice", {}).get("playerId") == mover and _open_chest != tile_id:
			_open_chest = tile_id
			_update_tile(_tile_buttons[index], _region_tiles[index])
		var pawn := _tile_buttons[index].get_node_or_null(NodePath(mover)) as Pawn
		if pawn != null:
			pawn.position = pawn.rest_position
			if _steps != 0 and trip < 1.0 and _points.size() == _tile_ids.size():
				var fraction := segment - passed
				var delta := _pawn_points[_tile_ids.find(next_id)] - (_tile_buttons[index].position + pawn.rest_position + pawn.size * 0.5)
				pawn.position += (delta * fraction - Vector2(0, sin(PI * fraction) * 7)).round()
			elif _steps == 0 and trip < 1.0:
				var fade := absf(2 * trip - 1)
				var shift := Vector2(0, -10)
				if _jump == "tunnel":
					shift = Vector2(0, 12)
				elif _jump == "retreat":
					shift = Vector2(-12 if trip < 0.5 else 12, -4)
				pawn.position += (shift * (1 - fade)).round()
				pawn.modulate = Color(MapTrail.JUMP_COLORS[_jump].lerp(Color.WHITE, fade), fade)
			elif not _showing_arrival:
				pawn.modulate = Color.WHITE
				pawn.position.y -= roundf(3 * sin(PI * clampf((progress - 0.72) / 0.28, 0, 1)))
	var action := "步行 %d 格" % _steps if _steps > 0 else "后退 %d 格" % absi(_steps)
	if _steps == 0:
		action = {"retreat": "撤回", "teleport": "传送", "tunnel": "穿越地道"}[_jump]
	travel.show_route(player_name, action, _origin, _destination, trip >= 1.0)
	summary.hide()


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
		var button := _make_tile_button()
		_tile_buttons.append(button)
		camera.add_child(button)
		button.gui_input.connect(camera.handle_input.bind(button))
		button.pressed.connect(_press_tile.bind(id))
	if _gate_index >= 0:
		var gate := _tile_buttons[_gate_index]
		gate.focus_mode = Control.FOCUS_ALL
		gate.focus_entered.connect(_focus_gate)
		gate.focus_exited.connect(_gate_hint.hide)
		gate.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _focus_gate() -> void:
	var gate := _tile_buttons[_gate_index]
	if movement_picker.visible or gate.disabled or gate.is_hovered():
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


func _make_tile_button() -> Button:
	var button := Button.new()
	button.size = TILE_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.clip_text = true
	var art := Sprites.icon()
	art.name = "Art"
	art.size = TILE_SIZE
	button.add_child(art)
	return button


func _update_tile(button: Button, tile: Dictionary) -> void:
	var tile_id := int(tile.id)
	var occupants := _update_occupants(button, tile_id)
	var kind: String = tile.get("type", "event")
	var label: String = tile.get("label", kind)
	var landmark := kind in Sprites.LANDMARKS
	var art: TextureRect = button.get_node("Art")
	if kind == "gate" and MapScenery.TERRAIN.has(_region_id):
		art.texture = Sprites.landmark("gate_" + _region_id)
	elif kind == "treasure" and tile_id == _open_chest:
		art.texture = Sprites.landmark("treasure_open")
	elif landmark:
		art.texture = Sprites.landmark(kind)
	else:
		art.texture = Sprites.scaled(Sprites.TILE_ICONS.get(kind, "quest"), TILE_ICON_SIZE)
	art.size = art.texture.get_size()
	art.position = (TILE_SIZE - art.size) * 0.5
	if landmark:
		art.position.y = 37 - art.size.y
	button.tooltip_text = "%d · %s" % [tile_id, label]
	var effect := _tile_effect(tile)
	if not effect.is_empty():
		button.tooltip_text += "\n" + effect
	_update_trap(button, tile_id)
	if not occupants.is_empty():
		var names := occupants.map(func(id: String) -> String: return _state.players[id].get("name", id))
		var line := "、".join(names)
		button.tooltip_text += "\n驻留：%s" % (line if line.length() <= 22 else "\n　　　".join(names))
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
	var active: String = _state.get("activePlayerId", "")
	var current: bool = _positions.get(active, -1) == tile_id
	var edge: Color = Palette.TILE_COLORS.get(kind, Palette.TILE_FALLBACK)
	if current:
		edge = Palette.GOLD_BRIGHT
	elif not occupants.is_empty():
		edge = _player_color(occupants[0])
	var style_key := [kind, current, edge]
	if button.get_meta("style_key", []) == style_key:
		return
	button.set_meta("style_key", style_key)
	var base: Color = Palette.INK.lerp(Palette.TILE_COLORS.get(kind, Palette.TILE_FALLBACK), 0.48)
	if current:
		base = Palette.WOOD
	var normal := _tile_style(base, edge, landmark)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("disabled", normal)
	button.add_theme_stylebox_override("hover", _tile_style(base.lightened(0.1), Palette.GOLD, landmark))
	button.add_theme_stylebox_override("pressed", _tile_style(base.lightened(0.16), Palette.GOLD_BRIGHT, landmark))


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


func _tile_effect(tile: Dictionary) -> String:
	var kind: String = tile.get("type", "")
	if kind == "forge":
		var rules := RulesData.load_rules()
		var lines := PackedStringArray(["安全区 · 每次停留可锻造一次。", "工费按金币计，铭刻另消耗一张对应卷轴。"])
		for rarity: String in rules.rarity.order:
			lines.append("%s 装备 · 强化 %d · 铭刻 N 卷轴 %d / R 卷轴 %d" % [rarity,
				rules.forge.enhancePrices[rarity], Forge.inscription_fee(rarity, "N", rules), Forge.inscription_fee(rarity, "R", rules)])
		return "\n".join(lines)
	if kind == "spring":
		var spring: Dictionary = RulesData.load_rules().limits.springHealing
		return "泉水 · 掷一颗 D%d，恢复 %d～%d 点生命（点数 + %d），最多回满。" % [
			spring.sides, 1 + spring.bonus, spring.sides + spring.bonus, spring.bonus]
	var effect: String = TILE_EFFECTS.get(kind, "")
	# 广播中的奖励记录可能已经包含尚未演出的结算。只在空闲时查看本席的记录。
	if kind == "treasure" and _motion.is_empty() and _viewer in _state.players:
		var progress: Dictionary = _state.players[_viewer].get("stageProgress", {}).get(tile.region, {})
		var opened = progress.get("openedTreasureTileIds")
		if opened is Array and opened.all(func(id: Variant) -> bool: return id is int or id is float):
			# JSON 数字为浮点型，本机地图使用整数。Array.has 会区分这两种类型。
			var collected: bool = int(tile.id) in opened or float(tile.id) in opened
			effect += "\n本席已从此箱获得过奖励。" if collected else "\n本席尚未从此箱获得奖励。"
	return effect


func _tile_style(base: Color, edge: Color, landmark: bool) -> StyleBoxFlat:
	var style := Palette.flat_box(base, edge, 2, 0)
	if landmark:
		style.expand_margin_top = -20
		style.expand_margin_bottom = -1
	else:
		style.set_expand_margin_all(-4)
	style.set_corner_radius_all(int(TILE_SIZE.x * 0.5))
	style.shadow_color = Palette.TILE_SHADOW
	style.shadow_size = 2
	style.shadow_offset = Vector2(0, 2)
	return style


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
	return Color.from_string(player.get("color", ""), Palette.PIECE_FALLBACK)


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
