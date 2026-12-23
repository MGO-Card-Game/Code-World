extends Control

## 使用卡牌缩略图区分陷阱，边框显示放置者。标记附在路点上，随棋盘一起缩放。
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const SIDE := 28

var _icon: Texture2D
var _color: Color


func _init() -> void:
	name = "Trap"
	size = Vector2.ONE * SIDE
	z_index = 1
	texture_filter = TEXTURE_FILTER_NEAREST
	mouse_filter = MOUSE_FILTER_PASS


func present(trap: Dictionary, owner: Dictionary, color: Color, waypoint: Vector4) -> void:
	var info := Catalog.scroll_info(trap.kind)
	var icon := Sprites.scroll_thumbnail(trap.kind)
	if _icon != icon or _color != color:
		_icon = icon
		_color = color
		queue_redraw()
	# 旅者站在道路内侧。把标记挂在外侧角上，保留地格主体及四人同格的站位。
	var outer := Vector2(waypoint.x - waypoint.z, waypoint.y - waypoint.w)
	var offset := Vector2(20, 17 * signf(outer.y)) if absf(outer.y) > absf(outer.x) else Vector2(22 * signf(outer.x), -16)
	position = (get_parent().size - size) * 0.5 + offset
	tooltip_text = "%s · %s放置\n%s" % [info.name, owner.name, Catalog.trap_effect(info)]
	accessibility_name = tooltip_text


func _draw() -> void:
	draw_rect(Rect2(-2, 0, SIDE + 4, SIDE), Palette.INK)
	draw_rect(Rect2(0, -2, SIDE, SIDE + 4), Palette.INK)
	draw_rect(Rect2(2, 0, SIDE - 4, SIDE), _color)
	draw_rect(Rect2(0, 2, SIDE, SIDE - 4), _color)
	draw_texture_rect(_icon, Rect2(2, 2, SIDE - 4, SIDE - 4), false)
	# 左上角为图集预留的暗区。每种陷阱都用同一个警示符号，避免被误认成地格奖励。
	draw_rect(Rect2(2, 2, 7, 11), Palette.INK)
	draw_rect(Rect2(4, 3, 3, 6), Palette.GOLD_BRIGHT)
	draw_rect(Rect2(4, 10, 3, 2), Palette.GOLD_BRIGHT)
