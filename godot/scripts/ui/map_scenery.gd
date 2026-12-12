extends TextureRect

## 远山与地表共用一层，守关门外的装饰独立定位。整层不接管路点输入。
const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const TERRAIN := {
	"foothill": preload("res://assets/map/backgrounds/foothill.png"),
	"mountainside": preload("res://assets/map/backgrounds/mountainside.png"),
	"summit": preload("res://assets/map/backgrounds/summit.png"),
}
const PROPS := {"foothill": "campfire", "mountainside": "crystals", "summit": "basalt"}
var prop := Sprites.icon()
var _material := ShaderMaterial.new()
var _details := Node2D.new()
var _boss: TextureRect
var _sites: Array[Dictionary] = []
var _time := 0.0
var _region := ""
var _fade: Tween


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	expand_mode = EXPAND_IGNORE_SIZE
	_material.shader = preload("res://scripts/ui/map_landscape.gdshader")
	_material.set_shader_parameter("unit", Palette.UNIT)
	material = _material
	resized.connect(func() -> void: _material.set_shader_parameter("canvas_size", size))
	add_child(prop)
	_details.z_index = 1
	_details.draw.connect(_draw_details)
	add_child(_details)


func present(region: String, gate: Vector2, marker: Rect2) -> void:
	texture = TERRAIN.get(region, TERRAIN.foothill)
	if region != _region:
		_time = 0
		_region = region
	prop.visible = gate != Vector2.ZERO and PROPS.has(region)
	_material.set_shader_parameter("boss_center", marker.get_center() if prop.visible else Vector2(-100, -100))
	if prop.visible:
		prop.texture = Sprites.landmark(PROPS[region])
		prop.size = prop.texture.get_size()
		prop.position = marker.position + Vector2(8 - prop.size.x, 42 - prop.size.y)


func fade_in() -> void:
	if _fade != null:
		_fade.kill()
	self_modulate = Color(0.55, 0.58, 0.68)
	_fade = create_tween()
	_fade.tween_property(self, "self_modulate", Color.WHITE, 0.22)


func set_details(tiles: Array[Dictionary], points: PackedVector2Array, boss: TextureRect, playing: bool) -> void:
	_boss = boss
	_boss.position.y = 0
	_sites.clear()
	for i in tiles.size():
		if tiles[i].type in ["shop", "spring"]:
			_sites.append({"kind": tiles[i].type, "center": points[i]})
	set_process(not playing)
	_details.visible = not playing
	_details.queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(_boss):
		return
	var tick := floori(_time * 10)
	_time += delta
	if tick != floori(_time * 10):
		_boss.position.y = -1 if tick % 31 < 9 else 0
		_details.queue_redraw()


## 各地标依次播放，每次只点亮一处水纹或商灯。正式演出时暂停环境动效。
func _draw_details() -> void:
	var tick := floori(_time * 10)
	if prop.visible and _region == "foothill":
		var fire := prop.position + prop.size * Vector2(0.5, 0.55)
		_details.draw_circle(fire, 14 + tick % 3, Color(Palette.GOLD, 0.09))
		var spark := fire + Vector2(2 * (tick % 3 - 1), -9 - (tick % 6) * 2)
		_details.draw_rect(Rect2(spark.round(), Vector2(2, 2)), Palette.GOLD_BRIGHT)
	if _sites.is_empty():
		return
	var site := _sites[(tick / 16) % _sites.size()]
	var fraction := (tick % 16) / 16.0
	var strength := sin(fraction * PI)
	if site.kind == "shop":
		var lantern: Vector2 = site.center + Vector2(13, -2)
		_details.draw_circle(lantern, 7, Color(Palette.GOLD, strength * 0.24))
		_details.draw_rect(Rect2(lantern, Vector2(2, 4)), Color(Palette.GOLD_BRIGHT, strength))
	else:
		_details.draw_set_transform(site.center + Vector2(0, 5), 0, Vector2(1.0, 0.35))
		_details.draw_arc(Vector2.ZERO, 3 + floorf(fraction * 10), 0, PI, 12, Color("bbfcff", strength), 2)
