extends Node2D

## 祭坛后沿的中央为原点，每单位对应一个美术像素。
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const WRIST := Vector2(87, 10)
const LAND := Visual.CLAW_LAND_AT
const GRIP := Vector2(-1.09, 1.09)

var progress := -1.0
var _target_y := 0.0
var _stopped := false


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hide()


func _ready() -> void:
	get_parent().resized.connect(_fit)
	_fit()


func _fit() -> void:
	var field: Vector2 = get_parent().size
	var unit := Giants.unit(field)
	position = Vector2(floorf(field.x / 2), Giants.altar(field))
	scale = Vector2.ONE * unit
	_target_y = floorf((Giants.feet(field) - position.y) / unit) - 24
	queue_redraw()


func present(value: float, stopped := false) -> void:
	if progress == value and _stopped == stopped:
		return
	progress = value
	_stopped = stopped
	visible = value >= 0.0 and value < 0.94
	queue_redraw()


func _draw() -> void:
	var sweep := smoothstep(0.035, LAND, progress)
	var recoil := smoothstep(0.385, 0.93, progress)
	var reach := sweep - recoil
	var lift := sin(PI * reach)
	var joint := Vector2(-100 - 27 * reach - 5 * lift, -43 + 18 * reach - 8 * lift).round()
	var angle := lerpf(1.05, -0.16, reach)
	var opacity := smoothstep(0.0, 0.15, progress) * (1.0 - smoothstep(0.68, 0.93, progress))
	var light := lerpf(0.52, 1.0, reach)
	# 伤害被完全减免时，前爪止于旅者身前，给「未受伤害」四字留位。
	var grip := GRIP * (0.83 if _stopped else 1.0)
	# 收腕时影子与掌心分开。靠近肩甲的鳞片留在龙颌背光处。
	var shadow_offset := Vector2(-2, roundf(4 + (1.0 - reach) * 14))
	draw_set_transform(joint + shadow_offset, angle, grip)
	_draw_claw(Color(0.05, 0.03, 0.09, 0.48 * opacity))
	draw_set_transform(Vector2.ZERO)
	if progress > 0.13 and progress < 0.68:
		_draw_traces()
	draw_set_transform(joint, angle, grip)
	_draw_claw(Color(light, light * 0.96, light, opacity))


func _draw_claw(tint: Color) -> void:
	# 三段顶点色让腕部融入暗处，保留指节和爪尖上的高光。
	var base := tint * Color(0.46, 0.41, 0.62, 0.0)
	var middle := tint * Color(0.70, 0.63, 0.80, 0.97)
	_band(0.0, 0.36, base, middle)
	_band(0.36, 0.65, middle, tint)
	_band(0.65, 1.0, tint, tint)


func _band(top: float, bottom: float, dark: Color, light: Color) -> void:
	var uv := PackedVector2Array([Vector2(0, top), Vector2(1, top), Vector2(1, bottom), Vector2(0, bottom)])
	var points := PackedVector2Array()
	for corner in uv:
		points.append(corner * Giants.DRAGON_CLAW.get_size() - WRIST)
	draw_polygon(points, PackedColorArray([dark, dark, light, light]), uv, Giants.DRAGON_CLAW)


func _draw_traces() -> void:
	var front := smoothstep(0.13, LAND + 0.03, progress)
	var tail := smoothstep(LAND + 0.03, 0.63, progress)
	var alpha := 1.0 - smoothstep(LAND + 0.05, 0.63, progress)
	for i in range(-1, 2):
		var start := Vector2(-105, 7 + 12 * i)
		var end := Vector2(-21 if _stopped else 13 - i * 8, _target_y + 10 + i * 10)
		var bend := Vector2(-46, _target_y - 7 + i * 13)
		var steps := ceili(start.distance_to(end))
		for step in range(floori(steps * tail), ceili(steps * front)):
			var t := float(step) / steps
			var point := start.lerp(bend, t).lerp(bend.lerp(end, t), t).round()
			var thickness := 1 + floori(2.5 * sin(PI * t))
			draw_rect(Rect2(point - Vector2(1, thickness), Vector2(3, thickness * 2)), Color(0.96, 0.36, 0.09, 0.53 * alpha))
			draw_rect(Rect2(point, Vector2(2, thickness)), Color(1.0, 0.9, 0.58, alpha))
