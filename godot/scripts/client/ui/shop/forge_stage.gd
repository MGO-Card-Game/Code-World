extends Control

## 只根据事件队列的进度绘制，暂停、倍速、重复快照都不会另起一次落锤。
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const Hammer = preload("res://assets/shop/smith_hammer.png")
const Awakening = preload("res://scripts/client/ui/shop/oni_awakening.gd")
const Spark = preload("res://scripts/client/ui/art/pixel_sparks.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const HOT := Color("ff903c")

var _item: Texture2D
var _previous: Texture2D
var _tint: Color
var _inscription := false
var _preview := false
var progress := 1.0
var evolving: bool:
	get: return _previous != null


func _init() -> void:
	custom_minimum_size.y = 196
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	clip_contents = true


func present(kind: String, inscription: bool, previous_kind := "", preview := false) -> void:
	_preview = preview
	_item = Art.equipment_icon(kind)
	_previous = Art.equipment_icon(previous_kind) if not previous_kind.is_empty() else null
	_tint = Color("78e5ff") if inscription else HOT
	_inscription = inscription
	queue_redraw()


func animate(value: float) -> void:
	progress = value
	queue_redraw()


func _draw() -> void:
	if _item == null:
		return
	var hit := Visual.FORGE_STRIKE_AT
	var t := clampf((progress - hit) / (1.0 - hit), 0, 1)
	var pulse := 0.0 if _preview or progress < hit else exp(-10 * t)
	if evolving and progress >= hit:
		Awakening.draw_reveal(self, _item, t)
		return
	# 砧面已画在店景里。预览和实锤在同一位置，飞溅和回弹都跟随付款事件。
	var origin := Vector2(size.x / 2, size.y - 1)
	var lift := 0.0 if _preview else 18 * smoothstep(0.05, 0.65, t)
	var pos := origin + Vector2(0, -65 + roundf(5 * pulse - lift))
	for i in range(16, 0, -1):
		var w := 6 * i
		draw_rect(Rect2(pos.x - w, origin.y - i * 4, 2 * w, i * 4), Color(_tint, 0.042))
	var item := _previous if evolving else _item
	draw_texture_rect(item, Rect2(pos - Vector2(60, 59), Vector2(128, 128)), false, Color(Palette.INK, 0.7))
	draw_texture_rect(item, Rect2(pos - Vector2(64, 64), Vector2(128, 128)), false)
	if _preview:
		for p in [pos + Vector2(-68, -9), pos + Vector2(61, 27)]:
			Spark.star(self, p, 7, _tint)
			Spark.star(self, p, 4, Color("fff7c7"))
		return
	if t > 0 and t < 1:
		_sparks(pos, t)
		_finish_item(pos, t)
		for i in 10:
			var ray := Vector2.RIGHT.rotated(i * TAU / 10)
			var point := pos + ray * (35 + t * 34)
			draw_line(point.round(), (point + ray * (22 + 36 * pulse)).round(), Color(_tint, (1 - t) * 0.6), 2)
		Spark.diamond(self, pos, roundi(68 * pulse), Color("fff6ce", pulse))
	if t < 0.4:
		var angle := 1.08 * (1.0 - pow(minf(progress / hit, 1.0), 3)) + sin(t * PI * 2.5) * 0.54
		var pivot := origin + Vector2(86, -65)
		draw_set_transform(pivot, -PI * 0.5 + angle, Vector2.ONE * 6)
		draw_texture(Hammer, Vector2(-10, -18), Color(Color.WHITE, 1 - smoothstep(0.19, 0.4, t)))
		draw_set_transform(Vector2.ZERO)


func _finish_item(pos: Vector2, t: float) -> void:
	var light := Color(_tint.lerp(Palette.TEXT, 0.58), sin(PI * t))
	if _inscription:
		var radius := 40 + roundi(18 * (1.0 - t))
		Spark.ring(self, pos, radius, light, 0.48)
		for i in 6:
			var at := pos + Vector2.from_angle(TAU * i / 6 + t) * radius
			Spark.diamond(self, at, 6, Color(_tint, light.a))
			Spark.diamond(self, at, 3, light)
	else:
		for x in [-1, 1]:
			for row in 2:
				var at := pos + Vector2(x * 52, 16 + row * 11 - roundi(42 * t))
				for i in range(-4, 5):
					draw_rect(Rect2(at + Vector2(2 * i, absi(i) * 2), Vector2(2, 4)), light)


func _sparks(hit: Vector2, t: float) -> void:
	for i in 38:
		var life := t / (0.42 + (i * 19 % 17) * 0.035)
		if life >= 1:
			continue
		var velocity := Vector2(56 + i * 37 % 158, -65 - i * 29 % 213)
		if i % 2 == 0:
			velocity.x *= -1
		var point := hit + velocity * life + Vector2(0, 220 * life * life)
		var color := Color(_tint.lerp(Color("fff6ce"), (i % 4) * 0.27), 1.0 - life)
		draw_line(point.round(), (point - (velocity + Vector2(0, 440 * life)) * 0.027).round(), color, 2)
