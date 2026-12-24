extends RefCounted

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")

## 纯绘制，位置取整。调用方提供队列进度和颜色，不持有计时器、节点或随机状态。
static func star(canvas: CanvasItem, center: Vector2, radius: int, tint: Color) -> void:
	if radius < 1:
		return
	var pos := center.round()
	canvas.draw_rect(Rect2(pos - Vector2(radius, 1), Vector2(radius * 2, 2)), tint)
	canvas.draw_rect(Rect2(pos - Vector2(1, radius), Vector2(2, radius * 2)), tint)
	if radius >= 5:
		canvas.draw_rect(Rect2(pos - Vector2(2, 2), Vector2(4, 4)), tint)


static func coin(canvas: CanvasItem, center: Vector2, turn: float, alpha: float) -> void:
	var pos := center.round()
	var half := 2 + roundi(4 * absf(cos(TAU * turn)))
	canvas.draw_rect(Rect2(pos - Vector2(half, 4), Vector2(2 * half, 9)), Color(Palette.BORDER, alpha))
	canvas.draw_rect(Rect2(pos - Vector2(half - 1, 6), Vector2(2 * half - 2, 12)), Color(Palette.AMBER, alpha))
	canvas.draw_rect(Rect2(pos - Vector2(half, 4), Vector2(2 * half, 7)), Color(Palette.GOLD, alpha))
	canvas.draw_rect(Rect2(pos - Vector2(half - 1, 4), Vector2(half, 3)), Color(Palette.TEXT, alpha))
	if half >= 5:
		canvas.draw_rect(Rect2(pos - Vector2(1, 2), Vector2(2, 4)), Color(Palette.BORDER_WARM, alpha))


static func cross_mark(canvas: CanvasItem, center: Vector2, tint: Color) -> void:
	var pos := center.round()
	canvas.draw_rect(Rect2(pos - Vector2(6, 2), Vector2(12, 4)), tint)
	canvas.draw_rect(Rect2(pos - Vector2(2, 6), Vector2(4, 12)), tint)


static func diamond(canvas: CanvasItem, center: Vector2, radius: int, tint: Color) -> void:
	for i in range(-radius + 1, radius, 2):
		var width := radius - absi(i)
		canvas.draw_rect(Rect2(center.round() + Vector2(-width, i - 1), Vector2(width * 2, 2)), tint)


## 有缺口的八边光环。用水平、竖直和 45° 的边保留像素阶梯。
static func ring(canvas: CanvasItem, center: Vector2, radius: float, tint: Color, gap := 0.0) -> void:
	var r := roundf(radius)
	var d := roundf(radius * 0.43)
	for x in [-1, 1]:
		for y in [-1, 1]:
			var corner := center.round()
			var a := corner + Vector2(x * r, y * d)
			var b := corner + Vector2(x * d, y * r)
			canvas.draw_line(a, b, tint, 2)
			canvas.draw_line(a, corner + Vector2(x * r, y * d * gap).round(), tint, 2)
			canvas.draw_line(b, corner + Vector2(x * d * gap, y * r).round(), tint, 2)
