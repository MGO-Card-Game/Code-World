extends RefCounted

## 只在亮牌后按已公开卡面取样。牌名、施放者和简述都在装饰上方绘制。
const P = preload("res://scripts/client/ui/art/ui_theme.gd")
const Spark = preload("res://scripts/client/ui/art/pixel_sparks.gd")
const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const COLORS := {
	"attack": P.EMBER, "defense": P.GUARD, "recovery": P.HEALING, "movement": P.WIND,
	"interference": P.ARCANE, "trap": P.AMBER, "snap": P.CURSE, "dice": P.GOLD_BRIGHT,
}
const MAX_PARTICLES := 12

var kind: String
var rarity: String
var tier: int
var tint: Color
var edge: Color


func _init(info: Dictionary, triggered: bool) -> void:
	kind = info.get("group", "")
	if kind == "trap" and triggered:
		kind = "snap"
	elif kind == "combatSwing":
		kind = info.category
		if kind == "universal":
			kind = "attack" if "damage" in info.terms else "interference"
	elif kind == "diceBoost":
		kind = info.category if info.category in ["attack", "defense"] else "dice"
	rarity = info.get("rarity", "")
	tier = RarityMark.GRADES.find(rarity)
	tint = COLORS.get(kind, P.GOLD)
	edge = P.RARITY_LINE.get(rarity, P.GOLD)


func particle_count(count: int) -> int:
	if tier < 0 or not COLORS.has(kind):
		return 0
	return mini([2, 4, 8, MAX_PARTICLES][tier], MAX_PARTICLES / maxi(1, count))


func paint(canvas: CanvasItem, center: Vector2, half: Vector2, age: float, fade: float, index: int, count: int, sides := true) -> void:
	var sparks := particle_count(count)
	if sparks == 0 or age <= 0 or fade <= 0:
		return
	var beat := sin(PI * smoothstep(90.0, 550.0, age))
	var alpha := fade * smoothstep(0, 120, age)
	var border := Rect2(center - half, 2 * half)
	# 发光由内向外逐阶减弱。多张同时亮出时，单侧留白最小为 13 px。
	for layer in range(1 + tier, 0, -1):
		canvas.draw_rect(border.grow(2 + 2 * layer), Color(tint, alpha * (0.07 + 0.13 * beat) / layer))
	var rim := Color(tint.lerp(P.TEXT, 0.32 + 0.25 * beat), alpha)
	var corner := half + Vector2.ONE * 6
	for x in [-1, 1]:
		for y in [-1, 1]:
			var point := center + corner * Vector2(x, y)
			var length := 10 + 2 * tier + roundi(5 * beat)
			canvas.draw_line(point, point - Vector2(x * length, 0), rim, 2)
			canvas.draw_line(point, point - Vector2(0, y * length), rim, 2)
			if tier >= 2:
				Spark.diamond(canvas, point, 4, Color(edge, alpha))
				Spark.star(canvas, point, 2, Color(P.TEXT, alpha))
		if tier >= 1:
			var h := half.y * 0.42
			var travel := sin(age * 0.006) * half.y * 0.45
			var streak := center + Vector2(x * (half.x + 3), x * travel).round()
			canvas.draw_line(streak - Vector2(0, h).round(), streak + Vector2(0, h).round(), Color(edge, alpha), 2)
		if sides and (x < 0 and index == 0 or x > 0 and index == count - 1):
			_side(canvas, center + Vector2(x * half.x, 0), x, age, alpha)
	if tier == 3:
		canvas.draw_rect(border.grow(9), Color(P.GOLD_BRIGHT, 0.7 * alpha), false, 2)
		var pos := center - Vector2(0, half.y + 8)
		Spark.diamond(canvas, pos, 8, Color(P.GOLD, alpha))
		Spark.star(canvas, pos, 5, Color(P.TEXT, alpha))
	for j in sparks:
		var phase := fposmod(age / 580.0 + j * 0.618 + index * 0.33, 1.0)
		var x := 1 if j % 2 else -1
		var outer := index == (count - 1 if x == 1 else 0)
		var spread := (9 + tier * 2) * phase if outer else 0.0
		var at := center + Vector2(x * (half.x + 8 + spread), (0.5 - phase) * half.y * 1.65)
		Spark.star(canvas, at, roundi((2.5 + tier) * sin(PI * phase)), Color(tint.lerp(P.TEXT, phase), alpha))


## 横向纹章只画在整组外侧，收起时随卡面一起消失。
func _side(canvas: CanvasItem, side: Vector2, x: int, age: float, alpha: float) -> void:
	var entry := smoothstep(110.0, 310.0, age)
	if entry <= 0:
		return
	var swing := sin(PI * smoothstep(150.0, 690.0, age))
	var origin := side + Vector2(x * roundf(14 + entry * 8), 0)
	var color := Color(tint, alpha * entry)
	var light := Color(tint.lerp(P.TEXT, 0.65), color.a)
	var mid := Color(tint, color.a * 0.48)
	match kind:
		"attack":
			# 两道错开出鞘的刀光。
			for j in 2:
				var base := origin + Vector2(x * (j * 9 - 7), 12 * j + 8 - roundf(swing * 16))
				for i in range(-7, 8):
					var w := 2 if absi(i) > 4 else 4
					canvas.draw_rect(Rect2(base + Vector2(i, -i * 4), Vector2(w, 5)), light if j == 0 else mid)
		"defense":
			var base := origin + Vector2(x * roundf(8 * (1 - entry)), 0)
			for j in 2:
				var p := base - Vector2(x * j * 6, 0)
				var height := roundi(24 + swing * 9) - j * 6
				var c := light if j else color
				canvas.draw_line(p - Vector2(0, height), p + Vector2(0, height), c, 3)
				for y in [-1, 1]:
					var end := p + Vector2(0, height * y)
					canvas.draw_line(end, end + Vector2(-x * 10, 10 * y), c, 2)
		"recovery":
			for i in 3:
				var t := fposmod(age / 630.0 + float(i) / 3.0 + x * 0.1, 1.0)
				var p := origin + Vector2(x * 4 * sin(t * TAU), 58 - 116 * t)
				Spark.cross_mark(canvas, p, Color(light if i == 1 else color, color.a * sin(PI * t)))
		"movement":
			for j in 3:
				var p := origin + Vector2(x * (j * 7 - 10 + roundf(6 * swing)), 0)
				for i in range(-5, 6):
					canvas.draw_rect(Rect2(p + Vector2(-x * absi(i) * 2, i * 3), Vector2(4, 3)), light if j == 2 else mid)
		"interference":
			var bolt := PackedVector2Array()
			for i in 7:
				var dx := -8 if i % 2 else roundi(9 * swing)
				bolt.append(origin + Vector2(dx * x, (i - 3) * 13))
			canvas.draw_polyline(bolt, mid, 6)
			canvas.draw_polyline(bolt, light, 2)
		"trap", "snap":
			var open := 1.0 - entry if kind == "trap" else swing
			for i in range(-2, 3):
				var tooth := origin + Vector2(x * roundf(6 * open), 18 * i)
				for j in 5:
					canvas.draw_rect(Rect2(tooth + Vector2(-x * 2 * j, j - 5), Vector2(2, 10 - 2 * j)), light if j == 4 else color)
			if kind == "snap":
				for y in [-1, 1]:
					var a := origin + Vector2(0, y * 42)
					canvas.draw_line(a, a + Vector2(x * 16, y * 16), light, 2)
		"dice":
			var p := origin + Vector2(0, roundf(x * 26 * cos(age / 145.0)))
			Spark.ring(canvas, p, 8, color)
			Spark.diamond(canvas, p, 4, light)
			for y in [-1, 1]:
				Spark.star(canvas, p + Vector2(0, 20 * y), 3, color)
