extends Control

## 只负责选点提示和可达标记。输入仍由棋盘原有的路点按钮接收。
signal cancelled
signal chosen(tile_id: int)

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const MapUse = preload("res://scripts/client/ui/board/map_scroll_use.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const MINT := Color("69ffe0")

var instance_id := ""
var origin := -1
var turn := 0
var player_id := ""
var kind := ""
var targets := {}
var cancel := Button.new()
var _buttons: Dictionary[int, Button] = {}
var _labels: Dictionary[int, String] = {}
var _title := Label.new()
var _prompt := Label.new()
var _preview := Label.new()
var _icon := TextureRect.new()
var _range := ""
var _walking := false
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
	cancel.tooltip_text = "右键或 Esc 取消，不消耗卷轴"
	cancel.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	cancel.pressed.connect(cancelled.emit)
	_center(cancel, 28, 104, 30)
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


func begin(state: Dictionary, card: Dictionary, info: Dictionary, region: Dictionary) -> void:
	player_id = state.activePlayerId
	origin = state.players[player_id].position
	turn = state.turn
	instance_id = card.instanceId
	kind = card.kind
	targets = MapUse.destinations(state, info, region)
	_title.text = info.name
	_icon.texture = Sprites.scroll_art(card.kind, info.category)
	_walking = info.mapConfig == "chooseMovement"
	_prompt.text = "点击高亮节点前进" if _walking else "点击高亮节点传送"
	if _walking:
		_range = "移动骰 D%d  ·  沿途效果照常触发" % state.playerDerived[player_id].movementSides
	elif info.mapConfig == "teleport":
		_range = "前方 1 至 %d 格" % targets.size()
	else:
		_range = "本阶段任意一格"
	_preview.text = _range
	_hover = -1
	_clock = 0.0
	show()
	set_process(true)


func finish() -> void:
	hide()
	set_process(false)
	targets.clear()
	_buttons.clear()
	_labels.clear()
	instance_id = ""
	player_id = ""
	kind = ""
	_icon.texture = null
	_title.text = ""
	_preview.text = ""


func mark(button: Button, tile: Dictionary) -> void:
	var id := int(tile.id)
	if not targets.has(id):
		button.disabled = true
		button.focus_mode = FOCUS_NONE
		button.mouse_default_cursor_shape = CURSOR_ARROW
		button.modulate = Color(0.53, 0.53, 0.6)
		button.tooltip_text += "\n本次移动无法抵达"
	else:
		_buttons[id] = button
		_labels[id] = tile.get("label", "落点")
		button.disabled = false
		button.focus_mode = FOCUS_ALL
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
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
		var color := Palette.GOLD_BRIGHT if selected else MINT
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
