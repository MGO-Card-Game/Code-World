extends Control

## 只使用 battleStarted 这一段的进度。切换倍率和重复广播都不产生独立的计时器。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
var name_a := Label.new()
var name_b := Label.new()
var versus := Label.new()
var _stacked := false
var _center := Vector2.ZERO
var _half_height := 0
var _travel := 0


func _init() -> void:
	for label: Label in [name_a, name_b, versus]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = MOUSE_FILTER_IGNORE
		Palette.apply_text_outline(label, 3)
		add_child(label)
	versus.text = "VS"
	versus.add_theme_font_size_override("font_size", 36)
	versus.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	resized.connect(_arrange)


func present(a: String, b: String, color_a: Color, color_b: Color, stacked: bool) -> void:
	name_a.text = a
	name_b.text = b
	name_a.add_theme_color_override("font_color", color_a.lightened(0.38))
	name_b.add_theme_color_override("font_color", color_b.lightened(0.38))
	_stacked = stacked
	accessibility_name = "%s 对阵 %s" % [a, b]
	_arrange()


func animate(progress: float) -> void:
	modulate.a = (0.65 + 0.35 * smoothstep(0.0, 0.14, progress)) * (1.0 - smoothstep(0.72, 1.0, progress))
	var travel := 2 * roundi(9.0 * (1.0 - smoothstep(0.0, 0.24, progress)))
	if _travel != travel:
		_travel = travel
		_place_names()


func _arrange() -> void:
	if size.x < 1 or size.y < 1:
		return
	var mid := floorf(size.y / 2)
	_center = Vector2(floorf(size.x / 2), Giants.midpoint(size) if _stacked else minf(mid, size.y - 240))
	var width := floorf(minf(492, size.x * 0.46) if _stacked else minf(620, _center.x - 82))
	var font_size := 24 if _stacked else 36
	for label: Label in [name_a, name_b]:
		for candidate: int in [36, 24, 12]:
			if candidate <= font_size and (candidate == 12 or Palette.FONT.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, candidate).x <= width):
				font_size = candidate
				break
	_half_height = 42 if _stacked else 44
	versus.add_theme_font_size_override("font_size", 12 if _stacked else 36)
	for label: Label in [name_a, name_b]:
		label.add_theme_font_size_override("font_size", font_size)
		var wrap := Palette.FONT.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
		label.size = Vector2(width, 30 if _stacked else 52)
	versus.size = Vector2(72, 16 if _stacked else 52)
	versus.position = _center - versus.size * 0.5
	_place_names()
	queue_redraw()


func _place_names() -> void:
	if _stacked:
		var delta := Vector2(0, 26 + floorf(_travel / 9.0))
		name_a.position = _center - name_a.size * 0.5 + delta
		name_b.position = _center - name_b.size * 0.5 - delta
	else:
		var delta := Vector2(56 + _travel + name_a.size.x / 2, 0)
		name_a.position = _center - name_a.size * 0.5 - delta
		name_b.position = _center - name_b.size * 0.5 + delta


func _draw() -> void:
	# 横幅的明暗和装饰线都对齐 2 像素的画布网格。
	var span := mini(floori(size.x * 0.25), 260) if _stacked else mini(760, floori(size.x / 2))
	var origin := _center - Vector2(span, _half_height)
	draw_rect(Rect2(origin, Vector2(span * 2, _half_height * 2)), Color(Palette.INK, 0.78))
	for direction: int in [-1, 1]:
		var y := _center.y + direction * _half_height
		for step in 6:
			var stripe_y := y + step * 2 * direction - (2 if direction < 0 else 0)
			draw_rect(Rect2(origin.x, stripe_y, span * 2, 2), Color(Palette.INK, 0.65 - step * 0.1))
		draw_rect(Rect2(origin.x + 20, y - 1, span * 2 - 40, 2), Color(Palette.GOLD, 0.55))
		draw_rect(Rect2(_center.x - 44, y - 1, 88, 2), Palette.GOLD)
		for row in range(-2, 3):
			var half := (3 - absi(row)) * 2
			draw_rect(Rect2(_center.x - half, y + row * 2 - 1, half * 2, 2), Palette.GOLD_BRIGHT)
