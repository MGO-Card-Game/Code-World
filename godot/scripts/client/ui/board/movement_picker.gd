extends Control

## 只负责选点提示和可达标记。输入仍由棋盘原有的路点按钮接收。
signal cancelled
signal chosen(tile_id: int, args: Dictionary)

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const MapUse = preload("res://scripts/client/ui/board/map_scroll_use.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const MINT := Color("69ffe0")

var instance_id := ""
var origin := -1
var turn := 0
var player_id := ""
var kind := ""
var roll_choice := {}
var targets := {}
var cancel := Button.new()
var routes := HBoxContainer.new()
var _buttons: Dictionary[int, Button] = {}
var _labels: Dictionary[int, String] = {}
var _title := Label.new()
var _prompt := Label.new()
var _preview := Label.new()
var _icon := TextureRect.new()
var _range := ""
var _walking := false
var _placing := false
var _hover := -1
var _clock := 0.0


func _ready() -> void:
	hide()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 3
	var header := HBoxContainer.new()
	header.mouse_filter = MOUSE_FILTER_IGNORE
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 10)
	_center(header, -65, 340, 34)
	_icon.custom_minimum_size = Vector2(32, 32)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.size_flags_vertical = SIZE_SHRINK_CENTER
	_icon.texture_filter = TEXTURE_FILTER_NEAREST
	_icon.mouse_filter = MOUSE_FILTER_IGNORE
	header.add_child(_icon)
	_title.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	_title.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	header.add_child(_title)
	_center(_prompt, -23, 340, 18)
	_center(_preview, -2, 440, 18)
	_preview.add_theme_color_override("font_color", MINT)
	for label: Label in [_title, _prompt, _preview]:
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		Palette.apply_text_outline(label, 1)
	Palette.style_ghost_button(cancel)
	cancel.text = "取消  Esc"
	cancel.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	cancel.pressed.connect(cancelled.emit)
	_center(cancel, 28, 104, 30)
	routes.alignment = BoxContainer.ALIGNMENT_CENTER
	routes.add_theme_constant_override("separation", 12)
	_center(routes, 66, 400, 30)
	routes.hide()
	set_process(false)


func _center(node: Control, y: float, width: float, height: float) -> void:
	add_child(node)
	node.anchor_left = 0.5
	node.anchor_right = 0.5
	node.anchor_top = 0.46
	node.anchor_bottom = 0.46
	node.offset_left = -width * 0.5
	node.offset_right = width * 0.5
	node.offset_top = y
	node.offset_bottom = y + height


func begin(state: Dictionary, region: Dictionary, card: Dictionary = {}) -> void:
	_placing = false
	player_id = state.activePlayerId
	origin = state.players[player_id].position
	turn = state.turn
	instance_id = card.get("instanceId", "")
	kind = card.get("kind", "steadyAdvance")
	roll_choice = state.phase.movementChoice if card.is_empty() else {}
	if not roll_choice.is_empty():
		_walking = true
		targets = MapUse.walking_destinations(state, roll_choice.minSteps, roll_choice.maxSteps)
		_title.text = Catalog.blessing_info(kind).name
		_icon.texture = Sprites.reward_icon(kind)
		_range = "前进 %d 步" % roll_choice.minSteps if roll_choice.minSteps == roll_choice.maxSteps else "%d～%d 步" % [roll_choice.minSteps, roll_choice.maxSteps]
		cancel.tooltip_text = "右键或 Esc 取消，保留移动机会"
	else:
		var info := Catalog.scroll_info(kind)
		targets = MapUse.destinations(state, info, region)
		_title.text = info.name
		_icon.texture = Sprites.scroll_art(kind, info.category)
		_walking = info.mapConfig == "chooseMovement"
		_placing = info.mapConfig == "placeTrap"
		if _placing:
			_range = "本区域每格限一个，营地和守关门禁放"
		elif _walking:
			_range = "移动骰 D%d" % state.playerDerived[player_id].movementSides
		elif info.mapConfig == "teleport":
			_range = "前方 1 至 %d 格" % targets.size()
		else:
			_range = "本阶段任意一格"
		cancel.tooltip_text = "右键或 Esc 取消，不消耗卷轴"
	_prompt.text = "点击高亮节点前进" if _walking else "点击高亮节点传送"
	if _placing:
		_prompt.text = "点击高亮格放置陷阱 · 不消耗移动"
	_preview.text = _range
	_hover = -1
	_clock = 0.0
	show()
	set_process(true)


func finish() -> void:
	hide()
	set_process(false)
	_clear_routes()
	targets.clear()
	_buttons.clear()
	_labels.clear()
	instance_id = ""
	player_id = ""
	kind = ""
	roll_choice = {}
	_icon.texture = null
	_title.text = ""
	_preview.text = ""


func _clear_routes() -> void:
	routes.hide()
	for button in routes.get_children():
		routes.remove_child(button)
		button.queue_free()


func choose_tile(id: int) -> void:
	if not targets.has(id):
		return
	var target: Dictionary = targets[id]
	if not target.has("routes"):
		chosen.emit(id, target.args)
		return
	_clear_routes()
	_prompt.text = "%s · 选择前进步数" % _labels[id]
	for distance: int in target.routes:
		var button := Button.new()
		button.text = "前进 %d 步" % distance
		button.custom_minimum_size.x = 114
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		Palette.style_primary_button(button, Palette.FONT_SIZE)
		button.pressed.connect(chosen.emit.bind(id, {"distance": distance}))
		routes.add_child(button)
	routes.show()
	routes.get_child(0).grab_focus()


func mark(button: Button, tile: Dictionary) -> void:
	var id := int(tile.id)
	if not targets.has(id):
		button.disabled = true
		button.focus_mode = FOCUS_NONE
		button.mouse_default_cursor_shape = CURSOR_ARROW
		button.modulate = Color(0.53, 0.53, 0.6)
		button.tooltip_text += "\n此格不能放置陷阱" if _placing else "\n本次移动无法抵达"
	else:
		_buttons[id] = button
		_labels[id] = tile.get("label", "落点")
		button.disabled = false
		button.focus_mode = FOCUS_ALL
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		if not _placing:
			button.tooltip_text += "\n点击前进至此" if _walking else "\n点击传送至此"
		if not targets[id].hint.is_empty():
			button.tooltip_text += "  ·  " + targets[id].hint
	button.accessibility_name = button.tooltip_text


func _process(delta: float) -> void:
	_clock += delta
	var hovered := -1
	for id: int in _buttons:
		var button := _buttons[id]
		if button.is_hovered():
			hovered = id
			break
		if button.has_focus():
			hovered = id
	if _hover != hovered:
		_hover = hovered
		_preview.text = _range
		if _hover >= 0:
			_preview.text = _labels[_hover]
			if not targets[_hover].hint.is_empty():
				_preview.text += "  ·  " + targets[_hover].hint
	queue_redraw()


func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(_clock * 5)
	for id: int in _buttons:
		var point := _buttons[id].get_global_rect().get_center() - global_position
		var selected := id == _hover
		var color := Palette.GOLD_BRIGHT if selected else (Color("ff9860") if _placing else MINT)
		var radius := 24 if selected else 21
		var length := 10 if selected else 7
		if selected or targets.size() <= 3:
			draw_circle(point, radius + 2 + pulse * 2, Color(color, 0.12 + 0.08 * pulse))
		for corner: Vector2 in [Vector2(-1,-1), Vector2(1,-1), Vector2(-1,1), Vector2(1,1)]:
			var p := point + corner * radius
			for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
				var end := p - corner * axis * length
				draw_line(p, end, Palette.INK, 4)
				draw_line(p, end, Color(color, 1.0 if selected else 0.74 + 0.26 * pulse), 2)
