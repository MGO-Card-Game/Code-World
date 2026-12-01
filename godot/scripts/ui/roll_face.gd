extends Control

const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")
const LAND_AT := 0.32

var _face := 0
var _sides := 6
var _lift := 0


func _init() -> void:
	custom_minimum_size = Vector2(34, 38)
	mouse_filter = MOUSE_FILTER_IGNORE


## Both the map and battle dice settle on the same beat as the landing sound.
func present(face: int, sides: int, progress := 1.0) -> void:
	var lift := 0
	if progress < LAND_AT and face > 0:
		var spin := progress / LAND_AT
		face = 1 + posmod(face + floori(spin * 7), maxi(1, sides))
		lift = roundi(sin(PI * spin) * 5)
	if _face != face or _sides != sides or _lift != lift:
		_face = face
		_sides = sides
		_lift = lift
		queue_redraw()


func _draw() -> void:
	if _face <= 0:
		return
	var center := (size * 0.5).floor() + Vector2(0, 2 - _lift)
	if _sides == 6 and _face <= 6:
		var art := Sprites.scaled("d%d" % _face, 32)
		draw_texture(art, (center - art.get_size() / 2).floor())
	else:
		draw_rect(Rect2(center - Vector2(15, 13), Vector2(30, 26)), Palette.WOOD)
		draw_rect(Rect2(center - Vector2(15, 13), Vector2(30, 26)), Palette.GOLD, false, 2)
		draw_string(Palette.FONT, center + Vector2(-15, 5), str(_face), HORIZONTAL_ALIGNMENT_CENTER, 30, 12, Palette.TEXT)
