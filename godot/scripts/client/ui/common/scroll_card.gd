class_name ScrollCard
extends Button

## 手牌里的一张卷轴。按钮本身只负责接收输入；悬停时抬起的是卡面，点击范围不动，
## 否则鼠标停在下沿时卡牌会反复抬起落下。

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")

const CARD_SIZE := Vector2(72, 92)
const ART_RECT := Rect2(4, 4, 64, 64)
const ICON_RECT := Rect2(6, 6, 12, 12)
const NAME_HEIGHT := 18
const LINE_HEIGHT := 14
const LIFT := 5
const CHOSEN_LIFT := 10
const OUTLINE_WIDTH := 2

var card_name := ""
var rarity := ""
var lift_face := true
var _exposed_width := CARD_SIZE.x
var _pixel_scale := 1
var _small_badge: Texture2D
var _full_badge: Texture2D

var face := Panel.new()
var category_icon := Sprites.icon()
var temporary_badge := Label.new()
var back_mark := Sprites.icon(Sprites.SCROLL_BACK)
var name_label := Label.new()
var art := Sprites.icon()
var _plate := ColorRect.new()
var _selection_outline := Panel.new()
var _raised := false


## 领奖时以两倍像素绘制原卡面。手牌的命中区、叠放和选牌行为保持原尺寸。
func _init(pixel_scale := 1) -> void:
	_pixel_scale = pixel_scale
	custom_minimum_size = CARD_SIZE * _pixel_scale
	size = custom_minimum_size
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style in ["normal", "hover", "pressed", "disabled"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())

	var shadow := ColorRect.new()
	shadow.color = Palette.CARD_SHADOW
	_place(shadow, Rect2(-2, 2, CARD_SIZE.x, CARD_SIZE.y - 2))
	face.add_child(shadow)
	shadow.show_behind_parent = true
	_place(face, Rect2(Vector2.ZERO, CARD_SIZE))
	add_child(face)
	_place(art, ART_RECT)
	face.add_child(art)
	art.draw.connect(_draw_curse)
	# 素材自带一像素描边，直接叠在卡图上。
	category_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_place(category_icon, ICON_RECT)
	face.add_child(category_icon)
	# 左侧即使叠牌也能看见，避开上方的放大类别角标和下方两行牌名。
	temporary_badge.text = "临"
	temporary_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	temporary_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	temporary_badge.add_theme_font_size_override("font_size", Palette.FONT_SIZE * _pixel_scale)
	temporary_badge.add_theme_color_override("font_color", Palette.HEALING)
	temporary_badge.add_theme_stylebox_override("normal", Palette.flat_box(Palette.INK, Palette.HEALING, _pixel_scale, 0))
	_place(temporary_badge, Rect2(5, 38, 16, 16))
	temporary_badge.hide()
	face.add_child(temporary_badge)
	_place(back_mark, Rect2(Vector2.ZERO, CARD_SIZE))
	back_mark.hide()
	face.add_child(back_mark)
	face.add_child(_plate)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.add_theme_constant_override("line_spacing", -2 * _pixel_scale)
	name_label.add_theme_font_size_override("font_size", Palette.FONT_SIZE * _pixel_scale)
	Palette.apply_text_shadow(name_label, _pixel_scale)
	if _pixel_scale > 1:
		for icon: TextureRect in [art, category_icon, back_mark]:
			icon.stretch_mode = TextureRect.STRETCH_SCALE
			icon.texture_filter = TEXTURE_FILTER_NEAREST
	face.add_child(name_label)
	var outline := StyleBoxFlat.new()
	outline.draw_center = false
	outline.anti_aliasing = false
	outline.border_color = Palette.GOLD_BRIGHT
	outline.set_border_width_all(OUTLINE_WIDTH)
	_selection_outline.add_theme_stylebox_override("panel", outline)
	_place(_selection_outline, Rect2(Vector2.ZERO, CARD_SIZE).grow(OUTLINE_WIDTH))
	_selection_outline.draw.connect(_draw_selection)
	_selection_outline.hide()
	face.add_child(_selection_outline)
	_ignore_mouse(face)
	_arrange()

	mouse_entered.connect(_preview.bind(true))
	mouse_exited.connect(_set_raised.bind(false))
	focus_entered.connect(_preview.bind(false))
	focus_exited.connect(_set_raised.bind(false))


## info 为内容目录里的卷轴条目；暗牌传空字典。
func show_card(info: Dictionary, usable: bool, kind := "", back_name := "未知卷轴") -> void:
	var hidden := info.is_empty()
	card_name = back_name if hidden else str(info.get("name", ""))
	rarity = info.get("rarity", "")
	var ground: Color = Palette.RARITY_GROUND.get(rarity, Palette.CARD_BACK_GROUND)
	var edge: Color = Palette.RARITY_LINE.get(rarity, Palette.CARD_BACK_LINE)
	face.add_theme_stylebox_override("panel", Palette.flat_box(ground, edge, Palette.UNIT * _pixel_scale, 0))
	_plate.color = Palette.INK.lerp(ground, Palette.CARD_NAME_TINT)
	back_mark.visible = hidden
	temporary_badge.visible = "battleOnly" in info.get("keywords", [])
	_plate.visible = not hidden
	name_label.visible = not hidden
	if hidden:
		tooltip_text = ""
		accessibility_name = card_name
		accessibility_description = ""
		if toggle_mode:
			set_chosen(false)
	art.texture = null if hidden else Sprites.scroll_art(kind, info.get("category", ""))
	art.queue_redraw()
	_small_badge = null if hidden else Sprites.scroll_badge(info, true)
	_full_badge = null if hidden else Sprites.scroll_badge(info)
	_sync_badge()
	face.modulate = Color.WHITE if usable or hidden else Palette.CARD_UNUSABLE_TINT
	_arrange()


## 鬼牌被动持有。只在明牌图内画两排暗红倒刺，让叠牌露出的一侧也能辨认。
func _draw_curse() -> void:
	if rarity != "鬼牌" or art.texture == null:
		return
	for x in [0, 1]:
		for y in [28, 38, 48]:
			for i in 3:
				var edge := Vector2(art.size.x * x, 0)
				var offset := Vector2(-2 - 2 * i if x else 2 * i, y + i)
				art.draw_rect(Rect2(edge + offset * _pixel_scale, Vector2(2, 6 - 2 * i) * _pixel_scale), Palette.CURSE)


## 金色 PR 边框与选中描边接近，右上角另画一个像素勾。
func _draw_selection() -> void:
	var origin := Vector2(CARD_SIZE.x - 12, OUTLINE_WIDTH)
	_selection_outline.draw_rect(Rect2(origin, Vector2(14, 12)), Palette.GOLD_BRIGHT)
	for dot: Vector2 in [Vector2(2, 5), Vector2(4, 7), Vector2(6, 5), Vector2(8, 3), Vector2(10, 1)]:
		_selection_outline.draw_rect(Rect2(origin + dot, Vector2(2, 3)), Palette.INK)


func set_exposed_width(width: float) -> void:
	if _exposed_width != width:
		_exposed_width = width
		_arrange()


## 抬起和外框只作用在卡面，点同一位置可以连续选中或取消。
func set_chosen(chosen: bool) -> void:
	set_pressed_no_signal(chosen)
	_selection_outline.visible = chosen
	_set_raised(_raised)


## 地图选点期间保留金框。地图手牌不是战斗中的多选按钮。
func show_targeting(active: bool) -> void:
	_selection_outline.visible = active


func _sync_badge() -> void:
	# 悬停、键盘聚焦和领奖大卡只放大原角标，左上角位置不变。
	var large := _pixel_scale > 1 or _raised
	category_icon.texture = _full_badge if large else _small_badge
	category_icon.size = ICON_RECT.size * (2 if large else 1)


func _arrange() -> void:
	# 牌背始终铺满整张卡，叠放时只由邻牌遮挡。
	if back_mark.visible:
		name_label.text = card_name
		return
	# 卡图始终固定。叠放时牌名避开邻牌的阴影，放不下才按两字换行。
	var width := ART_RECT.size.x
	if not _raised:
		width = clampf(_exposed_width - ART_RECT.position.x - 3, 2 * Palette.FONT_SIZE, width)
	var text_width := Palette.FONT.get_string_size(card_name, HORIZONTAL_ALIGNMENT_LEFT, -1, Palette.FONT_SIZE).x
	name_label.text = _wrap(card_name, 2) if text_width > width else card_name
	var height := NAME_HEIGHT + LINE_HEIGHT * name_label.text.count("\n")
	var rect := Rect2(ART_RECT.position.x, CARD_SIZE.y - ART_RECT.position.y - height, width, height)
	_place(_plate, rect)
	_place(name_label, rect)


## 纯英文数字的名称（如 D20）不拆开。
static func _wrap(text: String, per_line: int) -> String:
	if text.to_utf8_buffer().size() == text.length():
		return text
	var parts := PackedStringArray()
	for start in range(0, text.length(), per_line):
		parts.append(text.substr(start, per_line))
	return "\n".join(parts)


## 仅在同一手牌区内跟随输入切换，避免预览相邻牌时回车仍操作上一张。
func _preview(pointer: bool) -> void:
	if is_inside_tree():
		var viewport := get_viewport()
		var other := viewport.gui_get_focus_owner() if pointer else viewport.gui_get_hovered_control()
		if other is ScrollCard and other != self and other.get_parent() == get_parent():
			if not pointer:
				other._set_raised(false)
			elif disabled or focus_mode == FOCUS_NONE:
				other.release_focus()
			else:
				grab_focus()
	_set_raised(true)


func _set_raised(value: bool) -> void:
	var hover_changed := _raised != value
	_raised = value
	if lift_face:
		face.position.y = -CHOSEN_LIFT if button_pressed else (-LIFT if _raised else 0)
	# 选中的牌只上抬，保持叠放顺序，让相邻牌的名称始终有一段露在外面。
	z_index = 10 if _raised else 0
	if hover_changed:
		_sync_badge()
		if _exposed_width < CARD_SIZE.x:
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
	# 金色描边只作装饰，不能截走相邻牌底部露出的点击区域。
	return Rect2(face.position, CARD_SIZE)


func _place(node: Control, rect: Rect2) -> void:
	node.position = rect.position * _pixel_scale
	node.size = rect.size * _pixel_scale


static func _ignore_mouse(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse(child)
