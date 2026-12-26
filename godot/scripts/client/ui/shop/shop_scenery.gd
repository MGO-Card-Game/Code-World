extends Control

## 货架、付款、入包和满槽取舍的共用背景。反馈只跟随已收到的事件，不生成结算或定时切换阶段。
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Spark = preload("res://scripts/client/ui/art/pixel_sparks.gd")

var picture: Texture2D
var place := ""
var amount := Label.new()
var note := Label.new()
var _cue := VBoxContainer.new()
var _symbol := TextureRect.new()
var _dim := false
var _motion := 0.0
var _animating := false
var _health := false
var _gain := false


func _init() -> void:
	name = "ShopScenery"
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	texture_filter = TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()
	_cue.alignment = BoxContainer.ALIGNMENT_CENTER
	_cue.add_theme_constant_override("separation", 12)
	add_child(_cue)
	_cue.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_cue.hide()
	_symbol.custom_minimum_size = Vector2(96, 96)
	_symbol.size_flags_horizontal = SIZE_SHRINK_CENTER
	_symbol.stretch_mode = TextureRect.STRETCH_SCALE
	_cue.add_child(_symbol)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.add_theme_font_size_override("font_size", 36)
	Palette.apply_text_shadow(amount, 3)
	_cue.add_child(amount)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 24)
	Palette.apply_text_shadow(note, 2)
	_cue.add_child(note)


func playing() -> bool:
	return visible and _cue.visible


func present(id: String, dim: bool, change: Dictionary, now: Dictionary, progress: float) -> void:
	var show_cue := not id.is_empty() and not change.is_empty()
	var redraw := _dim != dim or id != place or _cue.visible != show_cue
	_dim = dim
	if place != id:
		place = id
		match id:
			"casino": picture = preload("res://assets/events/casinoRoulette.png")
			"forge": picture = preload("res://assets/shop/forge_workshop.png")
			_: picture = Art.MARKETS[id].room if id in Art.MARKETS else Art.backdrop(id)
	visible = not place.is_empty()
	_cue.visible = show_cue
	if redraw:
		queue_redraw()
	if not playing():
		return
	var heal: bool = change.type in ["playerHpChanged", "maxHpChanged"]
	_health = heal
	_gain = change.to > change.from
	var symbol := Art.icon("healing" if heal else "purse")
	_symbol.texture = symbol if symbol != null else Sprites.reward_icon("gold")
	amount.text = "恢复 %d 点生命" % (change.to - change.from) if heal else "支付 %d 金币" % (change.from - change.to)
	if change.type == "maxHpChanged":
		amount.text = "生命上限  %d" % change.to
	elif heal and change.get("reason") == "equipment":
		amount.text = "当前生命  %d" % change.to
	elif change.get("reason") == "scrollSale":
		amount.text = "卖出卷轴  +%d 金币" % (change.to - change.from)
	elif change.get("reason") == "equipmentSale":
		amount.text = "回收装备  +%d 金币" % (change.to - change.from)
	var color := Palette.DANGER if change.to < change.from else Palette.HEALING
	amount.add_theme_color_override("font_color", color if heal else Palette.GOLD_BRIGHT)
	# 没有单独入包画面的成长等商品，保留房主发来的结算旁白。
	var narration: bool = now.type == "narration" and not heal and place != "camp"
	note.text = now.text if narration else "%d  →  %d" % [change.from, change.to]
	note.add_theme_font_size_override("font_size", 12 if narration else 24)
	_animating = now.id == change.id
	animate(progress)


func animate(progress: float) -> void:
	if not playing():
		return
	_motion = progress if _animating else 1.0
	_symbol.self_modulate.a = 0.72 + 0.28 * smoothstep(0, 0.24, _motion)
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if picture != null:
		var original := picture.get_size()
		var scale_factor := ceilf(maxf(size.x / original.x, size.y / original.y))
		var extent := original * scale_factor
		draw_texture_rect(picture, Rect2(((size - extent) * 0.5).floor(), extent), false)
		if _dim or place not in Art.MARKETS:
			draw_rect(rect, Color(Palette.INK, 0.58 if _dim else 0.44))
		if _dim:
			for i in 48:
				var x := roundf(i * size.x / 48)
				var width := roundf((i + 1) * size.x / 48) - x
				var fade := 1.0 - smoothstep(0.12, 0.96, absf((i + 0.5) / 24 - 1.0))
				draw_rect(Rect2(x, 0, width, size.y), Color(Palette.INK, 0.63 * fade))
	if not playing():
		return
	# 付款向外、回收向内。治疗沿药瓶两侧上升，装备导致的生命下降不画治疗。
	if _motion >= 1.0:
		return
	var center := (size / 2 - Vector2(0, 46)).floor()
	for i in 8:
		var t := clampf(_motion * 1.25 - (i % 3) * 0.12, 0.0, 1.0)
		var side := 1 if i % 2 else -1
		var alpha := sin(t * PI)
		if _health:
			var pos := center + Vector2(side * (48 + 8 * i), 36 - (84 + i * 8) * t)
			if _gain:
				Spark.cross_mark(self, pos, Color(Palette.HEALING, alpha))
			else:
				Spark.diamond(self, pos, 4, Color(Palette.DANGER, alpha))
		else:
			var f := 1.0 - t if _gain else t
			var x := side * (36 + f * (52 + 12 * i))
			var y := 6 * i - (62 + 5 * i) * 4 * f * (1 - f)
			var point := center + Vector2(x, y - 12).round()
			if i % 3 == 0:
				Spark.star(self, point, 5, Color(Palette.GOLD_BRIGHT, alpha))
			else:
				Spark.coin(self, point, f + i * 0.13, alpha)
