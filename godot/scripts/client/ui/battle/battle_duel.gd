extends Label

var vertical := false
var inline_dice := false
var arrow_pixel := 2
var _points_right := false
var _left_score := ""
var _right_score := ""


func show_exchange(left: int, right: int, points_right: bool) -> void:
	var exchange := "%d » %d" % [left, right] if points_right else "%d « %d" % [left, right]
	if vertical:
		exchange = "%d ↑ %d" % [left, right] if points_right else "%d ↓ %d" % [right, left]
	if text == exchange:
		return
	_points_right = points_right
	_left_score = str(left)
	_right_score = str(right)
	text = exchange
	accessibility_name = ("左方攻击总值 %d，右方防御总值 %d" if points_right else "左方防御总值 %d，右方攻击总值 %d") % [left, right]
	if vertical:
		accessibility_name = ("下方攻击总值 %d，上方防御总值 %d" if points_right else "下方防御总值 %d，上方攻击总值 %d") % [left, right]
	visible_characters = 0
	show()
	queue_redraw()


func show_result(result: String) -> void:
	_left_score = ""
	visible_characters = -1
	text = result
	accessibility_name = result
	visible = not result.is_empty()


func _draw() -> void:
	if _left_score.is_empty():
		return
	var font := get_theme_font("font")
	var font_size := get_theme_font_size("font_size")
	var ink := get_theme_color("font_outline_color")
	var gold := get_theme_color("font_color")
	var outline := get_theme_constant("outline_size")
	var center := (size * 0.5).floor()
	if vertical or inline_dice:
		# 巨型首领的合计紧邻箭头，不重复绘制点数。
		for border: int in [outline, 0]:
			for column in range(-3, 4):
				for start: int in [-4, 0]:
					var y := start + absi(column)
					if not _points_right:
						y = -y - 2
					var pos := Vector2(column * arrow_pixel - floorf(arrow_pixel * 0.5), y * arrow_pixel)
					var extent := Vector2(arrow_pixel, 2 * arrow_pixel)
					if inline_dice:
						pos = Vector2(-pos.y - extent.y, pos.x)
						extent = Vector2(extent.y, extent.x)
					var block := Rect2(center + pos, extent)
					draw_rect(block.grow(border), ink if border else gold)
		return
	var baseline := floorf(center.y - font.get_height(font_size) * 0.5 + font.get_ascent(font_size))
	var left_width := ceilf(font.get_string_size(_left_score, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var origin := Vector2(center.x - 24 - left_width, baseline)
	for score: String in [_left_score, _right_score]:
		draw_string_outline(font, origin, score, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, ink)
		draw_string(font, origin, score, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, gold)
		origin.x = center.x + 24
	# Seven rows on a 3px grid give the chevrons the same pixel weight as the scores.
	for border: int in [outline, 0]:
		for row in range(-3, 4):
			for start: int in [-13, -1]:
				var x := start + 3 * (3 - absi(row))
				if not _points_right:
					x = -x - 6
				var block := Rect2(center + Vector2(x, row * 3 - 1), Vector2(6, 3))
				draw_rect(block.grow(border), ink if border else gold)
