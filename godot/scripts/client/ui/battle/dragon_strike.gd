extends Node2D

## 前爪常态抓住右侧石沿。动画只读取技能事件进度，切速、暂停和回座都不另起计时。
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
const Summit = preload("res://scripts/client/ui/battle/summit_layout.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
# 关节以各自贴图的半分辨率标注。所有动作都从同一个肘点接上前臂。
const SHOULDER := Vector2(32, 36)
const UPPER_ELBOW := Vector2(88, 66)
const ELBOW := Vector2(114, 29)
const REST_SHOULDER := ELBOW - UPPER_ELBOW + SHOULDER
const TIPS := [Vector2(3, 87), Vector2(27, 90), Vector2(54, 89)]
const LAND := Visual.CLAW_LAND_AT

var progress := -1.0
var active: bool:
	get:
		return progress >= 0.0 and progress < 0.94
var _target := Vector2.ZERO
var _blade := Vector2.ZERO
var _stopped := false
var _lean := Vector2.ZERO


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
	var chest := stage.hero - Vector2(0, 25 * stage.hero_scale)
	_target = ((chest - position) / scale).round()
	# 举剑图以双脚中点为锚，格挡时爪痕收在剑身中段。
	var blade := stage.hero + (Summit.BLADE - Giants.SUMMIT_HERO.get_size() * Vector2(0.5, 1)) * stage.hero_scale
	_blade = ((blade - position) / scale).round()
	queue_redraw()


func present(stage: Summit, value: float, stopped := false, body_offset := Vector2.ZERO) -> void:
	visible = stage != null
	if visible and (stage.claw != position or not is_equal_approx(scale.x, stage.step)):
		_place(stage)
	var lean := body_offset / scale if value >= 0 else Vector2.ZERO
	if progress != value or _stopped != stopped or _lean != lean:
		_lean = lean
		progress = value
		_stopped = stopped
		queue_redraw()


func _draw() -> void:
	var reach := smoothstep(0.08, LAND, progress) - smoothstep(0.36, 0.90, progress)
	var lift := smoothstep(0.0, 0.105, progress) - smoothstep(0.105, LAND, progress)
	var recover := smoothstep(0.36, 0.57, progress) - smoothstep(0.57, 0.94, progress)
	# 肩随身体前探，上臂摆动带动肘部，前臂从同一肘点抬起、下压和回收。
	var upper := Transform2D(0.80 * reach - 0.16 * lift, REST_SHOULDER + _lean)
	var elbow := upper * (UPPER_ELBOW - SHOULDER)
	var fore := Transform2D(0.42 * lift + 0.31 * reach + 0.26 * recover, elbow)
	var arm := Rect2(-ELBOW, Giants.DRAGON_CLAW.get_size() / Summit.DRAGON_DENSITY)
	var upper_rect := Rect2(-SHOULDER, Giants.DRAGON_UPPER_ARM.get_size() / Summit.DRAGON_DENSITY)
	draw_set_transform_matrix(upper)
	draw_texture_rect(Giants.DRAGON_UPPER_ARM, upper_rect, false, Color(0.88, 0.82, 0.91))
	draw_set_transform_matrix(fore.translated(Vector2(0, 4)))
	draw_texture_rect(Giants.DRAGON_CLAW, arm, false, Color(0.05, 0.02, 0.11, 0.54 * (1.0 - maxf(reach, lift))))
	if progress > 0.16 and progress < 0.68:
		draw_set_transform(Vector2.ZERO)
		_draw_traces(fore)
	draw_set_transform_matrix(fore)
	draw_texture_rect(Giants.DRAGON_CLAW, arm, false, Color.WHITE.lerp(Color(1.13, 1.16, 1.04), reach))


func _draw_traces(arm: Transform2D) -> void:
	var front := smoothstep(0.16, LAND, progress)
	var tail := smoothstep(LAND + 0.05, 0.68, progress)
	var alpha := 1.0 - tail
	for i in range(-1, 2):
		var start: Vector2 = arm * (TIPS[i + 1] - ELBOW)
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
