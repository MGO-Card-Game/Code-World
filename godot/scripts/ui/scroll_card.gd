class_name ScrollCard
extends Button

## 手牌里的一张卷轴。按钮本身只负责接收输入；悬停时抬起的是卡面，点击范围不动，
## 否则鼠标停在下沿时卡牌会反复抬起落下。

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")

const CARD_SIZE := Vector2(66, 92)
const LIFT := 5

var card_name := ""
var narrow := false
var _icon := "scroll"

var face := Panel.new()
var sigil_label := Label.new()
var name_label := Label.new()
var art := TextureRect.new()
var _inset := ColorRect.new()
var _plate := ColorRect.new()
var _selection_mark := SelectionMark.new()
var _raised := false


class SelectionMark extends Control:
	func _draw() -> void:
		draw_rect(Rect2(4, 2, size.x - 8, 3), Palette.GOLD_BRIGHT)
		# 紧叠时只露出牌面左边，把勾记放在类别字旁而不是右上角。
		draw_rect(Rect2(23, 6, 12, 12), Palette.INK)
		draw_rect(Rect2(24, 7, 10, 10), Palette.GOLD_BRIGHT)
		draw_polyline(PackedVector2Array([Vector2(25, 12), Vector2(28, 15), Vector2(33, 9)]), Palette.INK, 2.0)


func _init() -> void:
	custom_minimum_size = CARD_SIZE
	size = CARD_SIZE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style in ["normal", "hover", "pressed", "disabled"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())

	var shadow := ColorRect.new()
	shadow.color = Palette.CARD_SHADOW
	_place(shadow, Rect2(-3, 3, CARD_SIZE.x, CARD_SIZE.y - 3))
	face.add_child(shadow)
	shadow.show_behind_parent = true
	_place(face, Rect2(Vector2.ZERO, CARD_SIZE))
	add_child(face)
	_inset.color = Palette.CARD_INSET
	face.add_child(_inset)
	art.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	face.add_child(art)
	_plate.color = Palette.CARD_NAME_PLATE
	_place(_plate, Rect2(6, 54, 54, 32))
	face.add_child(_plate)
	name_label.add_theme_constant_override("line_spacing", -1)
	Palette.apply_text_shadow(name_label, 1)
	face.add_child(name_label)
	var badge := ColorRect.new()
	badge.color = Palette.INK
	_place(badge, Rect2(6, 6, 16, 17))
	face.add_child(badge)
	sigil_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sigil_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(sigil_label, Rect2(6, 6, 16, 17))
	face.add_child(sigil_label)
	_place(_selection_mark, Rect2(Vector2.ZERO, CARD_SIZE))
	_selection_mark.hide()
	face.add_child(_selection_mark)
	_ignore_mouse(face)
	_arrange()

	mouse_entered.connect(_set_raised.bind(true))
	mouse_exited.connect(_set_raised.bind(false))
	focus_entered.connect(_set_raised.bind(true))
	focus_exited.connect(_set_raised.bind(false))


## info 为内容目录里的卷轴条目；暗牌传空字典。
func show_card(info: Dictionary, usable: bool) -> void:
	var hidden := info.is_empty()
	card_name = "未知卷轴" if hidden else str(info.get("name", ""))
	var rarity: String = info.get("rarity", "")
	face.add_theme_stylebox_override("panel", Palette.pixel_box(
		Palette.RARITY_GROUND.get(rarity, Palette.CARD_BACK_GROUND),
		Palette.RARITY_LINE.get(rarity, Palette.CARD_BACK_LINE), 0))
	var sigil: String = info.get("categorySigil", "")
	sigil_label.text = "?" if hidden else sigil
	_icon = Sprites.SCROLL_ICONS.get(sigil, "scroll")
	face.modulate = Color.WHITE if usable or hidden else Palette.CARD_UNUSABLE_TINT
	_arrange()


## 叠得紧时只露出左边一条，名称改成每行两个字靠左竖排。
func set_narrow(value: bool) -> void:
	if narrow != value:
		narrow = value
		_arrange()


## 战斗可以同时选择多张。选中的上沿始终露出；焦点或悬停只临时把卡面带到最前。
func set_chosen(chosen: bool) -> void:
	set_pressed_no_signal(chosen)
	_selection_mark.visible = chosen
	_set_raised(_raised)


func _arrange() -> void:
	_plate.visible = not narrow
	_inset.visible = not narrow
	art.texture = Sprites.scaled(_icon, 12 if narrow else 24)
	if narrow:
		# 图标缩到左下角，保证整个落在露出的那一条里
		_place(art, Rect2(7, 74, 12, 12))
		_place(name_label, Rect2(7, 25, 26, 48))
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		name_label.text = _wrap(card_name, 2)
	else:
		_place(_inset, Rect2(6, 6, 54, 46))
		_place(art, Rect2(21, 18, 28, 28))
		_place(name_label, Rect2(6, 54, 54, 32))
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.text = _wrap(card_name, 3) if card_name.length() > 4 else card_name


## 纯英文数字的名称（如 D20）不拆开。
static func _wrap(text: String, per_line: int) -> String:
	if text.to_utf8_buffer().size() == text.length():
		return text
	var parts := PackedStringArray()
	for start in range(0, text.length(), per_line):
		parts.append(text.substr(start, per_line))
	return "\n".join(parts)


func _set_raised(value: bool) -> void:
	_raised = value
	face.position.y = -LIFT if _raised or button_pressed else 0
	z_index = 10 if _raised else 0


static func _place(node: Control, rect: Rect2) -> void:
	node.position = rect.position
	node.size = rect.size


static func _ignore_mouse(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse(child)
