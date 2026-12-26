extends RefCounted

## 落锤后的 1.6 秒。所有轨迹只取决于队列进度，跳过、回座时直接呈现成刀。
const DUSK = preload("res://assets/shop/oni_dusk.png")
const MASK = preload("res://assets/shop/oni_mask.png")
const GOLD := Color("ffcf68")
const IVORY := Color("fff9cb")
const SCARLET := Color("ff3649")
const EDGE := Color("270f27")
const CUT := Vector2(0.758, -0.652)


static func draw_reveal(canvas: Control, blade: Texture2D, t: float) -> void:
	var backdrop := DUSK.get_size() * 2
	var corner := ((canvas.size - backdrop) * 0.5).round()
	var center := corner + Vector2(288, 102)
	var flash := 1.0 - smoothstep(0.0, 0.16, t)
	if t < 1.0:
		_dusk(canvas, corner, backdrop, t)
	_embers(canvas, center, t)
	_halo(canvas, center, t)
	if t < 0.63:
		_mask(canvas, center, t)
	if t >= 0.35:
		_blade(canvas, center, blade, t)
	if t > 0.30 and t < 0.61:
		_slash(canvas, center, (t - 0.30) / 0.31)
	if flash > 0:
		_glint(canvas, center, 136 * flash)


## 夕照从砧面上方浮现，边缘渐隐，保留两侧炉火与铁匠。
static func _dusk(canvas: Control, corner: Vector2, extent: Vector2, t: float) -> void:
	var xs := [0, 100, int(extent.x) - 100, int(extent.x)]
	var ys := [0, 40, int(extent.y) - 40, int(extent.y)]
	var ink := Color("816388").lerp(Color.WHITE, smoothstep(0.31, 0.58, t))
	ink.a = 1.0 - smoothstep(0.76, 1.0, t)
	for x in 3:
		for y in 3:
			var points := PackedVector2Array()
			var uvs := PackedVector2Array()
			var colors := PackedColorArray()
			for step: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]:
				var i := x + step.x
				var j := y + step.y
				var pos := Vector2(xs[i], ys[j])
				points.append(corner + pos)
				uvs.append(pos / extent)
				colors.append(ink if i in [1, 2] and j in [1, 2] else Color(ink, 0))
			canvas.draw_primitive(points, colors, uvs, DUSK)


static func _mask(canvas: Control, center: Vector2, t: float) -> void:
	# 沿刀刃切成两片，各自向法线方向飞散。两片共用原图的纹理坐标。
	var split := smoothstep(0.375, 0.64, t)
	var alpha := smoothstep(0.02, 0.13, t) * (1 - split)
	var half := MASK.get_size() * (1.45 + 0.33 * smoothstep(0.0, 0.36, t))
	var normal := Vector2(CUT.y, -CUT.x)
	for side: int in [1, -1]:
		var uv := PackedVector2Array([Vector2(0, 1), Vector2(1, 0), Vector2.ZERO if side == 1 else Vector2.ONE])
		var points := PackedVector2Array()
		for point: Vector2 in uv:
			points.append((center + (point * 2 - Vector2.ONE) * half + normal * side * split * 74).round())
		canvas.draw_colored_polygon(points, Color(Color.WHITE, alpha), uv, MASK)
		var eye := center + Vector2(-side * 0.42, 0.13) * half + normal * side * split * 74
		var glow := alpha * smoothstep(0.11, 0.25, t)
		canvas.draw_line(eye - Vector2(26, 0), eye + Vector2(26, 0), Color(GOLD, 0.6 * glow), 2)
		_glint(canvas, eye, 14 * glow)


static func _slash(canvas: Control, center: Vector2, phase: float) -> void:
	var width := sin(phase * PI)
	var head := lerpf(-187, 250, smoothstep(0, 0.46, phase))
	var tail := lerpf(-230, 186, smoothstep(0.4, 1, phase))
	var start := center + CUT * tail
	var end := center + CUT * head
	for i in range(5, 0, -1):
		canvas.draw_line(start, end, Color(SCARLET, 0.15 * width), 8 * i * width)
	canvas.draw_line(start, end, Color(IVORY, width), 8 * width)
	_glint(canvas, end, 34 * width)


static func _blade(canvas: Control, center: Vector2, blade: Texture2D, t: float) -> void:
	var reveal := smoothstep(0.35, 0.52, t)
	var settle := 1.0 - smoothstep(0.46, 0.79, t)
	var pos := center + Vector2(0, roundf(8 * settle - 12 * sin(settle * PI)))
	var side := roundf(128 + 28 * settle)
	var rect := Rect2(pos - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	canvas.draw_texture_rect(blade, Rect2(rect.position + Vector2(0, 3), rect.size), false, Color(EDGE, 0.46 * reveal))
	canvas.draw_texture_rect(blade, rect, false, Color(Color.WHITE, reveal))
	var gleam := smoothstep(0.59, 0.91, t)
	_glint(canvas, pos + CUT * lerpf(-33, 69, gleam), 27 * sin(PI * gleam))
	_glint(canvas, pos + Vector2(52, -49), 12 * (1 - settle))
	_glint(canvas, pos + Vector2(-21, 20), 7 * (1 - settle))


static func _halo(canvas: Control, center: Vector2, t: float) -> void:
	var bloom := smoothstep(0.38, 0.75, t)
	var radius := 77.0 + 15 * sin(bloom * PI)
	var color := Color(GOLD, 0.78 * bloom)
	for i in 8:
		var angle := i * PI / 4 + (1 - bloom) * 0.48
		canvas.draw_arc(center, radius, angle + 0.06, angle + PI / 4 - 0.06, 26, color, 1.5)
		var ray := Vector2.RIGHT.rotated(angle)
		var point := center + ray * radius
		var extent := 7 if i % 2 == 0 else 4
		canvas.draw_set_transform(point.round(), PI / 4, Vector2.ONE)
		canvas.draw_rect(Rect2(-extent * 0.5, -extent * 0.5, extent, extent), color)
		canvas.draw_set_transform(Vector2.ZERO)
		if i % 4 == 0:
			canvas.draw_line(point + ray * 9, point + ray * 51, color, 1)
			canvas.draw_line(point + ray * 55, point + ray * 60, color, 2)


static func _embers(canvas: Control, center: Vector2, t: float) -> void:
	for i in 58:
		var u := t / (0.48 + (i * 17 % 21) * 0.026)
		if u >= 1:
			continue
		var velocity := Vector2(80 + (i * 73 % 320), -240 + (i * 19 % 313))
		if i % 2 == 0:
			velocity.x *= -1
		var pos := center + velocity * u + Vector2(0, 126 * u * u)
		var tail := (velocity + Vector2(0, 252 * u)) * (0.062 - u * 0.05)
		canvas.draw_line(pos.round(), (pos - tail).round(), Color(GOLD.lerp(IVORY, (i % 4) * 0.3), 1 - u), 2)
	for i in 26:
		var pos := Vector2(fposmod(79 * i + 62 * t, canvas.size.x), fposmod(47 * i - 63 * t, canvas.size.y))
		canvas.draw_rect(Rect2(pos.floor(), Vector2(2 + i % 3, 2)), Color(GOLD if i % 3 == 0 else SCARLET, 0.80))


static func _glint(canvas: Control, point: Vector2, radius: float) -> void:
	if radius < 1:
		return
	for i in range(5, 0, -1):
		canvas.draw_circle(point.round(), radius * i / 4, Color(GOLD, 0.09))
	for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		for i in 3:
			var reach: Vector2 = axis * roundf(radius / (i * 2 + 1))
			canvas.draw_line(point - reach, point + reach, IVORY, 2 + i * 2)
