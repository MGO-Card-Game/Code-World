extends Control

const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
# 同一颗二十面骰的五档原生像素尺寸，按边长取图集横坐标。底图不含点数。
const D20 = preload("res://assets/sprites/d20.png")
const D20_X := {60: 0, 48: 60, 36: 108, 32: 144, 24: 176}
const SMALL_DIGITS := Rect2(108, 36, 7, 9)
const MEDIUM_DIGITS := Rect2(108, 46, 9, 12)

var _face := 0
var _sides := 6
var _lift := 0
var uses_d20: bool:
	get:
		# 旧版先攻事件可能只有最终点数，没有面数。
		return _sides > 6 or _face > 6

var art_size := 32:
	set(value):
		if art_size != value:
			art_size = value
			queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(34, 38)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST


## Both the map and battle dice settle on the same beat as the landing sound.
func present(face: int, sides: int, progress := 1.0, spin_offset := 0) -> void:
	var lift := 0
	if progress < Visual.ROLL_LAND_AT and face > 0:
		var spin := progress / Visual.ROLL_LAND_AT
		face = 1 + posmod(face + spin_offset + floori(spin * 7), maxi(1, sides))
		lift = roundi(sin(PI * spin) * 5)
	elif art_size == Palette.MAP_DIE_SIZE and progress < Visual.ROLL_LAND_AT + 0.22:
		# 地图骰与落定音效共用同一拍，落地后小幅回弹，不再改变骰面。
		var settle := (progress - Visual.ROLL_LAND_AT) / 0.22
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
	if uses_d20:
		_draw_d20(center)
	elif _sides == 6:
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


## D20 只决定外形。保留真实上限与掷出值，数字逐位叠加，超过 20 也不取模。
func _draw_d20(center: Vector2) -> void:
	var side := art_size if D20_X.has(art_size) else 24
	var extent := Vector2.ONE * side
	draw_texture_rect_region(D20, Rect2(center - extent * 0.5, extent), Rect2(Vector2(D20_X[side], 0), extent))
	var digits := str(_face)
	var glyph := MEDIUM_DIGITS if side in [32, 36] and digits.length() <= 2 else SMALL_DIGITS
	var scale := 2 if side >= 48 and digits.length() <= 3 else 1
	var step := (glyph.size.x - 1) * scale
	var width := step * digits.length() + scale
	var pos := (center - Vector2(width, glyph.size.y * scale) * 0.5).ceil()
	for digit in digits:
		var region := glyph
		region.position.x += int(digit) * glyph.size.x
		draw_texture_rect_region(D20, Rect2(pos, glyph.size * scale), region)
		pos.x += step
