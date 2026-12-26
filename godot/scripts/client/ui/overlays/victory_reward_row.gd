extends Button

const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Art = preload("res://scripts/client/ui/art/victory_art.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const WIDTH := 498
const INSET := 84
enum Mode { LABEL, DETAILS, PENDING }

var caption := Label.new()
var badge := Label.new()
var rarity_mark := RarityMark.new()
var note := Label.new()
var status := Label.new()
var actionable := false
var reveal := 1.0:
	set(value):
		if value != reveal:
			reveal = value
			queue_redraw()
var _icon: Texture2D
var _tone: Color
var _size: int
var _pending := false
var _text_width := 0.0


func _init() -> void:
	for mode in ["normal","hover","pressed","focus","disabled"]:
		add_theme_stylebox_override(mode, StyleBoxEmpty.new())
	custom_minimum_size = Vector2(WIDTH, 66)
	for label in [caption, badge, note, status]:
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.clip_text = true
		add_child(label)
	caption.add_theme_font_size_override("font_size", 24)
	Palette.apply_text_shadow(caption, 2)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(rarity_mark)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.max_lines_visible = 2
	note.add_theme_color_override("font_color", Palette.TEXT)
	note.add_theme_constant_override("line_spacing", 0)
	resized.connect(_layout)


func present_item(art: Texture2D, info: Dictionary, tag: String, mode := Mode.LABEL) -> void:
	present(art, info.name, info.description, tag, Palette.RARITY_LINE[info.rarity],
		mode, 32, info.rarity, info.categoryName)
	tooltip_text = "%s · %s\n%s" % [info.rarity, info.categoryName, Catalog.detail_text(info)]


func present(art: Texture2D, title: String, detail: String, tag: String, tone: Color,
		mode := Mode.LABEL, pixels := 32, grade := "", category := "") -> void:
	_icon = art
	_size = pixels
	_tone = tone
	_pending = mode == Mode.PENDING
	actionable = mode != Mode.LABEL
	focus_mode = FOCUS_ALL if actionable else FOCUS_NONE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if actionable else CURSOR_ARROW
	tooltip_text = ""
	caption.text = title
	caption.add_theme_color_override("font_color", tone)
	rarity_mark.present(grade)
	badge.text = category
	badge.visible = not category.is_empty()
	badge.add_theme_color_override("font_color", tone)
	note.text = detail.replace("\n", "  ")
	_text_width = Palette.FONT.get_string_size(note.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	status.text = tag
	status.add_theme_color_override("font_color", Palette.GOLD_BRIGHT if _pending else Palette.MUTED)
	accessibility_name = title + " · " + tag
	accessibility_description = ("%s · %s  " % [grade, category] if not grade.is_empty() else "") + detail
	_layout()
	queue_redraw()


func _layout() -> void:
	var width := maxf(size.x, WIDTH)
	var space := width - INSET - (44 if actionable else 20)
	var wrapped := _text_width > space
	var mid := floorf(size.y * 0.5) - (7 if wrapped else 0)
	caption.position = Vector2(INSET, mid - 24)
	caption.size = Vector2(width - INSET - 123, 28)
	var after_name := INSET + Palette.FONT.get_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 10
	rarity_mark.position = Vector2(after_name, mid - 14)
	badge.position = Vector2(after_name + rarity_mark.size.x + 5, mid - 20)
	badge.size = Vector2(Palette.FONT.get_string_size(badge.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, 20)
	note.position = Vector2(INSET, mid + 5)
	note.size = Vector2(space, 36 if wrapped else 18)
	status.position = Vector2(width - (150 if actionable else 132), mid - 19)
	status.size = Vector2(112, 18)


func _draw() -> void:
	var hot := actionable and not disabled and (is_hovered() or has_focus(true))
	var line := Palette.GOLD_BRIGHT if hot else (Palette.GOLD if _pending else Palette.BORDER_WARM.darkened(0.25))
	var fill := Palette.WOOD_GROUND.lerp(Palette.WOOD, 0.70 if _pending else 0.16)
	if hot:
		fill = Palette.BUTTON_HOVER_BG
	var rect := Rect2(Vector2.ZERO, size)
	draw_style_box(Palette.pixel_box(fill, line, 0, Palette.INK), rect)
	draw_rect(Rect2(7, 6, size.x - 14, 2), Color(line, 0.30))
	var center := Vector2(42, floorf(size.y / 2))
	draw_rect(Rect2(72, 13, 2, size.y - 26), Color(line, 0.55))
	Art.halo(self, center, 29, _tone.darkened(0.34))
	if reveal < 1.0:
		for i in 4:
			var dir := Vector2.from_angle(i * PI * 0.5 + 0.5 + reveal)
			var point := center + (dir * (22 + 5 * reveal)).round()
			Art.spark(self, point, roundi(4 * sin(PI * reveal)), _tone)
	if _icon == null:
		# 三张错开的牌背表示尚未翻开的卷轴。
		for i in [-1, 1, 0]:
			var at := center + Vector2(i * 12, 3 if i else -2)
			draw_texture_rect(Sprites.SCROLL_BACK_SMALL, Rect2(at - Vector2(13, 17), Vector2(26, 34)), false,
				Color.WHITE if i == 0 else Palette.MUTED)
	else:
		draw_texture_rect(_icon, Rect2(center - Vector2.ONE * _size / 2, Vector2.ONE * _size), false)
	if actionable:
		var x := size.x - (20 if hot else 24)
		for i in range(-3, 4):
			draw_rect(Rect2(x - absi(i) * 2, center.y - 1 + i * 2, 4, 2), line)
	if hot or _pending:
		for corner in [Vector2(5, 5), Vector2(5, size.y - 7), Vector2(size.x - 5, 5), size - Vector2(5, 7)]:
			Art.spark(self, corner, 3, line)
