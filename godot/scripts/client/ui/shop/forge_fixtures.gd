extends RefCounted

## 雪岭铁匠铺。挂架、工具和铁匠都走原生按钮的键盘、读屏和请求锁。
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Mark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const Tools = preload("res://assets/shop/forge_tools.png")
const CATEGORIES := {"weapon": "武器", "armor": "防具", "shoes": "鞋具"}


class Fixture extends Button:
	func _init() -> void:
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for style in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(style, empty)

	func active() -> bool:
		return not disabled and (is_hovered() or has_focus(true))


class Smith extends Fixture:
	# 角色外轮廓在 960×540 画布上的落点。气泡与人物触发同一个回收入口。
	const OUTLINE := [Vector2(44, 282), Vector2(72, 202), Vector2(118, 205), Vector2(94, 166),
		Vector2(116, 141), Vector2(146, 156), Vector2(180, 102), Vector2(237, 94), Vector2(281, 163),
		Vector2(350, 223), Vector2(370, 297), Vector2(309, 303), Vector2(349, 370), Vector2(49, 370)]
	var bubble := Label.new()

	func _init() -> void:
		super()
		accessibility_name = "雪岭铁匠，回收装备"
		add_child(bubble)
		bubble.mouse_filter = MOUSE_FILTER_IGNORE
		bubble.add_theme_stylebox_override("normal", Palette.parchment_panel(10))
		bubble.add_theme_color_override("font_color", Palette.PARCHMENT_INK)
		bubble.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		bubble.position = Vector2(200, 6)
		bubble.minimum_size_changed.connect(bubble.reset_size)
		bubble.draw.connect(_tail)

	func _has_point(point: Vector2) -> bool:
		return bubble.get_rect().has_point(point) or Geometry2D.is_point_in_polygon(point + position, OUTLINE)

	func _tail() -> void:
		for i in 5:
			var p := Vector2(22, bubble.size.y - 4 + 2 * i)
			bubble.draw_rect(Rect2(p, Vector2(14 - 2 * i, 2)), Palette.WOOD_INSET)
			if i < 4:
				bubble.draw_rect(Rect2(p + Vector2(2, 0), Vector2(10 - 2 * i, 2)), Color("ebd5a4"))

	func _draw() -> void:
		if active():
			var p := bubble.position + Vector2(-12, 15)
			for i in 5:
				draw_rect(Rect2(p + Vector2(2 * i, 2 * i), Vector2(2, 18 - i * 4)), Palette.GOLD_BRIGHT)


class Slot extends Fixture:
	var category: String
	var _item := {}
	var _info := {}

	func _init(key: String) -> void:
		super()
		category = key
		toggle_mode = true
		size_flags_horizontal = SIZE_EXPAND_FILL

	func show_item(gear: Dictionary, selected: bool, locked: bool) -> void:
		_item = gear
		disabled = gear.is_empty() or locked
		set_pressed_no_signal(selected)
		_info = {} if gear.is_empty() else Modal.Catalog.equipped_info(gear)
		accessibility_name = CATEGORIES[category] + " · " + ("未装备" if gear.is_empty() else _info.name + " · " + _info.rarity)
		tooltip_text = "" if gear.is_empty() else Modal.item_tooltip(_info)
		accessibility_description = tooltip_text
		queue_redraw()

	func _draw() -> void:
		var x := floorf(size.x / 2)
		var rim := Palette.GOLD_BRIGHT if active() else Color("ad6841")
		var cloth := Color("84283a") if button_pressed else Color("361e2a")
		# 斜裁下摆与缝边，三件装备共用一根横梁。
		for i in 10:
			var y := 0 if i == 0 else 104 + 4 * i
			var width := x - i * 4
			var h := 108 if i == 0 else 4
			draw_rect(Rect2(x - width, y, width * 2, h), Palette.INK)
			draw_rect(Rect2(x - width + 2, y, width * 2 - 4, h), rim)
			if width > 6:
				draw_rect(Rect2(x - width + 4, y, width * 2 - 8, h), cloth)
		for side in [-1, 1]:
			for y in range(8, 106, 8):
				draw_rect(Rect2(x + side * (x - 8), y, 2, 4), Color(rim, 0.55))
		draw_rect(Rect2(x - 8, -5, 16, 23), Palette.INK)
		draw_rect(Rect2(x - 6, -3, 12, 18), rim)
		draw_rect(Rect2(x - 4, 0, 8, 12), Color("593649"))
		draw_rect(Rect2(x - 2, 2, 4, 5), Palette.GOLD_BRIGHT)
		var raised := 4 if active() else 0
		var box := Rect2(x - 32, 22 - raised, 64, 64)
		var caption: String = CATEGORIES[category] + "空位"
		if not _item.is_empty():
			caption = _info.name
			var icon := Art.equipment_icon(_item.kind)
			draw_texture_rect(icon, Rect2(box.position + Vector2(2, 4), box.size), false, Color(Palette.INK, 0.66))
			if not button_pressed:
				draw_texture_rect(icon, box, false)
			var gems := Mark.gems(_info.rarity, true)
			if gems != null:
				draw_texture(gems, Vector2(x - floorf(gems.get_width() / 2.0), 111))
			if _info.get("forged", false):
				draw_texture(Sprites.FORGED, Vector2(size.x - 22, 12))
		if button_pressed or _item.is_empty():
			for r in [Rect2(x - 3, 16, 6, 46), Rect2(x, 60, 12, 6), Rect2(x + 10, 50, 5, 12)]:
				draw_rect(r.grow(2), Palette.INK)
				draw_rect(r, Color("d29862"))
				draw_rect(Rect2(r.position, Vector2(2, r.size.y)), Palette.GOLD_BRIGHT)
		var ink := Palette.GOLD_BRIGHT if active() or button_pressed else Palette.TEXT
		draw_string(Palette.FONT, Vector2(0, 103), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, ink)


class Tool extends Fixture:
	var etch: bool

	func _init(engraving: bool) -> void:
		super()
		etch = engraving
		toggle_mode = true
		accessibility_name = "刻刀，铭刻" if etch else "锻锤，强化"

	func _draw() -> void:
		var hot := active()
		var color := Color("92e7ff") if etch else Color("ffbf4f")
		var tint := Color.WHITE if not disabled else Palette.CARD_UNUSABLE_TINT
		draw_texture_rect_region(Tools, Rect2(0, -6 if hot else 0, 128, 128),
			Rect2(64 if etch else 0, 0, 64, 64), tint)
		var selected := button_pressed and not disabled
		var tag := Rect2(27, 105, 74, 26)
		draw_rect(tag.grow(4), Palette.INK)
		draw_rect(tag.grow(2), Palette.GOLD_BRIGHT if hot else Color("ce8245"))
		draw_rect(tag, color if selected else Palette.WOOD_INSET)
		var ink := Palette.INK if selected else Palette.TEXT if not disabled else Palette.MUTED
		draw_string(Palette.FONT, Vector2(0, 123), "铭刻" if etch else "强化", HORIZONTAL_ALIGNMENT_CENTER, 128, 12, ink)
		if selected:
			for i in 7:
				draw_rect(Rect2(6 + 2 * i, 111 + i, 2, 14 - 2 * i), color)
