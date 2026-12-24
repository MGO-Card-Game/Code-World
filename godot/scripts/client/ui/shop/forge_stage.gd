extends Control

## 只根据事件队列的进度绘制，暂停、倍速、重复快照都不会另起一次落锤。
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const Hammer = preload("res://assets/shop/smith_hammer.png")
const Awakening = preload("res://scripts/client/ui/shop/oni_awakening.gd")
const Spark = preload("res://scripts/client/ui/art/pixel_sparks.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const STEEL := Color("8580a5")
const HOT := Color("ff903c")

var _item: Texture2D
var _previous: Texture2D
var _tint: Color
var _inscription := false
var progress := 1.0
var evolving: bool:
	get: return _previous != null


func _init() -> void:
	custom_minimum_size.y = 196
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	clip_contents = true


func present(kind: String, inscription: bool, previous_kind := "") -> void:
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
	var pulse := 0.0 if progress < hit else exp(-10 * t)
	var center := Vector2(floorf(size.x * 0.5), floorf(size.y * 0.64))
	var origin := center + Vector2(0, roundf(5 * pulse))
	if evolving and progress >= hit:
		Awakening.draw_reveal(self, _item, t)
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("130e21"))
	for i in 28:
		var ember := Vector2(fmod(i * 91, size.x), size.y - fmod(i * 51 + progress * 64, size.y))
		draw_rect(Rect2(ember.floor(), Vector2(2, 2 + i % 3)), Color(_tint, 0.22 + 0.15 * (i % 3)))
	for i in range(16, 0, -1):
		draw_circle(center, (8 + 2 * pulse) * i, Color(_tint, 0.018 + pulse * 0.04))
	_anvil(origin)
	var rise := 34.0 * smoothstep(0.03, 0.60, t)
	var pos := origin - Vector2(0, 31 + roundf(rise))
	for i in 10:
		var ray := Vector2.RIGHT.rotated(i * TAU / 10)
		var start := pos + ray * (38 + t * 14)
		draw_line(start.round(), (start + ray * (14 + 44 * pulse)).round(), Color(_tint, t * 0.35 + pulse * 0.5), 2)
	if t > 0.18 and t < 1.0:
		_finish_item(pos, inverse_lerp(0.18, 1.0, t))
	draw_texture_rect(_previous if evolving else _item, Rect2(pos - Vector2(32, 32), Vector2(64, 64)), false)
	if t > 0:
		_sparks(origin - Vector2(0, 40), t)
		draw_circle(origin - Vector2(0, 40), 55 * pulse, Color("fff6ce", pulse))
	if t < 0.4:
		# 锤柄末端是支点，落锤加速，触砧后回弹。
		var angle := 1.08 * (1.0 - pow(minf(progress / hit, 1.0), 3)) + sin(t * PI * 2.5) * 0.54
		var pivot := origin + Vector2(70, -47)
		draw_set_transform(pivot, -PI * 0.5 + angle, Vector2.ONE * 5)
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


func _anvil(at: Vector2) -> void:
	draw_set_transform(at, 0, Vector2.ONE * 3)
	var shadow := Color("21182e")
	var iron := Color("4a4265")
	draw_rect(Rect2(-37, 21, 74, 2), Color("0c0914"))
	# 从砧角到砧脚逐层收窄，左右边缘分别映出炉火和锻件的光。
	for band in [[-33, 24, 0, 2], [-31, 24, 2, 2], [-27, 23, 4, 2], [-21, 21, 6, 2],
			[-14, 16, 8, 2], [-11, 13, 10, 2], [-9, 11, 12, 3], [-12, 14, 15, 2],
			[-17, 18, 17, 1], [-21, 22, 18, 4]]:
		var strip := Rect2(band[0], band[2], band[1] - band[0], band[3])
		draw_rect(strip.grow(1), shadow)
		draw_rect(strip, iron)
		draw_rect(Rect2(strip.position.x, strip.position.y, 2, strip.size.y), HOT)
		draw_rect(Rect2(strip.end.x - 3, strip.position.y, 3, strip.size.y), STEEL)
	draw_rect(Rect2(-33, 0, 57, 1), Color("fff0c2"))
	draw_rect(Rect2(-29, 1, 51, 2), STEEL)
	draw_rect(Rect2(-22, 1, 32, 1), _tint)
	draw_rect(Rect2(-20, 5, 40, 1), shadow)
	draw_rect(Rect2(-10, 9, 21, 6), shadow)
	draw_rect(Rect2(-19, 18, 40, 1), STEEL)
	for x in [-15, 15]:
		draw_rect(Rect2(x - 2, 19, 4, 3), shadow)
		draw_rect(Rect2(x - 1, 19, 2, 1), HOT)
	for y in range(-4, 5):
		var w := 4 - absi(y)
		draw_rect(Rect2(-w, 11 + y, w * 2 + 1, 1), _tint if w < 2 else STEEL)
	draw_rect(Rect2(-1, 10, 3, 3), shadow)
	draw_rect(Rect2(0, 11, 1, 1), Color.WHITE)
	draw_set_transform(Vector2.ZERO)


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
