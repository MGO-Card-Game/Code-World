extends RefCounted

## 依次为甲架、卷轴纸、鞋台、绒布、软垫和铜盘，贴图共用底边中点。
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Spark = preload("res://scripts/client/ui/art/pixel_sparks.gd")
const CELL := Vector2(96, 64)
const SLOT := {"armor": 0, "shoes": 2, "weapon": 3, "accessory": 4}
const HALF_WIDTH := [62, 61, 80, 90, 84, 78]
const STAND_TOP := [46, 10, 58, 50, 54, 54]


class OfferButton extends Button:
	# 不把商品两侧的空台面或店主伸出的手算作购买区。
	func _has_point(point: Vector2) -> bool:
		var goods := get_node_or_null("Goods")
		if goods == null or goods.display < 0 or not Rect2(Vector2.ZERO, size).has_point(point):
			return false
		var stand: int = goods.display
		var dx := point.x - floorf(size.x / 2)
		if point.y >= 90 and absf(dx - (32 if stand == 3 else 0)) <= 64:
			return true
		if point.y >= STAND_TOP[stand] and point.y <= 114 and absf(dx) <= HALF_WIDTH[stand]:
			return true
		return point.y <= 96 and absf(dx + (16 if stand == 3 else 0)) <= 48


class Sign extends Control:
	var row: int
	var atlas: Texture2D

	func _init(index: int, region: String) -> void:
		row = index
		atlas = Art.MARKETS[region].nav
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var button := get_parent() as Button
		var active := button.is_hovered() or button.has_focus(true)
		var pos := Vector2(0, 2 if button.button_pressed else 0)
		var tint := Color.WHITE if not button.disabled else Palette.CARD_UNUSABLE_TINT
		var src := Rect2(0, row * 36, 78, 36)
		draw_texture_rect_region(atlas, Rect2(pos, Vector2(156, 72)), src, tint)
		var base := pos + (Vector2(80, 57) if row == 0 else Vector2(43, 45))
		var text := "背包" if row == 0 else "离开"
		draw_string(Palette.FONT, base + Vector2(2, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.INK)
		draw_string(Palette.FONT, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.TEXT if active else Palette.GOLD_BRIGHT)
		if active:
			for i in 5:
				draw_rect(Rect2(95 + i * 2 - row * 32, i * 2, 18 - 4 * i, 2), Palette.GOLD_BRIGHT)


static func category(goods) -> int:
	return SLOT.get(goods.slot, 5 if goods.stock_type == "statGrowth" else 1)


static func draw(goods, pressed: bool) -> void:
	var theme: Dictionary = Art.MARKETS[goods.region]
	var stand: int = goods.display
	var center := floorf(goods.size.x / 2)
	var foot := Vector2(center, 114)
	var raised: bool = goods.previewed and not goods.sold
	var at := Vector2(center, 48 if stand != 1 else 59)
	if stand == 3:
		at.x -= 16
	if pressed:
		at.y += 2
	elif raised and stand != 1:
		at.y -= 4
	_shadow(goods, foot - Vector2(0, 6), HALF_WIDTH[stand], 10)
	var origin := Vector2(stand % 3, stand / 3) * CELL
	goods.draw_texture_rect_region(theme.displays, Rect2(foot - Vector2(96, 128), CELL * 2), Rect2(origin, CELL))
	if not goods.sold:
		if stand != 1:
			_shadow(goods, Vector2(center, 83), 34, 6)
		if raised or goods.rarity in ["SR", "PR"]:
			goods._light(at)
		if goods._concealed:
			var back := Sprites.SCROLL_BACK_SMALL
			goods.draw_texture(back, at - back.get_size() / 2)
		elif goods.art != null:
			var side := 64 if stand == 1 else 96
			var rect := Rect2(at - Vector2.ONE * side / 2, Vector2.ONE * side)
			if stand == 1:
				_scroll(goods, rect, theme.ink)
			else:
				goods.draw_texture_rect(goods.art, Rect2(rect.position + Vector2(2, 4), rect.size), false, Color(Palette.INK, 0.55))
				goods.draw_texture_rect(goods.art, rect, false)
		if raised:
			for offset in [Vector2(-57, -22), Vector2(58, 10)]:
				Spark.star(goods, at + offset, 9, Color("aa541c"))
				Spark.star(goods, at + offset, 7, Palette.GOLD_BRIGHT)
				Spark.star(goods, at + offset, 4, Palette.TEXT)
	_draw_tag(goods, center + (32 if stand == 3 else 0), pressed, theme)


## 卷轴画面按原图 1:1 印在纸芯上。纸框带斜角，避免在羊皮纸中嵌一整块方图。
static func _scroll(goods, rect: Rect2, ink: Color) -> void:
	for y in range(0, 64, 2):
		var cut := maxi(0, 14 - mini(y, 62 - y))
		var src := Rect2(cut, y, 64 - 2 * cut, 2)
		var dest := Rect2(rect.position + src.position, src.size)
		goods.draw_rect(dest.grow_individual(2, 2 if y == 0 else 0, 2, 2 if y == 62 else 0), ink)
		goods.draw_texture_rect_region(goods.art, dest, src)


static func _shadow(canvas: Control, at: Vector2, span: int, height: int) -> void:
	for i in range(0, height, 2):
		var radius := span - floori(float(i * i * span) / (height * height * 1.6))
		var tint := Color(Palette.INK, 0.46 - i * 0.025)
		canvas.draw_rect(Rect2(at.x - radius, at.y + i, radius * 2, 2), tint)
		canvas.draw_rect(Rect2(at.x - radius, at.y - 2 - i, radius * 2, 2), tint)


static func _width(text: String) -> int:
	return ceili(Palette.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)


static func _text(canvas: Control, at: Vector2, text: String, color: Color) -> void:
	canvas.draw_string(Palette.FONT, at + Vector2(0, Palette.FONT.get_ascent(12)).floor(), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)


static func _draw_tag(goods, center: float, pressed: bool, theme: Dictionary) -> void:
	var gems := RarityMark.gems(goods.rarity, true)
	var marks := gems.get_width() + 4 if gems != null else 0
	var price := str(goods.cost)
	var note: String = goods.price_note.replace("还差 ", "差 ")
	var cost_width := 16 + _width(price) + (0 if note.is_empty() else 6 + _width(note))
	var name_width := _width(goods.caption) + marks
	var w := maxi(96, maxi(cost_width, name_width) + 24)
	var y := 90 if not pressed else 92
	var area := Rect2(center - floorf(w / 2.0), y, w, 36)
	var ink: Color = theme.ink
	var paper: Color = Color("d9bd94") if goods.sold else Color("fff5c2") if goods.previewed else theme.paper
	var rim: Color = Palette.GOLD_BRIGHT if goods.previewed else theme.rim
	# 每四个像素向外扩一级，让纸签斜靠在托架前面。
	for i in 9:
		var x := area.position.x + 4 - i / 2
		var span := area.size.x - 8 + 2 * (i / 2)
		var top := area.position.y + i * 4
		goods.draw_rect(Rect2(x - 2, top, span + 4, 6), ink)
		goods.draw_rect(Rect2(x, top, span, 4), rim)
		goods.draw_rect(Rect2(x + 2, top + (2 if i == 0 else 0), span - 4, 2 if i in [0, 8] else 4), paper)
	var start := Vector2(center - floorf(name_width / 2.0), y + 4)
	if gems != null:
		goods.draw_texture(gems, start + Vector2(0, 3))
	_text(goods, start + Vector2(marks, 0), goods.caption, ink)
	if goods.sold:
		_text(goods, Vector2(center - 18, y + 19), "已售罄", Palette.PARCHMENT_CRIMSON)
	else:
		var lower := Vector2(center - floorf(cost_width / 2.0), y + 19)
		goods.draw_texture(Sprites.scaled("coin", 12), lower)
		_text(goods, lower + Vector2(16, 0), price, ink)
		if not note.is_empty():
			_text(goods, lower + Vector2(22 + _width(price), 0), note, Palette.PARCHMENT_CRIMSON)
	if goods.previewed:
		for i in 7:
			goods.draw_rect(Rect2(area.position.x - 20 + 2 * i, y + 5 + 2 * i, 2, 26 - 4 * i), ink)
		for i in 5:
			goods.draw_rect(Rect2(area.position.x - 18 + 2 * i, y + 9 + 2 * i, 2, 18 - 4 * i), Palette.GOLD_BRIGHT)
