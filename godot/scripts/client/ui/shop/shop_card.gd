extends Control

## 按钮负责焦点、按压、禁用和读屏。此层只画货架或旅商的商品，价格和效果来自同一条记录。
const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const SHELF_HEIGHT := 126
const CAMP_HEIGHT := 90

var button: Button
var caption := ""
var category := ""
var slot := ""
var rarity := ""
var effect := ""
var cost := 0
var price_note := ""
var sold := false
var hand_full := false
var art: Texture2D
var tint := Palette.GOLD
var previewed := false:
	set(value):
		if previewed != value:
			previewed = value
			queue_redraw()
var _compact := false
var _camp := false
var _concealed := false


func _init(host: Button) -> void:
	name = "Goods"
	button = host
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	# 保留完整的原生按钮标题供读屏使用，不让其换行决定货架高度。
	button.clip_text = true
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.self_modulate = Color.TRANSPARENT
	button.add_child(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	button.draw.connect(queue_redraw)


func show_offer(offer: Dictionary, gold: int, mine: bool, full := false) -> void:
	var stock: Dictionary = offer.stock
	hand_full = mine and full and stock.type == "scroll"
	cost = int(offer.price)
	sold = offer.get("sold", false)
	# 货架对全桌公开。只有旧房间服未提供牌面时才回退到牌背。
	_concealed = stock.type == "scroll" and (not stock.has("kind") or stock.get("hidden", false))
	var info := {}
	art = null
	slot = ""
	match stock.type:
		"scroll":
			if not _concealed:
				info = Catalog.scroll_info(stock.kind)
				art = Sprites.scroll_art(stock.kind, info.get("category", ""))
			category = "卷轴" if _concealed else "明牌卷轴"
		"equipment":
			info = Catalog.equipment_info(stock.kind)
			category = info.get("categoryName", "装备")
			slot = info.get("category", "")
			art = Art.icon(stock.kind)
			if art == null:
				art = Sprites.equipment_icon(slot, true)
		"statGrowth":
			info = Catalog.stat_growth_info(stock.option)
			category = "永久成长"
			art = Art.icon(stock.option)
			if art == null:
				art = Sprites.scaled("star", 48)
	caption = info.get("name", "一张卷轴" if _concealed else category)
	rarity = info.get("rarity", "")
	button.tooltip_text = Catalog.detail_text(info) if info.has("descriptionBlocks") else ""
	effect = "暂无卷轴详情" if _concealed else Modal.card_description(info)
	tint = Palette.RARITY_LINE.get(rarity, Palette.MUTED if _concealed else Palette.HEALING)
	price_note = "还差 %d" % (cost - gold) if mine and not sold and gold < cost else ""
	var label := caption + " · " + effect if _concealed else " · ".join(
		[category, rarity, caption, effect].filter(func(s: String): return not s.is_empty()))
	var price := "已售罄" if sold else "%d 金币" % cost
	if hand_full and not sold:
		price_note = "手牌已满"
		price += " · " + price_note
		button.tooltip_text += "\n手牌已满，请先出售卷轴。"
	elif not price_note.is_empty():
		price += " · 金币不足，" + price_note
	_set_button(label + " · " + price, SHELF_HEIGHT, not mine or sold or _concealed or gold < cost or hand_full)


func show_supply(scroll: bool, player: Dictionary, compact: bool, full := false) -> void:
	_camp = true
	hand_full = scroll and full
	button.tooltip_text = ""
	_compact = compact
	var prices := Catalog.camp_shop_info()
	cost = int(prices.scrollPrice if scroll else prices.healingPrice)
	var gain := mini(prices.healingAmount, player.maxHp - player.hp)
	caption = "神秘卷轴" if scroll else "恢复生命"
	effect = "随机获得一张卷轴" if scroll else "生命 %d → %d  ·  恢复 %d 点" % [player.hp, player.hp + gain, gain]
	tint = Palette.GOLD_BRIGHT if scroll else Palette.HEALING
	art = Art.icon("mystery" if scroll else "healing")
	if art == null:
		art = Sprites.scaled("scroll" if scroll else "heart", 24)
	price_note = "还差 %d" % (cost - player.gold) if player.gold < cost else ""
	if hand_full:
		effect = "请先出售卷轴"
		price_note = "手牌已满"
	if not scroll and gain == 0:
		effect = "最多恢复 %d 点生命" % prices.healingAmount
		price_note = "生命已满"
	var label := caption if scroll else "%s · %d 点" % [caption, prices.healingAmount]
	label += " · %d 金币 · %s" % [cost, effect]
	_set_button(label + (" · " + price_note if not price_note.is_empty() else ""), 56 if compact else CAMP_HEIGHT, not price_note.is_empty())


func _set_button(label: String, height: int, unavailable: bool) -> void:
	button.text = label
	button.accessibility_name = label
	button.accessibility_description = button.tooltip_text
	button.disabled = button.disabled or unavailable
	button.mouse_default_cursor_shape = CURSOR_ARROW if button.disabled else CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(252 if _compact else 0, height)
	queue_redraw()


func _draw() -> void:
	var active := button.is_hovered() or button.has_focus(true)
	var pressed := button.button_pressed and not button.disabled
	var line := tint.darkened(0.3 if not active else 0.0)
	var fill := Palette.WOOD_INSET.lerp(tint, 0.08 if not active else 0.20)
	if pressed:
		fill = Palette.WOOD
	if sold:
		fill = Palette.BUTTON_DISABLED_BG
		line = Palette.BUTTON_DISABLED_BORDER
	draw_style_box(Palette.pixel_box(fill, line, 0), Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(6, 5, size.x - 12, 2), Color(line, 0.28))
	if previewed or (_camp and active):
		_draw_corners(Palette.GOLD_BRIGHT)
	if _camp:
		_draw_supply(pressed)
	else:
		_draw_offer(pressed)


func _draw_offer(pressed: bool) -> void:
	var center := floorf(size.x * 0.5)
	var at := Vector2(center, 42 + (2 if pressed else 0))
	var ink := Palette.MUTED if sold else tint
	var tag: String = {"明牌卷轴":"卷轴", "永久成长":"成长"}.get(category, category)
	_text(tag, 12, 11, ink)
	RarityMark.draw_top(self, rarity)
	if _concealed:
		var back := Sprites.SCROLL_BACK_SMALL
		draw_texture(back, at - back.get_size() * 0.5, Palette.CARD_UNUSABLE_TINT if sold else Color.WHITE)
	elif art != null:
		if not sold:
			_light(at)
		var side := art.get_width() * maxi(1, 64 / art.get_width())
		draw_texture_rect(art, Rect2(at - Vector2.ONE * (side / 2), Vector2.ONE * side), false,
			Palette.CARD_UNUSABLE_TINT if sold else Color.WHITE)
	_text(caption, center, 78, Palette.MUTED if sold else Palette.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	if previewed:
		for i in range(4):
			draw_rect(Rect2(8 + 2 * i, 46 + 2 * i, 2, 14 - 4 * i), Palette.GOLD_BRIGHT)
	var strip := Rect2(6, size.y - 30, size.x - 12, 24)
	draw_rect(strip, Color(Palette.INK, 0.62))
	draw_rect(Rect2(strip.position, Vector2(strip.size.x, 1)), Color(ink, 0.35))
	if sold:
		_text("已售罄", center, size.y - 24, Palette.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_draw_price(center, size.y - 24)


func _draw_supply(pressed: bool) -> void:
	var icon_side := art.get_width() * (1 if _compact else 2)
	var at := Vector2(30 if _compact else 50, size.y / 2 + (2 if pressed else 0))
	if not _compact and not button.disabled:
		_light(at)
	draw_texture_rect(art, Rect2(at - Vector2.ONE * (icon_side / 2), Vector2.ONE * icon_side), false,
		Palette.CARD_UNUSABLE_TINT if button.disabled else Color.WHITE)
	if _compact:
		_text(caption, 54, 11, tint)
		_text(effect, 54, 30, Palette.MUTED)
		_draw_price(size.x - 68, 11)
		return
	_text(caption, 96, 17, tint, HORIZONTAL_ALIGNMENT_LEFT, 24)
	_text(effect, 96, 54, Palette.MUTED if button.disabled else Palette.TEXT)
	var x := size.x - 64
	draw_rect(Rect2(size.x - 125, 18, 1, size.y - 36), Color(tint, 0.35))
	var price_y := 18 if not price_note.is_empty() else 32
	var left := x - floorf((_width(str(cost), 24) + 26) / 2)
	draw_texture(Sprites.scaled("coin", 24), Vector2(left, price_y + 4))
	_text(str(cost), left + 26, price_y, Palette.GOLD_BRIGHT, HORIZONTAL_ALIGNMENT_LEFT, 24)
	if not price_note.is_empty():
		_text(price_note, x, 50, Palette.MUTED if price_note == "生命已满" else Palette.DANGER, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_price(center: float, y: float) -> void:
	if price_note.is_empty():
		_coin(center, y)
	else:
		var gap := _width(price_note) + 12
		_coin(center - floorf(gap / 2), y)
		_text(price_note, center + floorf((_width(str(cost)) + 28) / 2), y, Palette.DANGER, HORIZONTAL_ALIGNMENT_CENTER)


func _coin(center: float, y: float) -> void:
	var x := center - floorf((_width(str(cost)) + 16) / 2)
	draw_texture(Sprites.scaled("coin", 12), Vector2(x, y))
	_text(str(cost), x + 16, y, Palette.GOLD_BRIGHT)


func _light(at: Vector2) -> void:
	# 阶梯像素光晕，避免平滑矢量圆破坏像素风。
	for step in 5:
		var r := 32 - step * 5
		var c := Color(tint, 0.065)
		draw_rect(Rect2(at.x - r, at.y - r + 4, r * 2, r * 2 - 8), c)
		draw_rect(Rect2(at.x - r + 4, at.y - r, r * 2 - 8, r * 2), c)
	if rarity in ["SR", "PR"]:
		for offset in [Vector2(-38, 12), Vector2(36, -12)]:
			draw_rect(Rect2(at + offset - Vector2(1, 4), Vector2(2, 8)), tint)
			draw_rect(Rect2(at + offset - Vector2(4, 1), Vector2(8, 2)), tint)


func _draw_corners(color: Color) -> void:
	for x in [0, 1]:
		for y in [0, 1]:
			var corner := Vector2(2 + x * (size.x - 6), 2 + y * (size.y - 6))
			draw_rect(Rect2(corner - Vector2(10 * x, 0), Vector2(12, 2)), color)
			draw_rect(Rect2(corner - Vector2(0, 10 * y), Vector2(2, 12)), color)
			draw_rect(Rect2(corner, Vector2(2, 2)), Palette.TEXT)


static func _width(label: String, pixels := 12) -> float:
	return Palette.FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x


func _text(label: String, x: float, y: float, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, pixels := 12) -> void:
	if align != HORIZONTAL_ALIGNMENT_LEFT:
		x -= _width(label, pixels) * (0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
	var point := Vector2(x, y + Palette.FONT.get_ascent(pixels)).floor()
	draw_string(Palette.FONT, point + Vector2.ONE, label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Palette.INK)
	draw_string(Palette.FONT, point, label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)
