extends Control

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
const Summit = preload("res://scripts/client/ui/battle/summit_layout.gd")
const LANDSCAPES := {
	"foothill": preload("res://assets/battle/backgrounds/foothill.png"),
	"mountainside": preload("res://assets/battle/backgrounds/mountainside.png"),
	"summit": preload("res://assets/battle/backgrounds/summit.png"),
}
const BOSS_REGIONS := {"banditChief": "foothill", "frostFang": "mountainside", "dragon": "summit"}

var region := "foothill"
var _giant := ""
var _field_size := Vector2.ZERO
var _shift := 0.0
var _backdrop := TextureRect.new()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	_backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	_backdrop.texture_filter = TEXTURE_FILTER_NEAREST
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.texture = LANDSCAPES[region]
	var landscape := ShaderMaterial.new()
	landscape.shader = preload("res://shaders/battle_landscape.gdshader")
	landscape.set_shader_parameter("art_pixel", Palette.UNIT)
	_backdrop.material = landscape
	add_child(_backdrop)
	_backdrop.show_behind_parent = true
	_backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	resized.connect(func() -> void:
		landscape.set_shader_parameter("canvas_size", size)
		queue_redraw())


func set_region(value: String, giant := "") -> void:
	var next := value if LANDSCAPES.has(value) else "foothill"
	if next != region or _giant != giant:
		region = next
		_giant = giant
		_backdrop.texture = Giants.FLOORS.get(giant, LANDSCAPES[region])
		_fit_floor()


func fit_field(field_size: Vector2) -> void:
	if _field_size == field_size:
		return
	_field_size = field_size
	_fit_floor()


func _fit_floor() -> void:
	var shader := _backdrop.material as ShaderMaterial
	var step := Palette.UNIT if _giant.is_empty() else Giants.unit(_field_size)
	shader.set_shader_parameter("art_pixel", step)
	# 背景上沿比场景多留了两像素，供受击震动使用。
	var summit := _giant == "dragon"
	shader.set_shader_parameter("ledge_y", Summit.new(_field_size).rim + 2.0 if summit else -1.0)
	shader.set_shader_parameter("cliff_y", Giants.edge(_field_size) + 2.0 if _giant == "frostFang" else -1.0)
	shader.set_shader_parameter("silhouette", Giants.PORTRAITS.get(_giant))
	shader.set_shader_parameter("shadow_depth", step * 22)
	queue_redraw()


func shift_shadow(value: float) -> void:
	if value != _shift:
		_shift = value
		_backdrop.material.set_shader_parameter("shadow_shift", value)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Palette.INK, 0.15))
	if _giant == "dragon":
		# 暗角衬出顶端的首领名称、血量和工具按钮。
		for band in 32:
			draw_rect(Rect2(0, band * 3, size.x, 3), Color(Palette.INK, 0.58 * (1.0 - band / 32.0)))
	for band in 25:
		draw_rect(Rect2(0, size.y - 150 + band * 6, size.x, 6), Color(Palette.INK, (band + 1) * 0.7 / 25))
