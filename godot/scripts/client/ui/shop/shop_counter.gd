extends HBoxContainer

## 商栈和旅商共用柜台。购买、离开、暂时隐藏仍由原弹层的按钮提交。
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Card = preload("res://scripts/client/ui/shop/shop_card.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const STORES := {
	"foothill": ["林间杂货铺", "这批货今早刚到，挑件顺手的吧！"],
	"mountainside": ["云海商栈", "上面风大，看看还缺什么？"],
	"summit": ["星月遗迹", "雷声响起之前，选好你的宝物。"],
	"camp": ["篝火旅商", "烤烤火吧，山风可凉了。"],
}
const PANEL_MARKET := Vector2(900, 456)
const PANEL_CAMP := Vector2(844, 352)

var bag := Button.new()
var sell := Button.new()
var recycle := Button.new()
var portrait := TextureRect.new()
var shop_name := Label.new()
var speech := Label.new()
var preview_name := Label.new()
var description := Label.new()
var balance_hint := Label.new()
var status := Label.new()
var health := Label.new()
var presentation_rate := 1.0
var place := ""
var selected := ""
var _right := VBoxContainer.new()
var _heading := HBoxContainer.new()
var _title := Label.new()
var _region := Label.new()
var _plaque_area := MarginContainer.new()
var _health_row := HBoxContainer.new()
var _hp_bar := ProgressBar.new()
var _wallet := HBoxContainer.new()
var _detail := PanelContainer.new()
var _footer := HBoxContainer.new()
var _comparison := VBoxContainer.new()
var _sign := VBoxContainer.new()
var _options: Modal.ActionList
var _equipment: Array = []
var _mine := false
var _gold := 0
var _scene_color := Palette.GOLD
var _elapsed := 0.0


func _init() -> void:
	name = "ShopCounter"
	hide()
	add_theme_constant_override("separation", 22)
	_build_portrait()
	_right.add_theme_constant_override("separation", 8)
	_right.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(_right)
	_build_header()
	_build_detail()
	visibility_changed.connect(func() -> void: set_process(is_visible_in_tree()))
	_footer.add_theme_constant_override("separation", 6)
	_footer.custom_minimum_size.y = 34
	_footer.size_flags_vertical = SIZE_SHRINK_END | SIZE_EXPAND
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.add_theme_color_override("font_color", Palette.MUTED)
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_footer.add_child(status)
	sell.text = "出售卷轴"
	recycle.text = "回收装备"
	for button: Button in [sell, recycle]:
		button.icon = Sprites.scaled("coin", 12)
		button.custom_minimum_size = Vector2(94, 32)
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		Palette.style_ghost_button(button)
		button.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
		_footer.add_child(button)
	_right.add_child(_footer)


func _build_portrait() -> void:
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_SCALE
	portrait.texture_filter = TEXTURE_FILTER_NEAREST
	portrait.custom_minimum_size.x = 320
	portrait.mouse_filter = MOUSE_FILTER_IGNORE
	portrait.draw.connect(_trim)
	add_child(portrait)
	_plaque_area.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	portrait.add_child(_plaque_area)
	_plaque_area.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_plaque_area.offset_left = 10
	_plaque_area.offset_bottom = -10
	var plaque := PanelContainer.new()
	plaque.add_theme_stylebox_override("panel", Palette.pixel_box(Color(Palette.WOOD_INSET, 0.94), Palette.BORDER_WARM, 10))
	plaque.size_flags_vertical = SIZE_SHRINK_END
	_plaque_area.add_child(plaque)
	_sign.add_theme_constant_override("separation", 4)
	plaque.add_child(_sign)
	shop_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_name.add_theme_font_size_override("font_size", 24)
	_sign.add_child(shop_name)
	speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sign.add_child(speech)
	plaque.add_child(_comparison)
	_comparison.add_theme_constant_override("separation", 4)
	_comparison.hide()


func _build_header() -> void:
	_title.add_theme_font_size_override("font_size", 24)
	Palette.apply_text_shadow(_title, 2)
	_region.size_flags_horizontal = SIZE_EXPAND_FILL
	_region.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_heading.add_theme_constant_override("separation", 10)
	_heading.custom_minimum_size.y = 36
	_heading.add_child(_title)
	_heading.add_child(_region)
	_heading.add_child(_wallet)
	_wallet.add_theme_constant_override("separation", 6)
	var purse := Art.icon("purse")
	_wallet.add_child(Sprites.icon(purse if purse != null else Sprites.scaled("bag", 24)))
	bag.text = "我的背包"
	bag.icon = Sprites.scaled("bag", 24)
	bag.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	bag.custom_minimum_size.x = 88
	Palette.style_ghost_button(bag)
	_heading.add_child(bag)
	_right.add_child(_heading)
	_health_row.custom_minimum_size.y = 26
	_health_row.add_theme_constant_override("separation", 8)
	_health_row.add_child(Sprites.icon(Sprites.scaled("heart", 24)))
	_health_row.add_child(health)
	_hp_bar.show_percentage = false
	Palette.style_hp_bar(_hp_bar)
	_hp_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	_hp_bar.size_flags_vertical = SIZE_SHRINK_CENTER
	_hp_bar.custom_minimum_size.y = 16
	_health_row.add_child(_hp_bar)
	_right.add_child(_health_row)


func _build_detail() -> void:
	_detail.custom_minimum_size.y = 70
	var frame := Palette.inset_panel(8)
	frame.content_margin_top = 6
	frame.content_margin_bottom = 6
	_detail.add_theme_stylebox_override("panel", frame)
	_right.add_child(_detail)
	var labels := VBoxContainer.new()
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	labels.add_theme_constant_override("separation", 5)
	_detail.add_child(labels)
	var line := HBoxContainer.new()
	labels.add_child(line)
	preview_name.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(preview_name)
	line.add_child(balance_hint)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_constant_override("line_spacing", 2)
	labels.add_child(description)


## 只有柜台打开时才接管货架。移交给领奖或赌场之前按原顺序放回，避免主界面保留两套按钮。
func mount(modal, camp: bool) -> void:
	if visible:
		return
	_mount_stock(modal, camp)
	_mount_actions(modal, camp)
	_arrange_counter(modal, camp)
	show()


func _mount_stock(modal, camp: bool) -> void:
	_options = modal.options
	_options.reparent(_right, false)
	_right.move_child(_options, 2)
	_options.add_theme_constant_override("v_separation", 8)
	_options.add_theme_constant_override("h_separation", 8)
	_options.columns = 1 if camp else 3
	modal.details.reparent(_wallet, false)
	modal.details.autowrap_mode = TextServer.AUTOWRAP_OFF
	modal.details.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	modal.details.add_theme_font_size_override("font_size", 24)


func _mount_actions(modal, camp: bool) -> void:
	modal.waiting.reparent(_footer, false)
	modal.waiting.size_flags_horizontal = SIZE_EXPAND_FILL
	modal.minimize.reparent(_heading, false)
	modal.minimize.custom_minimum_size.x = 72
	modal.minimize.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var leave: Button = modal.leave_camp if camp else modal.leave_shop
	leave.reparent(_footer, false)
	leave.custom_minimum_size.x = 98
	leave.mouse_default_cursor_shape = CURSOR_POINTING_HAND


func _arrange_counter(modal, camp: bool) -> void:
	_detail.visible = not camp
	_health_row.visible = camp
	_title.text = "旅商补给" if camp else "沿途商栈"
	_plaque_area.offset_right = -96 if camp else -10
	_right.add_theme_constant_override("separation", 10 if camp else 8)
	var half := (PANEL_CAMP if camp else PANEL_MARKET) / 2
	# 960×540 时右上角的倍速按钮下沿在第 44 行。
	var y := 0 if camp else 6
	modal.column.hide()
	modal.set_anchors_preset(PRESET_CENTER)
	modal.offset_left = -half.x
	modal.offset_right = half.x
	modal.offset_top = y - half.y
	modal.offset_bottom = y + half.y


func unmount(modal) -> void:
	if not visible:
		return
	hide()
	modal.details.reparent(modal.body, false)
	modal.details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal.details.remove_theme_font_size_override("font_size")
	modal.details.remove_theme_color_override("font_color")
	modal.waiting.reparent(modal.body, false)
	modal.waiting.size_flags_horizontal = SIZE_FILL
	_options.reparent(modal.body, false)
	_options.remove_theme_constant_override("v_separation")
	_options.remove_theme_constant_override("h_separation")
	_options = null
	modal.minimize.reparent(modal.header, false)
	modal.minimize.custom_minimum_size.x = 0
	for button: Button in [modal.leave_shop, modal.leave_camp]:
		if button.get_parent() == _footer:
			button.reparent(modal.column, false)
			button.custom_minimum_size.x = 0
	modal.column.show()
	clear()


func clear() -> void:
	place = ""
	portrait.texture = null
	selected = ""
	_equipment = []
	preview_name.text = ""
	description.text = ""
	balance_hint.text = ""
	status.text = ""
	health.text = ""
	_clear_comparison()


func present(id: String, player: Dictionary, mine: bool, pending: bool, region_name := "") -> void:
	_mine = mine
	_gold = int(player.gold)
	_equipment = player.get("equipment", []) if mine else []
	_bind_store(id, region_name)
	_bind_wallet(player, pending)
	if place == "camp":
		health.text = "生命  %d / %d" % [player.hp, player.maxHp]
		_hp_bar.max_value = player.maxHp
		_hp_bar.value = player.hp
		return
	if not _options.buttons.has(selected):
		selected = "" if _options.buttons.is_empty() else _options.buttons.keys()[0]
	_preview(selected)


func _bind_store(id: String, region_name: String) -> void:
	if id != place:
		place = id if STORES.has(id) else "foothill"
		_elapsed = 0.0
		_scene_color = {"foothill": Palette.HEALING, "mountainside": Palette.RARITY_LINE.R,
			"summit": Palette.RARITY_LINE.SR}.get(place, Palette.GOLD_BRIGHT)
		portrait.texture = Art.portrait(place)
		_region.add_theme_color_override("font_color", _scene_color)
		shop_name.text = STORES[place][0]
		shop_name.add_theme_color_override("font_color", _scene_color)
		speech.text = STORES[place][1]
		portrait.queue_redraw()
	_region.text = "" if region_name.is_empty() else "◆ " + region_name


func _bind_wallet(player: Dictionary, pending: bool) -> void:
	status.visible = _mine
	sell.visible = _mine
	recycle.visible = _mine
	recycle.disabled = pending or _equipment.is_empty()
	recycle.tooltip_text = "选择已穿戴的装备，查看回收报价" if not _equipment.is_empty() else "暂无可回收的装备"
	var held := Hand.count(player)
	var limit := int(Rules.load_rules().limits.scrollHand)
	sell.disabled = pending or held == 0
	sell.tooltip_text = "多选卷轴，按固定价格出售" if held > 0 else "暂无可出售的卷轴"
	status.text = "正在确认……" if pending else "手牌 %d/%d  ·  %s" % [held, limit, player.name]
	status.add_theme_color_override("font_color", Palette.hand_color(held, limit))
	sell.accessibility_description = sell.tooltip_text if _mine else ""
	recycle.accessibility_description = recycle.tooltip_text if _mine else ""
	bag.disabled = pending


func watch(button: Button, key: String) -> void:
	button.mouse_entered.connect(_hover_offer.bind(key))
	button.focus_entered.connect(_preview.bind(key))


func _hover_offer(key: String) -> void:
	# 从键盘切换到鼠标时，Enter 不能买到上一件仍持有焦点的商品。
	if _options == null or not _options.buttons.has(key):
		return
	if not Modal.follow_hover(_options.buttons[key], _options.buttons):
		_preview(key)


func _preview(key: String) -> void:
	if not visible or _options == null or not _options.buttons.has(key):
		return
	selected = key
	for id: String in _options.buttons:
		var goods: Card = _options.buttons[id].get_node("Goods")
		goods.previewed = id == key
	var card: Card = _options.buttons[key].get_node("Goods")
	_show_detail(card)
	_show_balance(card)
	_compare(card)


func _show_detail(card: Card) -> void:
	preview_name.text = card.caption + "   ·   " + card.category
	if not card.rarity.is_empty():
		preview_name.text += "   ·   " + card.rarity
	preview_name.add_theme_color_override("font_color", card.tint)
	# 货架预览只有两行，独立效果用句号分隔并按可用宽度换行。
	description.text = card.effect.replace("\n", "")


func _show_balance(card: Card) -> void:
	balance_hint.add_theme_color_override("font_color", Palette.MUTED)
	if card.sold:
		balance_hint.text = "已售罄"
	elif card.hand_full:
		balance_hint.text = "手牌已满，请先出售卷轴"
		balance_hint.add_theme_color_override("font_color", Palette.DANGER)
	elif not _mine:
		balance_hint.text = ""
	elif _gold < card.cost:
		balance_hint.text = "还差 %d 金币" % (card.cost - _gold)
		balance_hint.add_theme_color_override("font_color", Palette.DANGER)
	else:
		balance_hint.text = "购买后剩余 %d 金币" % (_gold - card.cost)
		balance_hint.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)


func _clear_comparison() -> void:
	_comparison.hide()
	_sign.show()
	for child in _comparison.get_children():
		_comparison.remove_child(child)
		child.queue_free()


func _compare(card: Card) -> void:
	_clear_comparison()
	if card.slot.is_empty() or not _mine or card.sold:
		return
	var equipped: Array[Dictionary] = []
	for item: Dictionary in _equipment:
		var info := Catalog.equipped_info(item)
		if info.get("category") == card.slot:
			equipped.append(info)
	var capacity: int = Rules.load_rules().slots[card.slot]
	_sign.hide()
	_comparison.show()
	var note := "购买后需取舍" if equipped.size() >= capacity else "购买后直接装备"
	_line("%s栏  %d/%d    ·    %s" % [card.category, equipped.size(), capacity, note], Palette.GOLD_BRIGHT)
	for info in equipped:
		_line("已装备   %s  ·  %s" % [info.name, info.rarity], Palette.RARITY_LINE[info.rarity])
		_line(Modal.card_description(info), Palette.TEXT)


func _line(text: String, color: Color) -> void:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	label.add_theme_color_override("font_color", color)
	_comparison.add_child(label)


func _trim() -> void:
	var rect := Rect2(Vector2.ZERO, portrait.size)
	portrait.draw_rect(rect.grow(5), Palette.INK, false, 6)
	portrait.draw_rect(rect.grow(4), _scene_color.darkened(0.38), false, 2)
	for x in [0, 1]:
		for y in [0, 1]:
			var p := Vector2(-4 + (rect.size.x + 8) * x, -4 + (rect.size.y + 8) * y)
			portrait.draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Palette.GOLD_BRIGHT)
			portrait.draw_rect(Rect2(p - Vector2(16 * x, 1), Vector2(16, 2)), Palette.GOLD)
			portrait.draw_rect(Rect2(p - Vector2(1, 16 * y), Vector2(2, 16)), Palette.GOLD)
	if portrait.texture != null:
		_draw_motes()


func _process(delta: float) -> void:
	var tick := floori(_elapsed * 10)
	_elapsed += delta * presentation_rate
	if tick != floori(_elapsed * 10):
		portrait.queue_redraw()


## 灯火、锻炉、水晶和篝火各有一个发光点。只移动像素光点，立绘和按钮保持原位。
func _draw_motes() -> void:
	var center: Vector2 = {"foothill":Vector2(44, 66), "mountainside":Vector2(78, 230),
		"summit":Vector2(272, 212), "camp":Vector2(284, 240)}[place]
	var crystal := place == "summit"
	var color: Color = Palette.RARITY_LINE.R if crystal else Palette.GOLD_BRIGHT
	for i in 7:
		var t := fmod(_elapsed * (0.48 + i * 0.03) + i * 0.37, 1.0)
		var dx := sin(i * 2.1 + t * 3.2) * 21
		var p := center + Vector2(dx, 10 - 58 * t).round()
		portrait.draw_rect(Rect2(p, Vector2(2, 4)), Color(color, sin(t * PI)))
		if crystal or i % 3 == 0:
			portrait.draw_rect(Rect2(p + Vector2(-2, 1), Vector2(6, 2)), Color(color, sin(t * PI)))
