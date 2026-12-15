extends PanelContainer

## 一侧只展示一种内容：本席编辑器、未公开的报价或已提交的清单。
const Palette = preload("res://scripts/client/ui/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/pixel_sprites.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Modal = preload("res://scripts/client/ui/phase_modal.gd")
const Art = preload("res://scripts/client/ui/shop_art.gd")
const RulesData = preload("res://scripts/shared/data/rules_data.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")

var column := VBoxContainer.new()
var portrait := Sprites.icon()
var player_name := Label.new()
var status := Label.new()
var quantities := Label.new()
var coins := Label.new()
var sealed := VBoxContainer.new()
var receipt := ScrollContainer.new()
var items := VBoxContainer.new()
var changes := HBoxContainer.new()
var balance := Label.new()
var attack := Label.new()
var defense := Label.new()
var _wallet := HBoxContainer.new()
var _seal_label := Label.new()
var _picture: Texture2D
var _right: bool
var _offer := {}


func _init(right: bool) -> void:
	_right = right
	size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 8)
	column.add_child(heading)
	heading.add_child(portrait)
	var identity := VBoxContainer.new()
	identity.alignment = BoxContainer.ALIGNMENT_CENTER
	identity.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(identity)
	player_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	identity.add_child(player_name)
	var progress := HBoxContainer.new()
	progress.add_theme_constant_override("separation", 10)
	identity.add_child(progress)
	progress.add_child(status)
	quantities.add_theme_color_override("font_color", Palette.TEXT)
	progress.add_child(quantities)
	_wallet.add_child(Sprites.icon(Art.icon("purse")))
	coins.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	coins.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	_wallet.add_child(coins)
	heading.add_child(_wallet)
	_build_seal(right)
	receipt.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	receipt.follow_focus = true
	receipt.size_flags_vertical = SIZE_EXPAND_FILL
	items.size_flags_horizontal = SIZE_EXPAND_FILL
	items.add_theme_constant_override("separation", 6)
	receipt.add_child(items)
	column.add_child(receipt)
	changes.alignment = BoxContainer.ALIGNMENT_CENTER
	changes.add_theme_constant_override("separation", 6)
	var caption := Label.new()
	caption.text = "交易后"
	caption.add_theme_color_override("font_color", Palette.MUTED)
	changes.add_child(caption)
	for pair: Array in [["coin", balance], ["sword", attack], ["shield", defense]]:
		changes.add_child(Sprites.icon(Sprites.scaled(pair[0], 24)))
		changes.add_child(pair[1])
	column.add_child(changes)
	clear_offer()


func _build_seal(right: bool) -> void:
	sealed.size_flags_vertical = SIZE_EXPAND_FILL
	sealed.add_theme_constant_override("separation", 8)
	column.add_child(sealed)
	_picture = preload("res://assets/events/travelerGift.png") if right else preload("res://assets/events/commerceOutpost.png")
	var scene := Control.new()
	scene.size_flags_vertical = SIZE_EXPAND_FILL
	scene.texture_filter = TEXTURE_FILTER_NEAREST
	scene.draw.connect(_draw_picture.bind(scene))
	sealed.add_child(scene)
	_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seal_label.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	_seal_label.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	sealed.add_child(_seal_label)


## 保持整数倍像素，窄画幅里同时保留赠礼者的脸和封好的卷轴。
func _draw_picture(scene: Control) -> void:
	var factor := maxi(1, floori(scene.size.x / _picture.get_width()))
	var side := _picture.get_width() * factor
	var height := mini(side, int(scene.size.y))
	var rect := Rect2(((scene.size - Vector2(side, height)) / 2).floor(), Vector2(side, height))
	var top := floorf((side - height) * 0.36 / factor)
	scene.draw_texture_rect_region(_picture, rect, Rect2(0, top, _picture.get_width(), float(height) / factor))
	for i in 16:
		var shade := Color(Palette.FIELD_BG, 1.0 - smoothstep(0, 16, i))
		for x: float in [rect.position.x + i * 3, rect.end.x - (i + 1) * 3]:
			scene.draw_rect(Rect2(x, rect.position.y, 3, height), shade)


func set_player(player: Dictionary, prefix: String, note: String, done: bool) -> void:
	var color := Color.from_string(player.get("color", ""), Palette.ROSTER_PLAYER_FALLBACK)
	add_theme_stylebox_override("panel", Palette.pixel_box(Palette.FIELD_BG, color.darkened(0.26), 12))
	portrait.texture = Sprites.map_portrait(color, _right)
	player_name.text = prefix + player.name
	player_name.tooltip_text = player.name
	player_name.add_theme_color_override("font_color", color.lightened(0.3))
	status.text = note
	status.add_theme_color_override("font_color", Palette.HEALING if done else Palette.MUTED)


func clear_offer() -> void:
	_offer = {}
	quantities.text = ""
	coins.text = ""
	for row in items.get_children():
		items.remove_child(row)
		row.queue_free()
	receipt.scroll_vertical = 0
	receipt.hide()
	_wallet.hide()
	sealed.hide()
	changes.hide()


func conceal(submitted: bool) -> void:
	clear_offer()
	sealed.show()
	_seal_label.text = "报价已封存" if submitted else "正在准备报价"


func show_offer(player: Dictionary, offer: Dictionary, incoming: Dictionary, observer: bool) -> void:
	if _offer != offer:
		clear_offer()
		_offer = offer
		receipt.show()
		_wallet.visible = offer.gold > 0
		coins.text = "%d 金币" % offer.gold
		var counts := PackedStringArray()
		if not offer.scrolls.is_empty():
			counts.append("卷轴 × %d" % offer.scrolls.size())
		if not offer.equipment.is_empty():
			counts.append("装备 × %d" % offer.equipment.size())
		quantities.text = "   ".join(counts)
		# 即使传入的是未裁剪的状态，旁观者也不读取卷轴种类或稀有度。
		if not offer.scrolls.is_empty() and (observer or offer.scrolls[0].get("hidden", false)):
			_add_row("卷轴 × %d" % offer.scrolls.size(), "仅交易双方可查看牌面", Sprites.SCROLL_BACK_SMALL, Palette.MUTED)
		else:
			for card: Dictionary in offer.scrolls:
				var info := Catalog.scroll_info(card.kind)
				_add_card(info, "卷轴", Sprites.scroll_art(card.kind, info.category))
		for item: Dictionary in offer.equipment:
			var info := Catalog.equipment_info(item.kind)
			_add_card(info, info.categoryName, equipment_icon(item.kind))
		if items.get_child_count() == 0:
			_add_row("只交出金币", "没有卷轴或装备", Art.icon("purse"), Palette.GOLD)
	changes.visible = not incoming.is_empty()
	if changes.visible:
		_preview_exchange(player, offer, incoming)


static func equipment_icon(kind: String) -> Texture2D:
	var art := Art.icon(kind)
	return art if art != null else Sprites.equipment_icon(Catalog.equipment_info(kind).category)


func _add_card(info: Dictionary, category: String, texture: Texture2D) -> void:
	_add_row("%s    ·    %s  %s" % [info.name, info.rarity, category], Modal.card_description(info),
		texture, Palette.RARITY_LINE.get(info.rarity, Palette.MUTED))


func _add_row(caption: String, effect: String, texture: Texture2D, tint: Color) -> void:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.FIELD_BG.lerp(tint, 0.09), tint.darkened(0.35), 8))
	frame.focus_mode = FOCUS_ALL
	frame.accessibility_name = caption
	frame.accessibility_description = effect
	frame.draw.connect(func() -> void:
		if frame.has_focus():
			frame.draw_rect(Rect2(Vector2.ONE, frame.size - Vector2.ONE * 2), Palette.GOLD_BRIGHT, false, 2))
	items.add_child(frame)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	frame.add_child(row)
	var icon := Sprites.icon(texture)
	icon.custom_minimum_size = Vector2(64, 64)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	icon.texture_filter = TEXTURE_FILTER_NEAREST
	if texture.get_width() == 32:
		icon.stretch_mode = TextureRect.STRETCH_SCALE
	row.add_child(icon)
	var labels := VBoxContainer.new()
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	labels.size_flags_horizontal = SIZE_EXPAND_FILL
	labels.add_theme_constant_override("separation", 6)
	row.add_child(labels)
	var title := Label.new()
	title.text = caption
	title.add_theme_color_override("font_color", tint)
	labels.add_child(title)
	var description := Label.new()
	description.text = effect
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	labels.add_child(description)


## 预览按装备实例移除，保留同名的另一件。属性计算与实战共用，包含赐福和限时惩罚。
func _preview_exchange(player: Dictionary, outgoing: Dictionary, incoming: Dictionary) -> void:
	var ids: Array = outgoing.equipment.map(func(item: Dictionary): return item.instanceId)
	var gear: Array = player.equipment.filter(func(item: Dictionary): return item.instanceId not in ids)
	gear.append_array(incoming.equipment)
	var after := player.merged({"equipment": gear}, true)
	var rules := RulesData.load_rules()
	_delta(balance, "金币", player.gold, int(player.gold) - int(outgoing.gold) + int(incoming.gold))
	_delta(attack, "攻击", Selectors.combat_stat(player, "attack", rules), Selectors.combat_stat(after, "attack", rules))
	_delta(defense, "防御", Selectors.combat_stat(player, "defense", rules), Selectors.combat_stat(after, "defense", rules))


func _delta(label: Label, stat: String, before: int, after: int) -> void:
	label.text = "%d → %d" % [before, after]
	label.accessibility_name = stat + " " + label.text
	label.tooltip_text = label.accessibility_name
	label.add_theme_color_override("font_color", Palette.TEXT if before == after else (Palette.HEALING if after > before else Palette.DANGER))
