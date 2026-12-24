extends RefCounted

## 总览与详情页共用当前战场，选牌和装备取舍时进一步压暗背景。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Journey = preload("res://scripts/client/ui/art/journey_art.gd")


static func backdrop(canvas: Control, stage: String, dim: bool, progress := 1.0) -> void:
	var bounds := Rect2(-canvas.global_position, canvas.get_viewport_rect().size)
	var scene: Texture2D = Journey.ARENAS.get(stage, Journey.ARENAS.foothill)
	var scaled := scene.get_size() * maxf(bounds.size.x / scene.get_width(), bounds.size.y / scene.get_height())
	canvas.draw_texture_rect(scene, Rect2((bounds.get_center() - scaled / 2).floor(), scaled.ceil()), false)
	canvas.draw_rect(bounds, Color(Palette.INK, 0.67 if dim else 0.44))
	# 让山林保持层次，天空、操作栏和两侧略压暗。
	for i in 20:
		var fraction := (i + 1) / 20.0
		for edge in [0, 1]:
			var width := floorf(bounds.size.x * 0.24 * fraction)
			var height := floorf(bounds.size.y * (0.32 if edge else 0.18) * fraction)
			canvas.draw_rect(Rect2(bounds.position.x + edge * (bounds.size.x - width), bounds.position.y, width, bounds.size.y), Color(Palette.INK, 0.026))
			canvas.draw_rect(Rect2(bounds.position.x, bounds.position.y + edge * (bounds.size.y - height), bounds.size.x, height), Color(Palette.INK, 0.034))
	for i in 46:
		var spot := bounds.position + Vector2(fmod(i * 0.618, 1.0) * bounds.size.x, (0.13 + fmod(i * 0.317, 0.74)) * bounds.size.y).floor()
		if absf(spot.x - bounds.get_center().x) > 300:
			# 仅在首份奖励揭晓的时间内升起，之后停在原位，不增设循环。
			var f := smoothstep(0.047 * (i % 5), 1.0, progress)
			var pulse := sin(PI * f)
			spot.y += roundf((1.0 - f) * (10 + 7 * (i % 4)))
			var radius := 1 if i % 5 else 2
			var light := 0.26 + 0.11 * (i % 4) + pulse * 0.36
			spark(canvas, spot, radius + roundi(pulse), Color(Palette.GOLD_BRIGHT, light))


static func spark(canvas: Control, at: Vector2, radius: int, color: Color) -> void:
	for y in range(-radius + 1, radius):
		var half := maxi(1, radius - 2 * absi(y))
		canvas.draw_rect(Rect2(at.x - half, at.y + y * 2, 2 * half, 2), color)


static func halo(canvas: Control, at: Vector2, radius: int, color: Color) -> void:
	for i in range(16, 0, -1):
		canvas.draw_circle(at, radius * i / 16.0, Color(color, 0.024))
