extends Control

const Palette = preload("res://scripts/ui/ui_theme.gd")
const LANDSCAPES := {
	"foothill": preload("res://assets/battle/backgrounds/foothill.png"),
	"mountainside": preload("res://assets/battle/backgrounds/mountainside.png"),
	"summit": preload("res://assets/battle/backgrounds/summit.png"),
}
const BOSS_REGIONS := {"banditChief": "foothill", "frostFang": "mountainside", "dragon": "summit"}

var region := "foothill"
var _backdrop := TextureRect.new()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	_backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	_backdrop.texture_filter = TEXTURE_FILTER_NEAREST
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.texture = LANDSCAPES[region]
	var landscape := ShaderMaterial.new()
	landscape.shader = preload("res://scripts/ui/battle_landscape.gdshader")
	landscape.set_shader_parameter("art_pixel", Palette.UNIT)
	_backdrop.material = landscape
	add_child(_backdrop)
	_backdrop.show_behind_parent = true
	_backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	resized.connect(func() -> void:
		landscape.set_shader_parameter("canvas_size", size)
		queue_redraw())


func set_region(value: String) -> void:
	var next := value if LANDSCAPES.has(value) else "foothill"
	if next != region:
		region = next
		_backdrop.texture = LANDSCAPES[region]


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Palette.INK, 0.15))
	for band in 25:
		draw_rect(Rect2(0, size.y - 150 + band * 6, size.x, 6), Color(Palette.INK, (band + 1) * 0.7 / 25))
