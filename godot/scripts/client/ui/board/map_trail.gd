extends Node2D

## 环路的几何只依赖路点中心。纹理沿弧长铺开，换画布时增加石块数量。
const Route = preload("res://scripts/client/playback/movement_route.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const STEPS := 8
const HALF_WIDTH := 16.0
# 依照环路上的空隙排布。左右两条短边取间距较大的路段。
const MARKS := [1, 5, 9, 12, 17, 21, 25, 28]
const SURFACES := {
	"foothill": [Color("a46a41"), Color("ce9960"), Color("51704a")],
	"mountainside": [Color("646c85"), Color("bbccda"), Color("486878")],
	"summit": [Color("794554"), Color("bc8073"), Color("553346")],
}
const JUMP_COLORS := {"teleport": Color("ceabff"), "retreat": Color("ff967e"), "tunnel": Color("7de2ec")}

var samples := PackedVector2Array()
var trace := PackedVector2Array()
var pulse := 0.0
var marker := Vector2.ZERO
var _accent := Palette.GOLD_BRIGHT
var _ribbon := MeshInstance2D.new()
var _surface := ShaderMaterial.new()


func _init() -> void:
	_surface.shader = preload("res://shaders/trail_surface.gdshader")
	_surface.set_shader_parameter("unit", Palette.UNIT)
	_ribbon.material = _surface
	_ribbon.show_behind_parent = true
	add_child(_ribbon)


func rebuild(points: PackedVector2Array, region: String) -> void:
	clear_motion()
	samples.clear()
	_ribbon.mesh = null
	queue_redraw()
	var count := points.size()
	if count < 3:
		return
	var colors: Array = SURFACES.get(region, SURFACES.foothill)
	_surface.set_shader_parameter("earth", colors[0])
	_surface.set_shader_parameter("stone", colors[1])
	_surface.set_shader_parameter("verge", colors[2])
	for i in count:
		var start := points[i]
		var finish := points[(i + 1) % count]
		for j in STEPS:
			samples.append(start.cubic_interpolate(finish, points[i - 1], points[(i + 2) % count], float(j) / STEPS))

	# 首尾共用同一条法线。UV 的两个轴分别表示沿路距离和离中线的距离。
	var vertices := PackedVector2Array()
	var uv := PackedVector2Array()
	var length := 0.0
	var n := samples.size()
	for i in n + 1:
		var center := samples[i % n]
		var normal := samples[i - 1].direction_to(samples[(i + 1) % n]).orthogonal()
		if i > 0:
			length += center.distance_to(samples[i - 1])
		for side: float in [-HALF_WIDTH, HALF_WIDTH]:
			vertices.append(center + normal * side)
			uv.append(Vector2(length, side) / Palette.UNIT)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	_ribbon.mesh = mesh


func clear_motion() -> void:
	if not trace.is_empty() or pulse > 0:
		trace.clear()
		pulse = 0
		queue_redraw()


## 只从起点采样到当前脚步，跳转不在两端之间画线。
func show_motion(start: int, position_on_road: Vector2, route: Route) -> void:
	var steps := route.steps
	var trip := route.trip
	trace.clear()
	marker = position_on_road
	_accent = JUMP_COLORS.get(route.jump, Palette.GOLD_BRIGHT)
	pulse = 0.0
	if steps != 0 and start >= 0 and not samples.is_empty():
		var distance := floori(route.distance * STEPS)
		for offset in range(maxi(0, distance - samples.size()), distance + 1):
			trace.append(samples[posmod(start * STEPS + signi(steps) * offset, samples.size())])
	if steps == 0:
		pulse = absf(sin(trip * TAU))
	if trip >= 1.0:
		pulse = route.landing_pulse
	queue_redraw()


func _draw() -> void:
	if trace.size() > 1:
		draw_polyline(trace, Color(Palette.GOLD, 0.4), 12)
		draw_polyline(trace, Palette.GOLD_BRIGHT, 4)
	if pulse > 0:
		draw_arc(marker, 22 + roundf(pulse * 5), 0, TAU, 40, Color(_accent, pulse * 0.44), 6)
		draw_arc(marker, 21 + roundf(pulse * 3), 0, TAU, 40, Color(_accent, pulse), 2)
	for segment: int in MARKS:
		var i := segment * STEPS + STEPS / 2
		if i >= samples.size():
			break
		var dir := samples[i - 1].direction_to(samples[i + 1])
		var reach := 2 if absf(dir.y) > 0.9 else 3
		var tip := samples[i] + dir * reach
		for pass_index in 2:
			for side: int in [-1, 1]:
				var end := tip - dir * (2 * reach) + dir.orthogonal() * (side * 5)
				draw_line(tip, end, Palette.INK if pass_index == 0 else Palette.GOLD_BRIGHT, 5 if pass_index == 0 else 2)
