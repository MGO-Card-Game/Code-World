class_name ScrollCard
extends Button

## 手牌里的一张卷轴。按钮本身只负责接收输入；悬停时抬起的是卡面，点击范围不动，
## 否则鼠标停在下沿时卡牌会反复抬起落下。

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")

const CARD_SIZE := Vector2(66, 92)
const LIFT := 5
const CHOSEN_LIFT := 16
const OUTLINE_WIDTH := 2

var card_name := ""
var narrow := false
var lift_face := true
var _exposed_width := CARD_SIZE.x
var _icon := "scroll"

var face := Panel.new()
var sigil_label := Label.new()
var name_label := Label.new()
var art := TextureRect.new()
var _inset := ColorRect.new()
var _plate := ColorRect.new()
var _selection_outline := Panel.new()
var _raised := false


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
	var outline := StyleBoxFlat.new()
	outline.draw_center = false
	outline.anti_aliasing = false
	outline.border_color = Palette.GOLD_BRIGHT
	outline.set_border_width_all(OUTLINE_WIDTH)
	_selection_outline.add_theme_stylebox_override("panel", outline)
	_place(_selection_outline, Rect2(Vector2.ZERO, CARD_SIZE).grow(OUTLINE_WIDTH))
	_selection_outline.hide()
	face.add_child(_selection_outline)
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
func set_narrow(value: bool, exposed_width := CARD_SIZE.x) -> void:
	if narrow != value or _exposed_width != exposed_width:
		narrow = value
		_exposed_width = exposed_width
		_arrange()


## 抬起和外框只作用在卡面，点同一位置可以连续选中或取消。
func set_chosen(chosen: bool) -> void:
	set_pressed_no_signal(chosen)
	_selection_outline.visible = chosen
	_set_raised(_raised)


func _arrange() -> void:
	var compact := narrow and not (toggle_mode and _raised)
	var map_strip := compact and not toggle_mode
	_plate.visible = not map_strip
	_inset.visible = not map_strip
	art.texture = Sprites.scaled(_icon, 12 if map_strip else 24)
	if map_strip:
		# 图标缩到左下角，保证整个落在露出的那一条里
		_place(art, Rect2(7, 74, 12, 12))
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		name_label.text = _wrap(card_name, 2)
		_place(name_label, Rect2(7, 25, 26, 48))
	else:
		# 战斗中保留原大的插图与牌框，把名称和图标排在露出的部分。
		var readable_width := clampf(_exposed_width, 30, CARD_SIZE.x) if compact else CARD_SIZE.x
		_place(_inset, Rect2(6, 6, 54, 46))
		_place(art, Rect2(floorf((readable_width - 24) / 2), 22 if compact else 18, 28, 28))
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var caption_width := readable_width - 7 if compact else 54.0
		var per_line := clampi(floori(caption_width / Palette.FONT_SIZE), 2, 4)
		var wrap_at := 2 if card_name.length() == 4 else mini(per_line, 3)
		name_label.text = _wrap(card_name, wrap_at) if card_name.length() > per_line else card_name
		_place(name_label, Rect2(6, 54, caption_width, 32))


## 纯英文数字的名称（如 D20）不拆开。
static func _wrap(text: String, per_line: int) -> String:
	if text.to_utf8_buffer().size() == text.length():
		return text
	var parts := PackedStringArray()
	for start in range(0, text.length(), per_line):
		parts.append(text.substr(start, per_line))
	return "\n".join(parts)


func _set_raised(value: bool) -> void:
	var hover_changed := _raised != value
	_raised = value
	if lift_face:
		face.position.y = -CHOSEN_LIFT if button_pressed else (-LIFT if _raised else 0)
	# 选中的牌只上抬，保持叠放顺序，让相邻牌的名称始终有一段露在外面。
	z_index = 10 if _raised else 0
	if toggle_mode and narrow and hover_changed:
		_arrange()


func _has_point(point: Vector2) -> bool:
	var in_button := Rect2(Vector2.ZERO, size).has_point(point)
	if not toggle_mode:
		return in_button
	var in_face := _face_rect().has_point(point)
	if not in_face and not in_button:
		return false
	# Godot 的鼠标分发采用节点顺序，抬高的卡面则按 z_index 绘制。
	# 重叠处优先交给最上层的可见牌面，露出的顶沿也能点中。
	for sibling in get_parent().get_children():
		if sibling is ScrollCard and sibling != self and sibling.visible:
			if (not in_face or sibling.z_index > z_index) and sibling._face_rect().has_point(position + point - sibling.position):
				return false
	return true


func _face_rect() -> Rect2:
	return Rect2(face.position, CARD_SIZE).grow(OUTLINE_WIDTH if button_pressed else 0)


static func _place(node: Control, rect: Rect2) -> void:
	node.position = rect.position
	node.size = rect.size


static func _ignore_mouse(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse(child)
