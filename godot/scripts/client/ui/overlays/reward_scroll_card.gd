extends Button

## 整张牌都是命中区，只有上面的卡面升降。效果文字常驻，悬停时另给出关键词和规则术语释义。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Art = preload("res://scripts/client/ui/art/victory_art.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const WIDTH := 244
const HEIGHT := 290
const PICTURE := Rect2(58, 16, 128, 128)

var kind: String
var rarity: String
var face := Control.new()
var effect := Label.new()
var selected := false
var _tone: Color
var _picture: Texture2D
var _glyph: Texture2D
var _slide: Tween
var _over := false


func _init(id: String) -> void:
	kind = id
	var info := Catalog.scroll_info(id)
	rarity = info.rarity
	_tone = Palette.RARITY_LINE[rarity]
	_picture = Sprites.scroll_art(id, info.category)
	_glyph = Sprites.scroll_badge(info)
	custom_minimum_size = Vector2(WIDTH, HEIGHT + 14)
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for mode in ["normal","hover","pressed","focus","disabled"]:
		add_theme_stylebox_override(mode, StyleBoxEmpty.new())
	face.position.y = 10
	face.size = Vector2(WIDTH, HEIGHT)
	face.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	face.draw.connect(_draw_face)
	add_child(face)
	_label(Label.new(), info.name, Rect2(6, 149, WIDTH - 12, 31), Palette.TEXT, 24)
	_label(Label.new(), rarity, Rect2(WIDTH - 51, 19, 38, 22), _tone)
	_label(Label.new(), info.categoryName, Rect2(8, 181, WIDTH - 16, 20), _tone)
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect.add_theme_constant_override("line_spacing", 2)
	_label(effect, Modal.wrapped_description(info), Rect2(15, 201, WIDTH - 30, 76), Palette.TEXT)
	effect.name = "Effect"
	accessibility_name = "%s · %s · %s" % [info.name, rarity, info.categoryName]
	accessibility_description = Catalog.detail_text(info)
	tooltip_text = accessibility_description if accessibility_description != info.description else ""
	mouse_entered.connect(_hover.bind(true))
	mouse_exited.connect(_hover.bind(false))
	focus_entered.connect(_refresh)
	focus_exited.connect(_refresh)


func _label(label: Label, caption: String, rect: Rect2, tint: Color, pixels := 12) -> void:
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_size_override("font_size", pixels)
	Palette.apply_text_shadow(label, pixels / 12)
	label.position = rect.position
	label.size = rect.size
	face.add_child(label)


func set_selected(active: bool) -> void:
	if selected != active:
		selected = active
		_refresh()


func _hover(active: bool) -> void:
	_over = active
	_refresh()


func _refresh() -> void:
	face.queue_redraw()
	if _slide != null:
		_slide.kill()
	var rise := 10 if selected else (5 if not disabled and (_over or has_focus()) else 0)
	_slide = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_slide.tween_property(face, "position:y", 10 - rise, 0.12)


func _draw_face() -> void:
	var bright := not disabled and (_over or has_focus())
	var border := Palette.GOLD_BRIGHT if selected else (_tone.lightened(0.24) if bright else _tone)
	var ground: Color = Palette.RARITY_GROUND[rarity]
	var rect := Rect2(Vector2.ZERO, face.size)
	face.draw_rect(Rect2(3, 6, WIDTH - 6, HEIGHT - 2), Color(Palette.INK, 0.86))
	var fill := Palette.INK.lerp(ground, 0.34 if bright or selected else 0.19)
	face.draw_style_box(Palette.pixel_box(fill, border, 0, ground.darkened(0.35)), rect)
	face.draw_rect(rect.grow(-9), Color(border, 0.27), false, 1)
	Art.halo(face, PICTURE.get_center(), 104, ground)
	face.draw_rect(PICTURE.grow(4), Palette.INK)
	face.draw_rect(PICTURE.grow(2), _tone.darkened(0.18))
	face.draw_texture_rect(_picture, PICTURE, false)
	var badge := Rect2(17, 17, 30, 32)
	face.draw_rect(badge, Palette.INK)
	face.draw_rect(badge, Color(_tone, 0.6), false, 2)
	face.draw_texture(_glyph, badge.position + Vector2(3, 4))
	face.draw_rect(Rect2(WIDTH - 49, 8, 34, 38), ground.darkened(0.58))
	for i in 5:
		face.draw_rect(Rect2(WIDTH - 49 + i * 3, 46 + i * 2, 34 - i * 6, 2), ground.darkened(0.58))
	for side: int in [-1, 1]:
		var x := WIDTH / 2 + side * 39
		face.draw_rect(Rect2(x if side > 0 else x - 58, 190, 58, 2), Color(_tone, 0.45))
		Art.spark(face, Vector2(x, 190), 3, _tone)
		for end in [0, 1]:
			var corner := Vector2(10 if side < 0 else WIDTH - 10, 10 if end == 0 else HEIGHT - 10)
			Art.spark(face, corner, 4, border)
		if rarity in ["SR","PR"]:
			Art.spark(face, Vector2(WIDTH / 2 + side * 88, 89 - side * 13), 5, _tone)
			Art.spark(face, Vector2(WIDTH / 2 + side * 80, 99 - side * 13), 2, Palette.TEXT)
	if selected:
		face.draw_rect(rect.grow(1), Palette.GOLD_BRIGHT, false, 3)
		face.draw_rect(Rect2(WIDTH - 50, 103, 34, 30), Palette.INK)
		face.draw_rect(Rect2(WIDTH - 48, 105, 30, 26), Palette.GOLD_BRIGHT)
		for dot: Vector2 in [Vector2(-9, -1), Vector2(-5, 3), Vector2(-1, -1), Vector2(3, -5), Vector2(7, -9)]:
			face.draw_rect(Rect2(Vector2(WIDTH - 34, 118) + dot, Vector2(5, 6)), Palette.INK)
