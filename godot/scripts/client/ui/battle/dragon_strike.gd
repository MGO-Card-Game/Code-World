extends Node2D

## 前爪常态抓住右侧石沿。动画只读取技能事件进度，切速、暂停和回座都不另起计时。
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
const Summit = preload("res://scripts/client/ui/battle/summit_layout.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const ELBOW := Vector2(149, 32)
const LAND := Visual.CLAW_LAND_AT

var progress := -1.0
var active: bool:
	get:
		return progress >= 0.0 and progress < 0.94
var _target := Vector2.ZERO
var _blade := Vector2.ZERO
var _stopped := false


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hide()


func _ready() -> void:
	get_parent().resized.connect(_fit)


func _fit() -> void:
	if visible:
		_place(Summit.new(get_parent().size))


func _place(stage: Summit) -> void:
	position = stage.claw
	scale = Vector2.ONE * stage.step
	_target = ((stage.hero - position) / scale).round() - Vector2(0, 24)
	# 举剑图以双脚中点为锚，格挡时爪痕收在剑身中段。
	var blade := stage.hero + (Summit.BLADE - Giants.SUMMIT_HERO.get_size() * Vector2(0.5, 1)) * stage.hero_scale
	_blade = ((blade - position) / scale).round()
	queue_redraw()


func present(stage: Summit, value: float, stopped := false) -> void:
	visible = stage != null
	if visible and (stage.claw != position or scale.x != stage.step):
		_place(stage)
	if progress != value or _stopped != stopped:
		progress = value
		_stopped = stopped
		queue_redraw()


func _draw() -> void:
	var reach := smoothstep(0.08, LAND, progress) - smoothstep(0.36, 0.90, progress)
	var lift := smoothstep(0.0, 0.105, progress) - smoothstep(0.105, LAND, progress)
	var recover := smoothstep(0.36, 0.57, progress) - smoothstep(0.57, 0.94, progress)
	# 从肘部抬爪，向旅者挥下。身体留在石沿后，爪痕掠过平台。
	var joint := ELBOW + Vector2(-28 * reach + 4 * lift, -10 * lift - 9 * recover)
	var angle := 0.30 * lift + 0.14 * recover + 0.06 * reach
	var zoom := Vector2.ONE * (1.0 + 0.18 * reach)
	var shadow := Color(0.05, 0.02, 0.11, 0.54 * (1.0 - maxf(reach, lift)))
	var arm := Rect2(-ELBOW, Giants.DRAGON_CLAW.get_size() / Summit.DRAGON_DENSITY)
	draw_set_transform(joint.round() + Vector2(0, 4), angle, zoom)
	draw_texture_rect(Giants.DRAGON_CLAW, arm, false, shadow)
	draw_set_transform(Vector2.ZERO)
	if progress > 0.16 and progress < 0.68:
		_draw_traces(Transform2D(angle, zoom, 0, joint.round()))
	draw_set_transform(joint.round(), angle, zoom)
	draw_texture_rect(Giants.DRAGON_CLAW, arm, false, Color.WHITE.lerp(Color(1.13, 1.16, 1.04), reach))


func _draw_traces(arm: Transform2D) -> void:
	var front := smoothstep(0.16, LAND, progress)
	var tail := smoothstep(LAND + 0.05, 0.68, progress)
	var alpha := 1.0 - tail
	for i in range(-1, 2):
		var start := arm * (Vector2(34 + i * 29, 107 + i * 2) - ELBOW)
		var end := _blade + Vector2(-3, 3) * i if _stopped else _target + Vector2(-14 + 8 * i, 6 + 10 * i)
		var bend := Vector2(lerpf(start.x, end.x, 0.5), end.y - 25 + 12 * i)
		var steps := ceili(start.distance_to(end))
		for step in range(floori(steps * tail), ceili(steps * front)):
			var t := float(step) / steps
			var point := start.lerp(bend, t).lerp(bend.lerp(end, t), t).round()
			var thickness := 1 + floori(2.5 * sin(PI * t))
			draw_rect(Rect2(point - Vector2(1, thickness), Vector2(3, thickness * 2)), Color(0.96, 0.36, 0.09, 0.53 * alpha))
			draw_rect(Rect2(point, Vector2(2, thickness)), Color(1.0, 0.9, 0.58, alpha))
	if _stopped and progress >= LAND and progress < 0.56:
		var shine := 1.0 - smoothstep(LAND, 0.56, progress)
		var extent := ceili(6 * shine)
		var gold := Color(1, 0.88, 0.42, shine)
		draw_rect(Rect2(_blade - Vector2(extent, 0), Vector2(2 * extent + 1, 1)), gold)
		draw_rect(Rect2(_blade - Vector2(0, extent), Vector2(1, 2 * extent + 1)), gold)
		draw_rect(Rect2(_blade - Vector2.ONE, Vector2(3, 3)), Color(1, 1, 0.92, shine))
