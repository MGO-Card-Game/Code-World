extends Node2D

## 战斗中一次结算的图形。只接收已经揭晓的事件与战报，不读待播队列。
const P = preload("res://scripts/client/ui/art/ui_theme.gd")
const Spark = preload("res://scripts/client/ui/effects/pixel_sparks.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const Encounter = preload("res://scripts/shared/data/encounter_values.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Queue = preload("res://scripts/client/playback/event_queue.gd")
# 只影响表现。轻击、重击、龙爪的最大偏移分别为 1、2、3 个逻辑像素。
const HEAVY_AT := 5
const SHAKE := [
	[], [Vector2(1, 0), Vector2(-1, 0)],
	[Vector2(2, 0), Vector2(-2, 1), Vector2(1, -1), Vector2(-1, 0)],
	[Vector2(-3, 2), Vector2(2, -2), Vector2(-2, 1), Vector2(1, 0)],
]

var kind: StringName
var signature: StringName
var strength := 0
var _direction := 1
var _progress := 0.0


static func power(event: Dictionary) -> int:
	if event.get("type") != "battleDamage" or int(event.get("amount", 0)) <= 0:
		return 0
	if Visual.is_dragon_strike(event):
		return 3
	if int(event.amount) >= HEAVY_AT or int(event.get("hpAfter", -1)) == 0:
		return 2
	return 1


static func shake(event: Dictionary, progress: float) -> Vector2:
	var steps: Array = SHAKE[power(event)]
	var step := floori(progress * Queue.DEFAULT_DURATIONS.battleDamage / 30.0)
	return steps[step] if step >= 0 and step < steps.size() else Vector2.ZERO


func bind(side: String, event: Dictionary, result: Dictionary, boss := "", boss_hp := 0) -> void:
	kind = &""
	signature = &""
	strength = 0
	visible = false
	if event.get("targetSide") != side:
		return
	_direction = 1 if side == "a" else -1
	if event.get("type") == "battleHealed" and int(event.amount) > 0:
		kind = &"heal"
	elif event.get("type") == "battleDamage" and result.get("id") == event.id:
		kind = result.kind
		strength = power(event)
		if strength == 3:
			signature = &"claw"
		elif strength > 0 and result.paired and side == "a":
			_boss_hit(boss, boss_hp, result)


func _boss_hit(boss: String, hp: int, result: Dictionary) -> void:
	match boss:
		"banditChief":
			# 第二次攻防真正结算时才反向挥斧。
			signature = &"axe"
			if result.get("follow_up", false):
				_direction *= -1
		"frostFang":
			signature = &"ice"
		"dragon":
			var phases := Encounter.enemy(Rules.load_rules(), boss, "beforeRoll")
			if hp < phases.rageHp:
				signature = &"inferno" if hp < phases.strikeHp else &"flame"


func sample(progress: float) -> void:
	_progress = progress
	visible = kind not in [&"", &"zero"] and progress < (0.94 if kind == &"heal" else 0.76)
	if visible:
		queue_redraw()


func rise(progress: float) -> int:
	match kind:
		&"guard", &"absorb", &"zero":
			return roundi(5 * smoothstep(0.0, 0.44, progress))
		&"heal":
			return roundi(16 * smoothstep(0.0, 1.0, progress))
	if strength > 1:
		return roundi(12 * smoothstep(0, 0.31, progress) + 4 * sin(PI * smoothstep(0, 0.48, progress)))
	return roundi(12 * (1.0 - pow(1.0 - progress, 2)))


func _draw() -> void:
	var t := _progress
	var alpha := 1.0 - smoothstep(0.26, 0.76, t)
	match kind:
		&"guard":
			_shield(t, alpha)
		&"absorb":
			var radius := 39 - smoothstep(0, 0.7, t) * 34
			Spark.ring(self, Vector2.ZERO, radius, Color(P.ARCANE, alpha), 0.35)
			Spark.ring(self, Vector2.ZERO, radius * 0.68, Color(P.TEXT, alpha * 0.8), 0.75)
			for i in 6:
				var dir := Vector2.from_angle(i * TAU / 6.0 + t)
				Spark.diamond(self, dir * (radius + 6), 3, Color(P.ARCANE, alpha))
		&"heal":
			for i in 4:
				var f := clampf((t - 0.08 * i) / 0.7, 0, 1)
				var point := Vector2([-32, 22, -15, 34][i], 22 - f * 56)
				Spark.cross_mark(self, point, Color(P.TEXT if i == 2 else P.HEALING, sin(PI * f)))
		&"impact":
			_burst(t, alpha)


func _shield(t: float, alpha: float) -> void:
	var x := _direction * (42 + roundi(6 * sin(PI * t)))
	var rim := PackedVector2Array()
	for point: Vector2 in [Vector2(-14, -27), Vector2(4, -21), Vector2(4, 8), Vector2(-2, 20), Vector2(-14, 28)]:
		rim.append(Vector2(x + point.x * _direction, point.y))
	draw_polyline(rim, Color(P.GUARD, alpha * 0.55), 8)
	draw_polyline(rim, Color(P.TEXT, alpha), 2)
	for i in 3:
		var pos := Vector2(x + _direction * (9 + i * 4), (i - 1) * (8 + t * 26))
		Spark.star(self, pos, roundi(6 * alpha) - i, Color(P.GUARD, alpha))


func _burst(t: float, alpha: float) -> void:
	var accent := P.EMBER if strength > 1 else P.AMBER
	if signature == &"ice":
		accent = P.GUARD
	elif signature in [&"inferno", &"claw"]:
		accent = P.CURSE
	var spread := 1.0 - pow(1.0 - t, 3)
	var peak := 1.0 - smoothstep(0.04, 0.54, t)
	var radius := 12 + 5 * strength
	# 中心的刀光很快收细，残留碎屑避开头像正中和血条。
	var dir := Vector2(0.72 * _direction, -1.0)
	var ray := (dir * radius * (0.6 + spread)).round()
	if peak > 0.0:
		draw_line(-ray, ray, Color(accent, peak * 0.68), 7)
		draw_line(-ray, ray, Color(P.TEXT, peak), 3)
		Spark.star(self, Vector2.ZERO, roundi(radius * peak), Color(P.GOLD_BRIGHT, peak))
		Spark.diamond(self, Vector2.ZERO, roundi(9 * peak), Color(P.TEXT, peak))
	if signature == &"axe":
		var sweep := PackedVector2Array()
		for i in range(-5, 6):
			sweep.append(Vector2(_direction * (roundi(29 * spread) - i * i), i * 6))
		draw_polyline(sweep, Color(P.AMBER, alpha), 5)
		draw_polyline(sweep, Color(P.TEXT, alpha), 2)
	elif signature in [&"inferno", &"flame"]:
		Spark.ring(self, Vector2.ZERO, 12 + 27 * spread, Color(P.EMBER, alpha), 0.5)
		if signature == &"inferno":
			Spark.ring(self, Vector2.ZERO, 7 + 22 * spread, Color(P.GOLD, alpha), 0.7)
	var n := 4 + strength * 2
	for i in n:
		var axis := Vector2.from_angle(TAU * i / n + 0.33)
		var p := axis * Vector2(1, 0.68) * (7 + spread * (radius + 9 + i % 3 * 5))
		if signature == &"ice":
			var tip := (p + axis * (11 - t * 7)).round()
			draw_line(p.round(), tip, Color(P.GUARD, alpha), 5)
			draw_line(p.round(), tip, Color(P.TEXT, alpha), 2)
		elif signature == &"claw":
			p.y += 18 - sin(PI * t) * (10 + 6 * (i % 4))
			Spark.diamond(self, p, 5, Color(P.BORDER, alpha))
			Spark.diamond(self, p - Vector2(1, 2), 3, Color(P.AMBER, alpha))
		else:
			Spark.diamond(self, p, 3 + i % 2, Color(accent if i % 3 else P.TEXT, alpha))
