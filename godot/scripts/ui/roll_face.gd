extends Control

const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")
const LAND_AT := 0.32

var _face := 0
var _sides := 6
var _lift := 0
var art_size := 32


func _init() -> void:
	custom_minimum_size = Vector2(34, 38)
	mouse_filter = MOUSE_FILTER_IGNORE


## Both the map and battle dice settle on the same beat as the landing sound.
func present(face: int, sides: int, progress := 1.0, spin_offset := 0) -> void:
	var lift := 0
	if progress < LAND_AT and face > 0:
		var spin := progress / LAND_AT
		face = 1 + posmod(face + spin_offset + floori(spin * 7), maxi(1, sides))
		lift = roundi(sin(PI * spin) * 5)
	elif art_size == 60 and progress < LAND_AT + 0.22:
		# 地图骰与落定音效共用同一拍，落地后小幅回弹，不再改变骰面。
		var settle := (progress - LAND_AT) / 0.22
		lift = roundi(-3.0 * cos(TAU * settle) * (1.0 - settle))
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
		var art := Sprites.scaled("d%d" % _face, art_size)
		draw_texture(art, (center - art.get_size() / 2).floor())
	else:
		var extent := Vector2(art_size - 2, art_size - 6)
		var bounds := Rect2((center - extent * 0.5).floor(), extent)
		draw_rect(bounds, Palette.WOOD)
		draw_rect(bounds, Palette.GOLD, false, 2)
		var font_size := 24 if art_size >= 48 else 12
		var baseline := center.y + floorf((Palette.FONT.get_ascent(font_size) - Palette.FONT.get_descent(font_size)) * 0.5)
		draw_string(Palette.FONT, Vector2(bounds.position.x, baseline), str(_face), HORIZONTAL_ALIGNMENT_CENTER, extent.x, font_size, Palette.TEXT)
