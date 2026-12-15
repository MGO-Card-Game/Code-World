extends RefCounted

## 普通事件用方形插画，领奖只在遮罩上绘制同一场景。所有坐标取整，不改变输入区域。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const GLYPHS := {"recovery": "heart", "hazard": "skull", "reward": "chest", "boon": "star", "casino": "d6"}
const SIDE := 288
const INSET := 18
const PANEL_SIZE := Vector2(736, SIDE + INSET * 2)
## 领奖使用方图中的横向画幅。留出赠礼旅人的眼睛、石中武器的剑柄和钱袋下的金币。
const CROP_Y := {"travelerGift": 0.22, "weaponInStone": 0.12, "lostPurse": 0.74}

var id := ""
var picture: Texture2D
var icon: Texture2D
var color := Palette.GOLD
var _frame: StyleBoxTexture


func set_event(kind: String, category: String) -> void:
	id = kind
	color = Palette.EVENT_COLORS.get(category, Palette.GOLD)
	icon = Sprites.scaled(GLYPHS.get(category, "quest"), 24)
	var path := "res://assets/events/%s.png" % kind
	picture = load(path) if ResourceLoader.exists(path) else null
	_frame = Palette.pixel_box(Palette.INK, color.darkened(0.34), 0)


func clear() -> void:
	id = ""
	picture = null
	icon = null


static func panel_style() -> StyleBoxTexture:
	var style := Palette.pixel_box(Palette.PANEL, Palette.BORDER_WARM, INSET)
	style.content_margin_left = INSET + SIDE + 26
	style.content_margin_right = 24
	return style


func draw(panel: Control, receipt: bool) -> void:
	if id.is_empty():
		return
	if receipt:
		_draw_backdrop(panel)
		return
	var origin := Vector2(INSET, floorf((panel.size.y - SIDE) * 0.5))
	var rect := Rect2(origin, Vector2(SIDE, SIDE))
	panel.draw_style_box(_frame, rect.grow(6))
	if picture != null:
		panel.draw_texture_rect(picture, rect, false)
	else:
		var center := rect.get_center()
		panel.draw_texture_rect(icon, Rect2(center - Vector2(36, 36), Vector2(72, 72)), false)
	for x in [-1, 1]:
		for y in [-1, 1]:
			var corner := rect.get_center() + Vector2(x, y) * (SIDE / 2 + 2)
			var tint := color.lerp(Palette.TEXT, 0.32)
			panel.draw_rect(Rect2(corner - Vector2(2, 2), Vector2(4, 4)), tint)
			panel.draw_rect(Rect2(corner - Vector2(1 + maxi(x * 12, 0), 1), Vector2(14, 2)), tint)
			panel.draw_rect(Rect2(corner - Vector2(1, 1 + maxi(y * 12, 0)), Vector2(2, 14)), tint)


func _draw_backdrop(panel: Control) -> void:
	if picture == null:
		panel.draw_texture_rect(icon, Rect2(Vector2(8, 8), Vector2(48, 48)), false)
		return
	var screen := panel.get_viewport_rect().size
	var side := ceilf(maxf(screen.x, screen.y) / picture.get_width()) * picture.get_width()
	var offset := (screen - Vector2.ONE * side) * Vector2(0.5, CROP_Y.get(id, 0.5))
	var rect := Rect2(offset.floor() - panel.global_position, Vector2.ONE * side)
	panel.draw_rect(Rect2(-panel.global_position, screen), Palette.INK)
	panel.draw_texture_rect(picture, rect, false, Color(1, 1, 1, 0.5))
	# 物品区背后的阴影由中间向两侧递减，左右仍能看清篝火旁的两名旅人。
	for i in 64:
		var x := absf((i + 0.5) / 32 - 1)
		var left := roundf(screen.x * i / 64)
		var right := roundf(screen.x * (i + 1) / 64)
		panel.draw_rect(Rect2(Vector2(left, 0) - panel.global_position, Vector2(right - left, screen.y)),
			Color(Palette.INK, lerpf(0.66, 0.13, smoothstep(0.1, 0.92, x))))


func draw_rule(label: Label) -> void:
	var left := Palette.FONT.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, Palette.FONT_SIZE).x + 16
	var y := floorf(label.size.y * 0.5)
	if left + 10 >= label.size.x:
		return
	label.draw_rect(Rect2(left, y, label.size.x - left - 2, 1), Color(color, 0.4))
	for offset in range(-3, 4):
		var h := 3 - absi(offset)
		label.draw_rect(Rect2(left + offset, y - h, 1, 1 + h * 2), color)
