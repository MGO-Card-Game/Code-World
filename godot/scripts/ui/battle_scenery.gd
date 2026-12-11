extends Control

const Palette = preload("res://scripts/ui/ui_theme.gd")
const PANORAMA := preload("res://assets/lobby/summit-camp.png")
# The first tent pixel lies below this crop. The valley stays continuous across both combatants.
const SKYLINE_BOTTOM := 149
const MEADOW_EDGE := [0, -2, -1, 1, 0, -2, 0, 1, 2, 1, -1, 0, -1, -2, 0, 1]


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	clip_contents = true


func _draw() -> void:
	if size.x < 2 or size.y < 2:
		return
	var horizon := floorf(size.y * 0.60)
	var pixel := maxi(1, ceili(maxf(size.x / PANORAMA.get_width(), (horizon + 8) / SKYLINE_BOTTOM)))
	var sample_size := Vector2(ceilf(size.x / pixel), ceilf((horizon + 6 * pixel) / pixel))
	sample_size.y = minf(sample_size.y, SKYLINE_BOTTOM)
	var sample_origin := Vector2(floorf((PANORAMA.get_width() - sample_size.x) / 2), maxf(0, minf(16, SKYLINE_BOTTOM - sample_size.y)))
	var dest := Rect2(Vector2(floorf((size.x - sample_size.x * pixel) / 2), 0), sample_size * pixel)
	draw_texture_rect_region(PANORAMA, dest, Rect2(sample_origin, sample_size))
	draw_rect(dest, Color(Palette.INK, 0.27))

	# The distant grass catches the last light. Shorter, darker strokes make the
	# foreground readable under the feet and the result banner.
	var mid := Palette.LOBBY_GRASS_RIM.darkened(0.23)
	var rim := Palette.REGION_PALETTES.foothill[2] as Color
	var front := Palette.LOBBY_GRASS.darkened(0.18)
	var step_width := pixel * 10
	var foreground := floorf(size.y * 0.77)
	for index in ceili(size.x / step_width):
		var x := index * step_width
		var y: float = horizon + MEADOW_EDGE[index % MEADOW_EDGE.size()] * pixel
		draw_rect(Rect2(x, y, step_width, size.y - y), mid)
		draw_rect(Rect2(x, y, step_width, pixel), rim.darkened(0.14))
		var front_y: float = foreground + MEADOW_EDGE[(index + 5) % MEADOW_EDGE.size()] * pixel
		draw_rect(Rect2(x, front_y, step_width, size.y - front_y), front)
		if index % 4 == 0:
			draw_rect(Rect2(x + pixel, front_y, step_width - 2 * pixel, pixel), Palette.LOBBY_PINE_HI)
	for index in ceili(size.x / (pixel * 12)):
		var x := (index * 12 + (index * 7) % 9) * pixel
		var y := floorf(lerpf(horizon + 4 * pixel, foreground - pixel, float((index * 13) % 23) / 23.0))
		draw_rect(Rect2(x, y, (3 + index % 5) * pixel, pixel), Palette.LOBBY_GRASS)
		if index % 3 == 1:
			draw_rect(Rect2(x + 2 * pixel, y - pixel, pixel, pixel), rim.darkened(0.22))
	for index in ceili(size.x / (pixel * 26)):
		var x := (index * 26 + (index * 5) % 13) * pixel
		var y := foreground + 3 * pixel + (index * 7 % 11) * pixel
		draw_rect(Rect2(x, y, 4 * pixel, pixel), Palette.LOBBY_PINE)
		draw_rect(Rect2(x + pixel, y - 2 * pixel, pixel, 2 * pixel), Palette.LOBBY_PINE_HI)
		draw_rect(Rect2(x + 3 * pixel, y - pixel, pixel, pixel), Palette.LOBBY_PINE_HI)
	# A stepped ink wash anchors the hand to the meadow.
	for band in 30:
		draw_rect(Rect2(0, size.y - 150 + band * 5, size.x, 5), Color(Palette.INK, (band + 1) * 0.7 / 30))
