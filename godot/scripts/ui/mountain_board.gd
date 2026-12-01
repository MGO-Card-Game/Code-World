class_name MountainBoard
extends Control

signal boss_inspected(region_id: String)

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const Catalog = preload("res://scripts/data/content_catalog.gd")
const Playback = preload("res://scripts/anim/playback_controller.gd")
const Visual = preload("res://scripts/anim/visual_state.gd")
const TravelBanner = preload("res://scripts/ui/travel_banner.gd")

const TILE_SIZE := Vector2(56, 50)
const TILE_ICON_SIZE := 24
const PAWN_SIZE := 32
const BOSS_CARD_SIZE := Vector2(440, 172)

var region_tabs: HBoxContainer

var _state: Dictionary = {}
var _positions: Dictionary[String, int] = {}
var _region_id := ""
var _tile_ids: Array[int] = []
var _region_tiles: Array[Dictionary] = []
var _columns := 12
var _points: PackedVector2Array = PackedVector2Array()
var _tile_buttons: Array[Button] = []
var _boss_button: BossCard
var travel := TravelBanner.new()
var _motion: Dictionary = {}
var _origin: Dictionary = {}
var _destination: Dictionary = {}
var _steps := 0
var _ring: Array[int] = []
var _showing_arrival := false


## 棋子。当前行动者头顶多一个向下的箭头。
class Pawn extends TextureRect:
	var rest_position := Vector2.ZERO
	var active := false:
		set(value):
			if active != value:
				active = value
				queue_redraw()

	func _init() -> void:
		size = Vector2(PAWN_SIZE, PAWN_SIZE)
		stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if not active:
			return
		for row in 4:
			var width := 10 - row * 2
			draw_rect(Rect2(PAWN_SIZE / 2 - width / 2 - 1, row * 1 - 4, width + 2, 2), Palette.INK)
			draw_rect(Rect2(PAWN_SIZE / 2 - width / 2, row * 1 - 4, width, 1), Palette.GOLD_BRIGHT)


## 阶段页签：地区名，右侧画出身在该地区的旅者。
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


## 棋盘中央的首领情报牌。整张可点开详情。
class BossCard extends Button:
	var portrait := Sprites.icon()
	var name_label := Label.new()
	var stats_label := Label.new()
	var ability_label := Label.new()
	var status_label := Label.new()
	var others := VBoxContainer.new()

	func _init() -> void:
		custom_minimum_size = BOSS_CARD_SIZE
		size = BOSS_CARD_SIZE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "查看首领情报"
		for entry: Array in [["normal", false], ["hover", true], ["pressed", true], ["disabled", false]]:
			add_theme_stylebox_override(entry[0], Palette.pixel_box(
				Palette.BOSS_HOVER_BG if entry[1] else Palette.BOSS_BG,
				Palette.BOSS_HOVER_BORDER if entry[1] else Palette.BOSS_BORDER, 8))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 10
		row.offset_right = -10
		row.offset_top = 8
		row.offset_bottom = -8
		row.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		portrait.custom_minimum_size = Vector2(96, 96)
		row.add_child(portrait)
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 2)
		row.add_child(column)
		name_label.theme_type_variation = &"HeadingLabel"
		name_label.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
		column.add_child(name_label)
		stats_label.add_theme_color_override("font_color", Palette.BOSS_TEXT)
		column.add_child(stats_label)
		ability_label.theme_type_variation = &"SubtleLabel"
		ability_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		ability_label.max_lines_visible = 2
		ability_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		column.add_child(ability_label)
		column.add_child(HSeparator.new())
		for label: Label in [status_label]:
			label.clip_text = true
			column.add_child(label)
		others.add_theme_constant_override("separation", 0)
		column.add_child(others)

	## rows 的第一项是当前行动者。
	func show_progress(rows: Array[Dictionary]) -> void:
		status_label.visible = not rows.is_empty()
		if not rows.is_empty():
			status_label.text = "▶ %s  %s" % [rows[0].name, rows[0].status]
			status_label.add_theme_color_override("font_color", rows[0].color)
		var rest := rows.slice(1)
		while others.get_child_count() > rest.size():
			var last := others.get_child(-1)
			others.remove_child(last)
			last.queue_free()
		for index in rest.size():
			if index == others.get_child_count():
				var label := Label.new()
				label.clip_text = true
				others.add_child(label)
			var row_label: Label = others.get_child(index)
			row_label.text = "   %s  %s" % [rest[index].name, rest[index].status]
			row_label.add_theme_color_override("font_color", rest[index].color)


func _ready() -> void:
	add_child(travel, false, Node.INTERNAL_MODE_FRONT)
	travel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	travel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	travel.grow_vertical = Control.GROW_DIRECTION_BOTH
	clip_contents = true
	resized.connect(_layout_board)
	mouse_filter = Control.MOUSE_FILTER_STOP


func reset_selection() -> void:
	_region_id = ""
	_motion = {}
	travel.hide()


func set_game_state(state: Dictionary, region_id: String = "", playback: Playback = null) -> void:
	_state = state
	var pending: Array = playback.queue.pending_events() if playback != null else []
	var players: Dictionary = state.get("players", {})
	_positions.clear()
	for id: String in state.get("turnOrder", []):
		_positions[id] = Visual.visual_position(players.get(id, {}), pending)
	var last_mover: String = _motion.get("playerId", "") if _motion.get("type") in ["movementRolled", "playerMoved", "playerRetreated"] else ""
	_motion = playback.queue.current_event() if playback != null else {}
	if playback != null and region_id.is_empty() and _motion.is_empty() and last_mover in _positions:
		region_id = _region_of(_positions[last_mover])
	_steps = playback.queue.movement_steps() if playback != null else 0
	_showing_arrival = false
	if _motion.get("type") == "narration":
		var preceding := int(_motion.id) - 1
		for event: Dictionary in playback.queue.seen_events():
			if int(event.id) == preceding and event.type in ["playerMoved", "playerRetreated"]:
				_motion = event
				_showing_arrival = true
				break
	travel.hide()
	_ring.clear()
	_origin = {}
	_destination = {}
	var mover: String = _motion.get("playerId", "")
	if mover in _positions and _motion.get("type") in ["playerMoved", "playerRetreated"]:
		_prepare_route(state.get("map", {}).get("tiles", []))
		if not _origin.is_empty() and not _destination.is_empty():
			_positions[mover] = int(_destination.id if _showing_arrival else _origin.id)
	if mover in _positions and _motion.get("type") in ["movementRolled", "playerMoved", "playerRetreated"]:
		region_id = _region_of(_positions[mover])
	_show_region(region_id)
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
	var player_name: String = _state.players[mover].get("name", mover)
	if _motion.get("type") == "movementRolled":
		travel.show_roll(_motion, player_name, progress)
		_boss_button.hide()
		return
	if _origin.is_empty() or _destination.is_empty():
		return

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
		var pawn := _tile_buttons[index].get_node_or_null(NodePath(mover)) as Pawn
		if pawn != null:
			pawn.position = pawn.rest_position
			if _steps != 0 and trip < 1.0 and _points.size() == _tile_ids.size():
				var fraction := segment - passed
				var delta := _points[_tile_ids.find(next_id)] - _points[index]
				pawn.position += (delta * fraction - Vector2(0, sin(PI * fraction) * 7)).round()
			elif _steps == 0:
				pawn.modulate.a = absf(2 * trip - 1)
	var action := "步行" if _steps > 0 else "后退"
	if _steps == 0:
		action = "撤回" if _motion.type == "playerRetreated" else "传送"
	travel.show_route(player_name, action, _origin, _destination, trip >= 1.0)
	_boss_button.hide()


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

	var rebuild := next_region != _region_id or ids != _tile_ids or _boss_button == null
	_region_tiles = tiles
	var columns := maxi(3, int(game_map.get("columns", 12)))
	var layout_changed := rebuild or columns != _columns
	_region_id = next_region
	_columns = columns
	if rebuild:
		_tile_ids = ids
		_rebuild_nodes()

	for index in tiles.size():
		_update_tile(_tile_buttons[index], tiles[index])
	_update_boss(_selected_region())
	if region_tabs != null:
		_update_tabs(game_map.get("regions", []))
	if layout_changed:
		_points.clear()
		_layout_board()
		queue_redraw()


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
	_show_region(button.get_meta("region"))


func _retire(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.queue_free()


func _rebuild_nodes() -> void:
	for button in _tile_buttons:
		_retire(button)
	_tile_buttons.clear()
	if _boss_button != null:
		_retire(_boss_button)
	for id in _tile_ids:
		var button := _make_tile_button()
		_tile_buttons.append(button)
		add_child(button)
	_boss_button = BossCard.new()
	_boss_button.pressed.connect(func() -> void: boss_inspected.emit(_region_id))
	add_child(_boss_button)


func _make_tile_button() -> Button:
	var button := Button.new()
	button.custom_minimum_size = TILE_SIZE
	button.size = TILE_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.clip_text = true
	button.add_theme_color_override("font_color", Palette.TILE_TEXT)
	button.add_theme_color_override("font_hover_color", Palette.TILE_TEXT_HOVER)
	# 图标自己摆放：交给 Button.icon 的话，竖排时的最小高度会超出格子
	var art := Sprites.icon()
	art.name = "Art"
	art.position = Vector2((TILE_SIZE.x - TILE_ICON_SIZE) * 0.5, 3)
	art.size = Vector2(TILE_ICON_SIZE, TILE_ICON_SIZE)
	button.add_child(art)
	return button


func _update_tile(button: Button, tile: Dictionary) -> void:
	var tile_id := int(tile.id)
	var occupants := _update_occupants(button, tile_id)
	var tile_type: String = tile.get("type", "event")
	var label: String = tile.get("label", tile_type)
	button.text = label
	(button.get_node("Art") as TextureRect).texture = Sprites.scaled(Sprites.TILE_ICONS.get(tile_type, "quest"), TILE_ICON_SIZE)
	button.tooltip_text = "%d · %s" % [tile_id, label]
	if not occupants.is_empty():
		button.tooltip_text += "\n驻留：%s" % "、".join(occupants)
	var occupied := not occupants.is_empty()
	var style_key := [tile_type, occupied]
	if button.get_meta("style_key", []) == style_key:
		return
	button.set_meta("style_key", style_key)
	var base: Color = Palette.TILE_COLORS.get(tile_type, Palette.TILE_FALLBACK)
	var special := tile_type in ["gate", "start"]
	button.add_theme_stylebox_override("normal", _tile_style(base, occupied, false, special))
	button.add_theme_stylebox_override("hover", _tile_style(base.lightened(0.12), true, true, special))
	button.add_theme_stylebox_override("pressed", _tile_style(base.lightened(0.18), true, true, special))


func _tile_style(color: Color, occupied: bool, hovered: bool, special: bool) -> StyleBoxFlat:
	var style := Palette.flat_box(
		color.darkened(0.18) if not hovered else color,
		Palette.TILE_OCCUPIED_BORDER if occupied or special else color.lightened(0.25),
		Palette.UNIT + 1 if occupied or special else Palette.UNIT,
		0,
	)
	# 地名压在下半格，上半格留给图标
	style.content_margin_top = 27
	style.content_margin_bottom = 3
	style.shadow_color = Palette.TILE_SHADOW
	style.shadow_size = 4 if hovered else Palette.UNIT
	style.shadow_offset = Vector2(0, 3)
	return style


func _update_boss(region: Dictionary) -> void:
	_boss_button.disabled = _state.phase.kind == "scrollTargetChoice"
	_boss_button.visible = not region.is_empty()
	if not _boss_button.visible:
		return
	var enemy_id: String = region.get("bossEnemyId", "")
	var enemy := Catalog.enemy_info(enemy_id)
	_boss_button.portrait.texture = Sprites.boss(enemy_id, 96)
	_boss_button.name_label.text = Catalog.enemy_name(enemy_id)
	_boss_button.stats_label.text = "生命 %d   攻击 %d   防御 %d" % [
		enemy.get("maxHp", 0), enemy.get("attack", 0), enemy.get("defense", 0)]
	var abilities: Array = enemy.get("abilities", [])
	_boss_button.ability_label.visible = not abilities.is_empty()
	if not abilities.is_empty():
		_boss_button.ability_label.text = "%s：%s" % [abilities[0].name, abilities[0].description]

	var active: String = _state.get("activePlayerId", "")
	var order: Array = _state.get("turnOrder", []).duplicate()
	if active in order:
		order.erase(active)
		order.push_front(active)
	var players: Dictionary = _state.get("players", {})
	var rows: Array[Dictionary] = []
	for id: String in order:
		rows.append({"name": players.get(id, {}).get("name", id), "color": _player_color(id),
			"status": _boss_status(region, id)})
	_boss_button.show_progress(rows)


func _update_occupants(button: Button, tile_id: int) -> PackedStringArray:
	var names := PackedStringArray()
	var ids: Array[String] = []
	var players: Dictionary = _state.get("players", {})
	for id: String in _state.get("turnOrder", []):
		if _positions[id] == tile_id:
			ids.append(id)
			names.append(players.get(id, {}).get("name", id))
	var spacing := 24 if ids.size() <= 2 else 17
	for index in ids.size():
		var id := ids[index]
		var pawn := button.get_node_or_null(NodePath(id)) as Pawn
		if pawn == null:
			pawn = Pawn.new()
			pawn.name = id
			pawn.z_index = 1
			button.add_child(pawn)
		var center := TILE_SIZE.x * 0.5 + (index - (ids.size() - 1) * 0.5) * spacing
		pawn.rest_position = Vector2(roundf(center - PAWN_SIZE * 0.5), -20)
		pawn.position = pawn.rest_position
		pawn.modulate.a = 1.0
		pawn.texture = Sprites.traveler(_player_color(id), PAWN_SIZE)
		pawn.active = id == _state.get("activePlayerId", "")
	for pawn in button.get_children():
		if pawn is Pawn and not ids.has(String(pawn.name)):
			_retire(pawn)
	return names


func _player_color(id: String) -> Color:
	var player: Dictionary = _state.get("players", {}).get(id, {})
	return Color.from_string(player.get("color", ""), Palette.PIECE_FALLBACK)


func _layout_board() -> void:
	if _tile_buttons.is_empty() or size.x < 100.0 or size.y < 100.0:
		return
	_points.clear()
	# 顶部多留一截给最上排的棋子
	var left := TILE_SIZE.x * 0.5 + 8.0
	var top := TILE_SIZE.y * 0.5 + 22.0
	var bottom := TILE_SIZE.y * 0.5 + 6.0
	var columns := _columns
	var rows := maxi(3, int((_tile_buttons.size() + 4 - columns * 2) / 2.0))
	var step_x := maxf(100.0, size.x - left * 2.0) / float(columns - 1)
	var step_y := maxf(100.0, size.y - top - bottom) / float(rows - 1)

	for index in _tile_buttons.size():
		var grid_position := _ring_grid_position(index, columns, rows)
		var center := Vector2(
			left + int(grid_position.x) * step_x,
			top + int(grid_position.y) * step_y,
		).round()
		_points.append(center)
		var button := _tile_buttons[index]
		button.position = (center - TILE_SIZE * 0.5).round()
	if _boss_button != null:
		var middle := Vector2(size.x * 0.5, (top + size.y - bottom) * 0.5)
		_boss_button.position = (middle - BOSS_CARD_SIZE * 0.5).round()
	queue_redraw()


func _ring_grid_position(index: int, columns: int, rows: int) -> Vector2i:
	var right_start := columns
	var bottom_start := right_start + rows - 2
	var left_start := bottom_start + columns
	if index < right_start:
		return Vector2i(index, 0)
	if index < bottom_start:
		return Vector2i(columns - 1, index - right_start + 1)
	if index < left_start:
		return Vector2i(columns - 1 - (index - bottom_start), rows - 1)
	return Vector2i(0, rows - 2 - (index - left_start))


func _draw() -> void:
	_draw_atmosphere()
	if _points.size() < 2:
		return
	var closed_points := _points.duplicate()
	closed_points.append(_points[0])
	draw_polyline(closed_points, Palette.ROAD_EDGE, 10.0)
	draw_polyline(closed_points, Palette.ROAD_FILL, 6.0)


func _draw_atmosphere() -> void:
	var palette: Array = Palette.REGION_PALETTES.get(_region_id, Palette.REGION_PALETTES["foothill"])
	draw_rect(Rect2(Vector2.ZERO, size), palette[0])
	var horizon := size.y * 0.52
	var back_mountains := PackedVector2Array([
		Vector2(0, size.y), Vector2(0, horizon + 23), Vector2(size.x * 0.18, horizon - 38),
		Vector2(size.x * 0.34, horizon + 10), Vector2(size.x * 0.52, horizon - 65),
		Vector2(size.x * 0.68, horizon + 5), Vector2(size.x * 0.84, horizon - 43),
		Vector2(size.x, horizon + 18), Vector2(size.x, size.y),
	])
	draw_colored_polygon(back_mountains, palette[1])
	var front_mountains := PackedVector2Array([
		Vector2(0, size.y), Vector2(0, size.y * 0.76), Vector2(size.x * 0.23, size.y * 0.57),
		Vector2(size.x * 0.43, size.y * 0.78), Vector2(size.x * 0.66, size.y * 0.5),
		Vector2(size.x * 0.82, size.y * 0.72), Vector2(size.x, size.y * 0.58),
		Vector2(size.x, size.y),
	])
	draw_colored_polygon(front_mountains, palette[2].darkened(0.38))
	for index in 8:
		var x := fmod(float(index * 97 + 35), maxf(size.x, 1.0))
		var y := fmod(float(index * 41 + 19), maxf(size.y * 0.46, 1.0))
		draw_rect(Rect2(Vector2(x, y).floor(), Vector2.ONE), Palette.SCENERY_STAR)
	draw_rect(Rect2(0, size.y - 27, size.x, 27), Palette.SCENERY_FOOTER)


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


func _boss_status(region: Dictionary, player_id: String) -> String:
	var players: Dictionary = _state.get("players", {})
	var player: Dictionary = players.get(player_id, {})
	var stage_progress: Dictionary = player.get("stageProgress", {})
	var progress: Dictionary = stage_progress.get(_region_id, {})
	if bool(progress.get("bossDefeated", false)):
		return "已击败 · 通往下一阶段"

	var requirement_labels: Array[String] = []
	var requirements_complete := true
	for requirement_value in region.get("requirements", []):
		if requirement_value is not Dictionary:
			continue
		var requirement: Dictionary = requirement_value
		var requirement_type := str(requirement.get("type", ""))
		var current := int(progress.get("laps", 0)) if requirement_type == "laps" else int(progress.get("eliteVictories", 0))
		var target := int(requirement.get("target", 0))
		requirements_complete = requirements_complete and current >= target
		var progress_name := "绕场进度" if requirement_type == "laps" else "精英胜场"
		requirement_labels.append("%s %d/%d" % [progress_name, current, target])

	if not requirements_complete:
		return " · ".join(PackedStringArray(requirement_labels))
	if bool(progress.get("bossKeyPurchased", false)):
		return "钥匙已备 · 可从守关门挑战"
	return "条件达成 · 在守关门购买钥匙"
