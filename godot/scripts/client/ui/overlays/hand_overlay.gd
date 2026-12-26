extends "res://scripts/client/ui/common/phase_modal.gd"

## 选择只保存在本席。复用卷轴卡面和金框，按实例区分同名牌。
signal sale_closed
signal exchange_closed(count: int)

const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const HandInput = preload("res://scripts/client/ui/overlays/hand_input.gd")
const Card = preload("res://scripts/client/ui/common/scroll_card.gd")
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")

var grid := GridContainer.new()
var preview := Card.new(2)
var description := Label.new()
var summary := Label.new()
var back := Button.new()
var reset := Button.new()
var confirm := Button.new()
var waiting := Label.new()
var buttons := {}
var _backs := Control.new()
var _price_strip := PanelContainer.new()
var _viewport := ScrollContainer.new()
var _content := HBoxContainer.new()
var _footer := HBoxContainer.new()
var _hint := Label.new()
var _count := Label.new()
var _type := Label.new()
var _rules := Rules.load_rules()
var _hand: HandInput
var _selected := {}
var _new_ids: Array:
	get: return _hand.new_ids if _hand != null else []
var _shop_key := []
var _exchange_count := 0
var _locked := false
var _review := false


func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	title.hide()
	divider.hide()
	body_scroll.hide()
	header.custom_minimum_size.y = 34
	kicker.size_flags_horizontal = SIZE_SHRINK_BEGIN
	kicker.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	Palette.apply_text_shadow(kicker, 2)
	header.add_child(_count)
	var count_box := Palette.nameplate_box(4)
	count_box.content_margin_left = 8
	count_box.content_margin_right = 8
	_count.add_theme_stylebox_override("normal", count_box)
	header.add_child(_hint)
	_hint.size_flags_horizontal = SIZE_EXPAND_FILL
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.move_child(minimize, -1)
	minimize.custom_minimum_size = Vector2(88, 30)
	_content.add_theme_constant_override("separation", 10)
	_content.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(_content)
	_build_preview()
	_build_grid()
	column.add_child(_footer)
	_footer.add_theme_constant_override("separation", 8)
	_footer.add_child(back)
	_footer.add_child(reset)
	_footer.add_child(summary)
	_footer.add_child(confirm)
	summary.size_flags_horizontal = SIZE_EXPAND_FILL
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for button: Button in [back, reset, confirm]:
		button.custom_minimum_size = Vector2(148, 38)
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		Palette.style_ghost_button(button)
	reset.text = "清空选择"
	reset.custom_minimum_size.x = 88
	confirm.custom_minimum_size.x = 176
	Palette.style_primary_button(confirm, 12)
	reset.pressed.connect(_clear_selection)
	back.pressed.connect(_back)
	confirm.pressed.connect(_confirm)
	_build_waiting()


func _build_waiting() -> void:
	_backs.mouse_filter = MOUSE_FILTER_IGNORE
	_backs.custom_minimum_size = Vector2(144, 106)
	_backs.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(_backs)
	# 只画固定的三张卡背，不根据其他玩家收到的牌生成节点。
	for x: int in [0, 72, 36]:
		var card := Sprites.icon(Sprites.SCROLL_BACK)
		card.position = Vector2(x, 4 if x == 36 else 14)
		if x != 36:
			card.modulate = Palette.CARD_UNUSABLE_TINT
		_backs.add_child(card)
	column.add_child(waiting)
	waiting.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	waiting.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	waiting.size_flags_vertical = SIZE_EXPAND_FILL


func _build_preview() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Palette.inset_panel(9))
	panel.custom_minimum_size.x = 198
	_content.add_child(panel)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(_type)
	_type.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var center := CenterContainer.new()
	box.add_child(center)
	center.add_child(preview)
	preview.lift_face = false
	preview.mouse_filter = MOUSE_FILTER_IGNORE
	preview.focus_mode = FOCUS_NONE
	box.add_child(description)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_constant_override("line_spacing", 2)
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	description.custom_minimum_size.y = 78


func _build_grid() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Palette.inset_panel(6))
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	_content.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.add_child(_viewport)
	_viewport.size_flags_vertical = SIZE_EXPAND_FILL
	_viewport.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_viewport.follow_focus = true
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	margin.size_flags_vertical = SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 4)
	_viewport.add_child(margin)
	grid.columns = 8
	grid.size_flags_horizontal = SIZE_SHRINK_CENTER
	grid.size_flags_vertical = SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 14)
	margin.add_child(grid)
	_build_prices(box)


func _build_prices(box: VBoxContainer) -> void:
	box.add_child(_price_strip)
	_price_strip.add_theme_stylebox_override("panel", Palette.nameplate_box(6))
	var prices := HBoxContainer.new()
	_price_strip.add_child(prices)
	prices.alignment = BoxContainer.ALIGNMENT_CENTER
	prices.add_theme_constant_override("separation", 12)
	var label := Label.new()
	label.text = "回收价"
	label.add_theme_color_override("font_color", Palette.MUTED)
	prices.add_child(label)
	for rarity: String in Catalog.load_catalog().rarities:
		var cell := HBoxContainer.new()
		prices.add_child(cell)
		var rank := Label.new()
		rank.text = rarity
		rank.add_theme_color_override("font_color", Palette.RARITY_LINE[rarity])
		cell.add_child(RarityMark.new(rarity, true))
		cell.add_child(rank)
		cell.add_child(Sprites.icon(Sprites.scaled("coin", 12)))
		var price := Label.new()
		price.text = str(int(_rules.economy.scrollResale[rarity]))
		price.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
		cell.add_child(price)


func _arrange_hand(mine: bool) -> void:
	_content.visible = mine
	_footer.visible = mine
	_backs.visible = not mine
	waiting.visible = not mine
	_count.visible = mine
	_hint.visible = mine
	kicker.size_flags_horizontal = SIZE_SHRINK_BEGIN if mine else SIZE_EXPAND_FILL
	var n := _hand.cards.size()
	_price_strip.visible = selling() and n <= 12
	var rows := 1 if n <= 5 else (2 if _price_strip.visible else 3)
	grid.columns = clampi(ceili(float(n) / rows), 1, 9)
	# 扩容后的 25 张手牌与两张战利品在 960 宽画布上仍可一屏取舍。
	grid.add_theme_constant_override("h_separation", 2 if grid.columns == 9 else 8)
	var half := Vector2(clampi(130 + grid.columns * 40, 352, 466), 228) if mine else Vector2(195, 113)
	offset_left = -half.x
	offset_right = half.x
	offset_top = 6 - half.y
	offset_bottom = 6 + half.y


func selling() -> bool:
	return not _shop_key.is_empty()


func open_sale(shop_key: Array) -> void:
	clear()
	_shop_key = shop_key.duplicate()


func exchanging() -> bool:
	return _exchange_count > 0


func open_exchange(count: int) -> void:
	clear()
	_exchange_count = count


func clear() -> void:
	hide()
	_shop_key = []
	_exchange_count = 0
	phase_key = []
	_clear_cards()


func _clear_cards() -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	buttons.clear()
	_hand = null
	_selected.clear()
	_review = false
	confirm.accessibility_description = ""
	back.accessibility_description = ""
	summary.text = ""
	_hint.text = ""
	_viewport.scroll_vertical = 0
	_type.text = ""
	description.text = ""
	preview.show_card({}, false)


func set_game_state(state: Dictionary, viewer: String, playback: Playback, shop_key: Array, pending: bool) -> void:
	var overflow: bool = state.phase.kind == "handOverflow"
	if exchanging() and (state.phase.kind != "mapEventNotice" or not state.phase.notice.get("exchangePending", false)
			or state.phase.notice.playerId != viewer):
		clear()
	if not overflow and not exchanging() and (not selling() or _shop_key != shop_key):
		if not phase_key.is_empty() or selling():
			clear()
		return
	if overflow:
		_shop_key = []
	var hand := HandInput.new(state, viewer, _exchange_count)
	if selling() and (hand.cards.is_empty() or (not phase_key.is_empty() and hand.key != phase_key)):
		clear()
		return
	_locked = pending or playback.is_playing()
	var changed := hand.key != phase_key
	if changed:
		_clear_cards()
		phase_key = hand.key
	_hand = hand
	if changed:
		Palette.style_ghost_button(back, overflow)
		Palette.style_primary_button(confirm, 12, overflow)
		_build_hand(hand.cards.values())
		_arrange_hand(hand.mine)
	if hand.mine:
		_sync()
	else:
		emblem.texture = Sprites.scaled("scroll", 24)
		kicker.text = "手牌取舍"
		waiting.text = "等待%s整理手牌……" % hand.owner_name
	visible = not playback.is_playing() and playback.lingering_battle.is_empty()


func _build_hand(cards: Array) -> void:
	for card: Dictionary in cards:
		var id: String = card.instanceId
		var info := Catalog.held_scroll_info(card)
		var button := Card.new()
		button.toggle_mode = true
		button.show_card(info, true, card.kind)
		button.tooltip_text = Catalog.detail_text(info)
		button.accessibility_name = info.name + " · " + info.rarity
		button.accessibility_description = button.tooltip_text
		grid.add_child(button)
		if selling() or id in _new_ids:
			_badge(button, Hand.sale_price(card, _rules) if selling() else 0)
		button.pressed.connect(_toggle.bind(id))
		button.mouse_entered.connect(_preview.bind(id))
		button.focus_entered.connect(_preview.bind(id))
		buttons[id] = button
	if not cards.is_empty():
		_preview(cards[0].instanceId)


func _badge(button: Card, price: int) -> void:
	var badge := Panel.new()
	badge.name = "Badge"
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	button.face.add_child(badge)
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(label)
	if price > 0:
		badge.add_theme_stylebox_override("panel", Palette.flat_box(Palette.INK, Palette.WOOD, 1, 0))
		badge.size = Vector2(30 if price >= 10 else 24, 18)
		var coin := Sprites.icon(Sprites.scaled("coin", 12))
		coin.position = Vector2(1, 3)
		badge.add_child(coin)
		label.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
		label.text = str(price)
		label.position.x = 12
		button.accessibility_name += " · 售价 %d 金币" % price
	else:
		label.text = "新"
		badge.add_theme_stylebox_override("panel", Palette.flat_box(Palette.GOLD_BRIGHT, Palette.INK, 1, 0))
		label.add_theme_color_override("font_color", Palette.INK)
		badge.size = Vector2(18, 18)
		button.accessibility_name += " · 新牌"
	label.size = badge.size - label.position


func _preview(id: String) -> void:
	if _hand == null or not _hand.cards.has(id) or (_review and id not in _selected):
		return
	var card: Dictionary = _hand.cards[id]
	var info := Catalog.held_scroll_info(card)
	preview.show_card(info, true, card.kind)
	_type.text = "%s  ·  %s" % [info.rarity, info.categoryName]
	if selling():
		_type.text += "  ·  %d 金币" % Hand.sale_price(card, _rules)
	elif id in _new_ids:
		_type.text += "  ·  新牌"
	_type.add_theme_color_override("font_color", Palette.RARITY_LINE[info.rarity])
	description.text = wrapped_description(info)


func _toggle(id: String) -> void:
	if _locked or _review or not is_visible_in_tree() or _hand == null or not _hand.cards.has(id):
		return
	if _hand.capped(id, _selected):
		return
	if not _selected.erase(id):
		_selected[id] = _hand.cards[id]
	_preview(id)
	_sync()


func _clear_selection() -> void:
	if not _locked and reset.is_visible_in_tree() and _hand != null and _hand.mine:
		_selected.clear()
		_sync()


func _sync() -> void:
	var limit := _hand.limit
	var n := _selected.size()
	var left := _hand.cards.size() - n
	for id: String in buttons:
		var button: Card = buttons[id]
		var capped := _hand.capped(id, _selected)
		button.disabled = _locked or _review or capped
		button.set_chosen(id in _selected)
		var badge := button.face.get_node_or_null("Badge") as Panel
		if badge != null:
			# 右上方保留选中勾。价签和新牌标记避开上沿菱钻与放大的分类角标。
			badge.position = Vector2(68 - badge.size.x, 15 if id in _selected else 8)
		button.modulate = Palette.CARD_UNUSABLE_TINT if capped or (_review and id not in _selected) else Color.WHITE
	_count.text = "手牌  %d / %d" % [_hand.held, limit]
	_count.add_theme_color_override("font_color", Palette.hand_color(_hand.held, limit))
	back.visible = not _hand.limit_reduced
	back.disabled = _locked or (not selling() and _hand.held > limit)
	reset.disabled = _locked or n == 0
	reset.visible = not _review
	confirm.disabled = _locked or not _hand.can_confirm(n, limit)
	_hint.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	summary.add_theme_color_override("font_color", Palette.TEXT)
	# 二次确认时将最终操作移到另一侧，避免快速双击直接卖掉稀有牌。
	_footer.move_child(confirm, 0 if _review else -1)
	if exchanging():
		_sync_exchange(n)
	elif selling():
		_sync_sale(n, left)
	else:
		emblem.texture = Sprites.scaled("scroll", 24)
		kicker.text = "手牌取舍"
		if _hand.limit_reduced:
			_hint.text = "手牌上限降至 %d 张，至少弃掉 %d 张" % [limit, _hand.cards.size() - limit]
		else:
			_hint.text = "新获 %d 张    ·    新旧牌均可选，至少弃掉 %d 张" % [_new_ids.size(), _hand.cards.size() - limit]
			back.text = "放弃新牌" if _new_ids.size() == 1 else "放弃全部 %d 张新牌" % _new_ids.size()
			back.accessibility_description = "放弃" + _card_names(_new_ids)
		summary.text = "已选 %d 张    ·    弃牌后保留 %d / %d 张" % [n, left, limit]
		if left > limit:
			summary.text = "已选 %d 张    ·    还需选择 %d 张" % [n, left - limit]
			summary.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
		confirm.text = "确认弃掉 %d 张" % n if n > 0 else "确认弃牌"
	confirm.accessibility_description = summary.text
	if n > 0:
		confirm.accessibility_description += " · " + _card_names(_selected.keys())


func _card_names(ids: Array) -> String:
	var names := PackedStringArray()
	for id: String in ids:
		names.append(Catalog.scroll_name(_hand.cards[id].kind))
	return "、".join(names)


func _sync_exchange(n: int) -> void:
	emblem.texture = Sprites.scaled("scroll", 24)
	kicker.text = "卷轴收藏家"
	_hint.text = Catalog.scroll_exchange_hint()
	back.text = "返回选择数量"
	confirm.text = "确认置换 %d 张" % _exchange_count
	var ranks := PackedStringArray()
	for card: Dictionary in _selected.values():
		ranks.append(Hand.exchange_rarity(card.kind, _rules))
	summary.text = "已选 %d / %d 张" % [n, _exchange_count]
	if not ranks.is_empty():
		summary.text += "    ·    换回 " + " + ".join(ranks)


func _sync_sale(n: int, left: int) -> void:
	var total := 0
	var rare := {}
	for card: Dictionary in _selected.values():
		total += Hand.sale_price(card, _rules)
		if Hand.needs_confirmation(card, _rules):
			var rank: String = _rules.scrolls[card.kind].rarity
			rare[rank] = rare.get(rank, 0) + 1
	emblem.texture = Art.icon("purse")
	kicker.text = "确认出售稀有卷轴" if _review else "出售卷轴"
	_hint.text = "持有 %d 金币    →    出售后 %d 金币" % [_hand.gold, _hand.gold + total]
	back.text = "返回选牌" if _review else "返回商店"
	if _review:
		var counts := PackedStringArray()
		for rank: String in _rules.rarity.order:
			if rare.has(rank):
				counts.append("%s × %d" % [rank, rare[rank]])
		summary.text = "共 %d 张，含 %s，售出后无法撤销" % [n, "、".join(counts)]
		summary.add_theme_color_override("font_color", Palette.DANGER)
		confirm.text = "确认出售  ·  +%d 金币" % total
	elif n == 0:
		summary.text = "点选要出售的卷轴，可多选"
		confirm.text = "确认出售"
	else:
		summary.text = "已选 %d 张  ·  共 %d 金币  ·  剩 %d 张" % [n, total, left]
		confirm.text = "出售 %d 张" % n


func cancel_selection() -> bool:
	if not (selling() or exchanging()) or not is_visible_in_tree():
		return false
	if not _locked:
		_back()
	return true


func _back() -> void:
	if _locked or not back.is_visible_in_tree() or _hand == null or not _hand.mine:
		return
	if _review:
		_review = false
		Palette.style_primary_button(confirm, 12)
		_sync()
		confirm.grab_focus()
	elif selling():
		clear()
		sale_closed.emit()
	elif exchanging():
		var count := _exchange_count
		clear()
		exchange_closed.emit(count)
	else:
		action_requested.emit({"type":"chooseHandDiscard", "instanceIds":_new_ids.duplicate()})


func _confirm() -> void:
	if confirm.disabled or not confirm.is_visible_in_tree() or _locked or _hand == null or not _hand.mine:
		return
	if exchanging():
		action_requested.emit({"type":"exchangeEventScrolls", "instanceIds":_selected.keys()})
		return
	if selling() and not _review:
		for id: String in _selected:
			if Hand.needs_confirmation(_selected[id], _rules):
				_review = true
				Palette.style_primary_button(confirm, 12, true)
				_preview(id)
				_sync()
				back.grab_focus()
				return
	var action := {"type":"sellScrolls" if selling() else "chooseHandDiscard", "instanceIds":_selected.keys()}
	if _review:
		action.accept = true
	action_requested.emit(action)
