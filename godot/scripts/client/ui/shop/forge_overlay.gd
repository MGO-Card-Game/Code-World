extends "res://scripts/client/ui/common/phase_modal.gd"

const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Forge = preload("res://scripts/shared/rules/forge.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Stage = preload("res://scripts/client/ui/shop/forge_stage.gd")
const BACKDROP = preload("res://assets/shop/forge.png")
const SMITH = preload("res://assets/shop/mountainside.png")
const CATEGORIES := {"weapon": "武器", "armor": "防具", "shoes": "鞋具"}
const PAGE_SIZE := 3

var portrait := TextureRect.new()
var speech := Label.new()
var wallet := Label.new()
var slots := HBoxContainer.new()
var enhance := Button.new()
var inscribe := Button.new()
var materials := HBoxContainer.new()
var previous := Button.new()
var following := Button.new()
var preview := Label.new()
var detail := Label.new()
var balance := Label.new()
var submit := Button.new()
var leave := Button.new()
var recycle := Button.new()
var stage := Stage.new()
var _tabs := HBoxContainer.new()
var _description := Label.new()
var _panel := PanelContainer.new()
var _pickers: Array[Button] = []
var _rules := Rules.load_rules()
var _player := {}
var _visit := {}
var _gear := {}
var _cards: Array[Dictionary] = []
var _mine := false
var _locked := false
var _selected := ""
var _engraving := false
var _index := 0
var _action := {}
var _revealed := false
var _frame := Palette.panel_style(Palette.BORDER_WARM)


class Slot extends Button:
	var item := {}
	var category: String

	func _init(key: String) -> void:
		category = key
		custom_minimum_size = Vector2(0, 104)
		size_flags_horizontal = SIZE_EXPAND_FILL
		Palette.style_tab_button(self)
		mouse_default_cursor_shape = CURSOR_POINTING_HAND

	func show_item(gear: Dictionary, selected: bool, locked: bool) -> void:
		item = gear
		disabled = gear.is_empty() or locked
		set_pressed_no_signal(selected)
		var info := {} if item.is_empty() else Catalog.equipped_info(item)
		accessibility_name = CATEGORIES[category] + " · " + ("未装备" if gear.is_empty() else info.name + " · " + info.rarity)
		tooltip_text = "" if item.is_empty() else Catalog.detail_text(info)
		queue_redraw()

	func _draw() -> void:
		draw_string(Palette.FONT, Vector2(10, 18), CATEGORIES[category], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Palette.MUTED)
		var fill := Palette.MUTED
		var label := "未装备"
		if item.is_empty():
			var ghost := Sprites.equipment_icon(category)
			draw_texture(ghost, ((size - ghost.get_size()) * 0.5).floor(), Color(Color.WHITE, 0.36))
		else:
			var info := Catalog.equipped_info(item)
			label = info.name
			fill = Palette.RARITY_LINE[info.rarity]
			draw_string(Palette.FONT, Vector2(0, 18), info.rarity, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 10, 12, fill)
			draw_texture_rect(Art.equipment_icon(item.kind), Rect2(floorf(size.x / 2) - 32, 17, 64, 64), false)
			if info.get("forged", false):
				draw_texture(Sprites.FORGED, Vector2(size.x - 22, 65))
		draw_string(Palette.FONT, Vector2(0, size.y - 11), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, fill)


func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	get_parent_control().resized.connect(queue_redraw)
	custom_minimum_size = Vector2(900, 456)
	var border := StyleBoxEmpty.new()
	border.set_content_margin_all(16)
	add_theme_stylebox_override("panel", border)
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 18)
	add_child(layout)
	_portrait(layout)
	column.reparent(layout, false)
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	title.hide()
	body_scroll.hide()
	divider.hide()
	emblem.texture = Sprites.scaled("hammer", 24)
	kicker.text = "雪岭铁匠铺"
	kicker.add_theme_font_size_override("font_size", 24)
	header.add_child(Sprites.icon(Art.icon("purse")))
	wallet.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	wallet.add_theme_font_size_override("font_size", 24)
	header.add_child(wallet)
	header.move_child(minimize, -1)
	column.add_child(slots)
	slots.add_theme_constant_override("separation", 8)
	for key: String in CATEGORIES:
		var slot := Slot.new(key)
		slots.add_child(slot)
		slot.pressed.connect(_select.bind(key))
	column.add_child(_description)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.max_lines_visible = 3
	_description.custom_minimum_size.y = 44
	_description.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(_tabs)
	_tabs.add_theme_constant_override("separation", 8)
	for button in [enhance, inscribe]:
		Palette.style_tab_button(button)
		button.custom_minimum_size.y = 32
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		_tabs.add_child(button)
		button.pressed.connect(_mode.bind(button == inscribe))
	enhance.text = "强化"
	column.add_child(stage)
	_panel.size_flags_vertical = SIZE_EXPAND_FILL
	_panel.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.FIELD_BG, Palette.BORDER_WARM, 9))
	column.add_child(_panel)
	var copy := VBoxContainer.new()
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 5)
	_panel.add_child(copy)
	copy.add_child(materials)
	_material_buttons()
	for label: Label in [preview, detail]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		copy.add_child(label)
	preview.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 6)
	column.add_child(footer)
	leave.text = "离开铁匠铺"
	Palette.style_ghost_button(leave)
	leave.custom_minimum_size = Vector2(116, 36)
	leave.pressed.connect(_exit_shop)
	footer.add_child(leave)
	recycle.text = "回收装备"
	recycle.icon = Sprites.scaled("coin", 12)
	Palette.style_ghost_button(recycle)
	recycle.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	recycle.custom_minimum_size = Vector2(96, 36)
	footer.add_child(recycle)
	balance.size_flags_horizontal = SIZE_EXPAND_FILL
	balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_child(balance)
	Palette.style_primary_button(submit, 12)
	submit.custom_minimum_size = Vector2(154, 36)
	submit.pressed.connect(_confirm)
	footer.add_child(submit)
	for button: Button in [enhance, inscribe, leave, recycle, submit]:
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND


func _portrait(parent: HBoxContainer) -> void:
	portrait.texture = SMITH
	portrait.custom_minimum_size.x = 320
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_SCALE
	parent.add_child(portrait)
	portrait.draw.connect(func() -> void:
		portrait.draw_rect(Rect2(-3, -3, 326, 430), Palette.GOLD, false, 2))
	var sign := PanelContainer.new()
	portrait.add_child(sign)
	sign.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	sign.offset_left = 10
	sign.offset_right = -10
	sign.offset_top = -80
	sign.offset_bottom = -10
	sign.add_theme_stylebox_override("panel", Palette.pixel_box(Color("170e21ef"), Palette.BORDER_WARM, 6))
	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	sign.add_child(text)
	var label := Label.new()
	label.text = "雪岭铁匠"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	text.add_child(label)
	speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.add_child(speech)


func _material_buttons() -> void:
	materials.add_theme_constant_override("separation", 5)
	for button in [previous, following]:
		Palette.style_ghost_button(button)
		button.custom_minimum_size.x = 28
		button.text = "‹" if button == previous else "›"
		button.accessibility_name = "上一页" if button == previous else "下一页"
		button.pressed.connect(_page.bind(-1 if button == previous else 1))
		materials.add_child(button)
	for i in PAGE_SIZE:
		var button := Button.new()
		Palette.style_tab_button(button)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 46
		button.clip_text = true
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.pressed.connect(_pick.bind(i))
		materials.add_child(button)
		_pickers.append(button)
	materials.move_child(following, -1)


func _draw() -> void:
	var canvas := get_parent_control().size
	var scale_factor := maxi(2, ceili(maxf(canvas.x / BACKDROP.get_width(), canvas.y / BACKDROP.get_height())))
	var extent := BACKDROP.get_size() * scale_factor
	draw_texture_rect(BACKDROP, Rect2(((size - extent) * 0.5).round(), extent), false)
	draw_rect(Rect2(-position, canvas), Color(Palette.INK, 0.42))
	draw_style_box(_frame, Rect2(Vector2.ZERO, size))


func set_game_state(state: Dictionary, viewer: String, playback: Playback, pending := false) -> void:
	if state.get("phase", {}).get("kind") != "forge":
		phase_key = []
		_player = {}
		_visit = {}
		_cards.clear()
		_gear.clear()
		_action = {}
		hide()
		return
	_visit = state.phase.forge
	_player = state.players[_visit.playerId]
	_mine = viewer == _visit.playerId
	var done := _visit.has("receipt")
	var key := ["forge", state.turn, _visit.tileIndex, _visit.playerId, viewer, done]
	var changed := key != phase_key
	phase_key = key
	# 行动者开双倍速时，旁观者可能还在走格。等本机播到扣款再显示收据。
	var waiting := done and playback.queue.pending_events().any(func(e: Dictionary) -> bool: return e.get("reason") == "forge")
	var selling: bool = playback.is_playing() and state.get("lastEvents", []).any(func(e): return e.get("reason") == "equipmentSale")
	visible = playback.lingering_battle.is_empty() and not waiting and not selling and (done or not playback.is_playing())
	_locked = pending or playback.is_playing() or not _mine
	leave.visible = _mine
	leave.disabled = _locked
	recycle.visible = _mine
	recycle.disabled = _locked or _player.equipment.is_empty()
	recycle.tooltip_text = "回收基价提高 %d%%，不占用加工次数" % _rules.economy.equipmentResale.forgePremiumPercent if not _player.equipment.is_empty() else "暂无可回收的装备"
	minimize.disabled = pending or (done and playback.is_playing())
	_gear.clear()
	for item: Dictionary in _player.equipment:
		var category: String = _rules.equipment[item.kind].category
		if category in CATEGORIES:
			_gear[category] = item
	if changed or _selected not in _gear:
		_selected = ""
		_index = 0
		_engraving = false
		for category: String in CATEGORIES:
			if _gear.has(category):
				_selected = category
				break
	stage.visible = done
	_panel.modulate.a = 1.0
	_panel.custom_minimum_size.y = 100 if done else 0
	_panel.size_flags_vertical = SIZE_FILL if done else SIZE_EXPAND_FILL
	balance.visible = true
	slots.visible = not done
	_tabs.visible = not done and _mine and not _gear.is_empty()
	_description.visible = not done and not _gear.is_empty()
	_wallet(_player.gold)
	if done:
		_receipt(playback)
	else:
		_refresh()


func _wallet(gold: int) -> void:
	wallet.text = "%d 金币" % gold


func _select(key: String) -> void:
	if _locked or key not in _gear:
		return
	_selected = key
	_index = 0
	_engraving = _engraving and key in _rules.forge.inscriptions
	_refresh()


func _mode(engraving: bool) -> void:
	if _locked:
		return
	_engraving = engraving
	_index = 0
	_refresh()


func _page(step: int) -> void:
	if not _locked:
		_index = clampi((_index / PAGE_SIZE + step) * PAGE_SIZE, 0, _cards.size() - 1)
		_refresh()


func _pick(offset: int) -> void:
	if not _locked:
		_index = (_index / PAGE_SIZE) * PAGE_SIZE + offset
		_refresh()


func _refresh() -> void:
	_action = {}
	_cards.clear()
	var item: Dictionary = _gear.get(_selected, {})
	for slot: Slot in slots.get_children():
		slot.show_item(_gear.get(slot.category, {}), slot.category == _selected, _locked)
	materials.hide()
	submit.hide()
	balance.text = ""
	preview.add_theme_font_size_override("font_size", 12)
	preview.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	speech.text = "每次到店只开一炉，想好再下锤。"
	_description.text = "" if item.is_empty() else Catalog.equipped_info(item).description.replace("\n", "  ")
	_description.tooltip_text = _description.text
	if not _mine:
		speech.text = "这炉是给另一位旅者准备的。"
		preview.text = "等待%s选择" % _player.name
		detail.text = "每次停留可强化或铭刻一件装备。"
		return
	if item.is_empty():
		preview.text = "还没有可锻造的装备"
		detail.text = "穿上武器、防具或鞋具再来吧。饰品无法锻造。"
		return
	for card: Dictionary in _player.scrolls:
		if Forge.inscription_price(item, card, _rules) > 0:
			_cards.append(card)
	enhance.set_pressed_no_signal(not _engraving)
	inscribe.set_pressed_no_signal(_engraving)
	enhance.disabled = _locked or not _rules.equipment[item.kind].get("canEnhance", true)
	inscribe.disabled = _locked or _selected not in _rules.forge.inscriptions
	inscribe.text = "铭刻 · %d 张可用" % _cards.size() if _selected in _rules.forge.inscriptions else "鞋具无法铭刻"
	_action = {"type": "forgeEquipment", "equipmentId": item.instanceId}
	if not _engraving:
		_preview_enhancement(item)
		return
	if _cards.is_empty():
		preview.text = "没有可用的%s卷轴" % ("攻击" if _selected == "weapon" else "防守")
		detail.text = "需要一张 N 或 R 级常规卷轴。已铭刻的同名卷轴不能重复使用。"
		return
	_index = clampi(_index, 0, _cards.size() - 1)
	_show_materials(item)
	var card := _cards[_index]
	var info := Catalog.scroll_info(card.kind)
	var old: String = Catalog.scroll_name(item.inscription) if item.has("inscription") else "空槽"
	preview.text = "%s → %s    消耗 1 张，每场开战时获得 %d 张临时副本。" % [
		old, info.name, Forge.Progress.inscription_copies(item, _rules)]
	detail.text = info.description
	var rarity := Forge.Progress.rarity(item, _rules)
	var cost := Forge.inscription_price(item, card, _rules)
	var base: int = _rules.forge.inscriptionBasePrices[info.rarity]
	speech.text = "%s 级卷轴 %d 金币，" % [info.rarity, base]
	speech.text += "%s 级装备加收 %d 金币。" % [rarity, cost - base] if cost > base else "%s 级装备不加价。" % rarity
	for worn: Dictionary in _player.equipment:
		var blocked: Array = _rules.equipment[worn.kind].get("effects", {}).get("blockedScrollTimings", [])
		if _rules.scrolls[card.kind].timings[0] in blocked:
			speech.text = "穿着%s时，这张卷轴用不了。" % Catalog.equipment_info(worn.kind).name
			break
	_action.operation = "inscribe"
	_action.scrollId = card.instanceId
	_offer("确认覆盖" if item.has("inscription") else "确认铭刻", cost)


func _preview_enhancement(item: Dictionary) -> void:
	var offer := Forge.enhancement_offer(item, _rules)
	var info: Dictionary = _rules.equipment[item.kind]
	preview.add_theme_font_size_override("font_size", 24)
	preview.text = Catalog.enhancement_text(_selected)
	if offer.is_empty():
		if not info.get("canEnhance", true):
			preview.text = "%s · 不可强化" % info.name
			detail.text = "此武器只能铭刻。可选择一张 N 或 R 级攻击卷轴。"
		elif info.has("evolvedFrom"):
			preview.text = "%s · 已满级" % info.name
			detail.text = "已完成进化，仍可铭刻 N 或 R 级卷轴。"
		else:
			detail.text = "此装备已强化，无法重复强化。"
		return
	_action.operation = "enhance"
	var evolves: bool = offer.item.kind != item.kind
	if info.has("evolvesTo"):
		var next: Dictionary = _rules.equipment[offer.item.kind]
		var bonus := Catalog.enhancement_text(_selected, offer.item.enhanceLevel)
		preview.text = "%s → %s   %s" % [offer.fromRarity, offer.toRarity, next.name]
		preview.add_theme_color_override("font_color", Palette.RARITY_LINE[offer.toRarity])
		if evolves:
			speech.text = "最后一锤，唤醒刀中之鬼。"
			detail.text = "进化后累计%s，普通攻击时对方防御总值减半，向下取整。保留铭刻。" % bonus
		else:
			detail.text = "第 %d 次强化后累计%s。第三次强化时进化为里·鬼切。" % [offer.item.enhanceLevel, bonus]
	else:
		detail.text = "此装备只可强化一次。强化随装备保留，与铭刻共存。"
	_offer("确认进化" if evolves else "确认强化", offer.cost)


func _show_materials(item: Dictionary) -> void:
	materials.show()
	var start := _index / PAGE_SIZE * PAGE_SIZE
	previous.visible = _cards.size() > PAGE_SIZE
	following.visible = previous.visible
	previous.disabled = _locked or start == 0
	following.disabled = _locked or start + PAGE_SIZE >= _cards.size()
	for i in PAGE_SIZE:
		var button := _pickers[i]
		button.visible = start + i < _cards.size()
		if not button.visible:
			continue
		var card := _cards[start + i]
		var info := Catalog.scroll_info(card.kind)
		button.text = "%s\n%s · %d 金币" % [info.name, info.rarity, Forge.inscription_price(item, card, _rules)]
		button.icon = Sprites.scroll_thumbnail(card.kind)
		button.tooltip_text = Catalog.detail_text(info)
		button.disabled = _locked
		button.set_pressed_no_signal(start + i == _index)


func _offer(caption: String, cost: int) -> void:
	submit.visible = true
	submit.disabled = _locked or cost > _player.gold
	submit.text = "%s   %d 金币" % [caption, cost]
	var left := int(_player.gold) - cost
	balance.add_theme_color_override("font_color", Palette.HEALING if left >= 0 else Palette.DANGER)
	balance.text = "加工后剩余 %d 金币" % left if left >= 0 else "还差 %d 金币" % -left


func _receipt(playback: Playback) -> void:
	submit.hide()
	materials.hide()
	var receipt: Dictionary = _visit.receipt
	if not _gear.values().any(func(gear): return gear.instanceId == receipt.equipmentId):
		# 加工后也可回收，保留本次加工凭据，避免再次开炉。
		stage.hide()
		_panel.size_flags_vertical = SIZE_EXPAND_FILL
		speech.text = "这把火用完了，下回再来！"
		preview.text = "加工过的装备已回收"
		detail.text = "本次加工已完成，仍可回收其他装备。"
		balance.text = "已支付 %d 金币" % receipt.cost
		return
	for item: Dictionary in _gear.values():
		if item.instanceId == receipt.equipmentId:
			var info := Catalog.equipped_info(item)
			var engraved: bool = receipt.operation == "inscribe"
			stage.present(item.kind, engraved, receipt.get("evolvedFrom", ""))
			preview.add_theme_font_size_override("font_size", 24)
			if stage.evolving:
				_evolution_caption(false)
				break
			preview.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
			preview.text = "%s · %s" % [info.name, "铭刻完成" if engraved else "强化完成"]
			if engraved:
				detail.text = "每场开战时获得 %d 张本场限定的「%s」。" % [
					Forge.Progress.inscription_copies(item, _rules), Catalog.scroll_name(item.inscription)]
				if receipt.has("replaced"):
					detail.text += "已覆盖「%s」。" % Catalog.scroll_name(receipt.replaced)
			elif receipt.has("enhanceLevel"):
				preview.text = "%s → %s   %s" % [receipt.fromRarity, receipt.toRarity, info.name]
				preview.add_theme_color_override("font_color", Palette.RARITY_LINE[info.rarity])
				detail.text = "累计%s  ·  强化 %d 次" % [Catalog.enhancement_text(info.category, receipt.enhanceLevel), receipt.enhanceLevel]
			else:
				detail.text = Catalog.enhancement_text(info.category)
			break
	balance.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	balance.text = "已支付 %d 金币" % receipt.cost
	animate(playback.queue.current_event(), playback.queue.progress())


func animate(event: Dictionary, progress: float) -> void:
	if not visible or not stage.visible:
		return
	var forging: bool = event.get("reason") == "forge" and event.get("type") == "goldChanged"
	stage.animate(progress if forging else 1.0)
	# 留出固定的收据位置，落锤后淡入，避免铁砧随布局跳动。
	if stage.evolving:
		if _revealed != (stage.progress >= 0.60):
			_evolution_caption(not _revealed)
		_panel.modulate.a = smoothstep(0.60, 0.76, stage.progress) if _revealed else 1.0 - smoothstep(0.52, 0.60, stage.progress)
	else:
		_panel.modulate.a = smoothstep(0.48, 0.68, stage.progress)
	balance.visible = stage.progress >= Playback.Visual.FORGE_STRIKE_AT
	if not balance.visible:
		_wallet(event.from)
		speech.text = "看好了，要落锤了！"
	else:
		_wallet(_player.gold)
		speech.text = "趁热收好，下回再来！" if stage.progress >= 0.68 else "火候正好！"
		if stage.evolving:
			speech.text = "里·鬼切，出鞘！" if stage.progress >= 0.68 else "听，是刀鸣！"


func _evolution_caption(revealed: bool) -> void:
	_revealed = revealed
	var receipt: Dictionary = _visit.receipt
	if not revealed:
		preview.add_theme_color_override("font_color", Palette.RARITY_LINE[receipt.fromRarity])
		preview.text = "%s · %s" % [receipt.fromRarity, _rules.equipment[receipt.evolvedFrom].name]
		detail.text = "第三次强化  ·  即将进化"
	else:
		preview.add_theme_color_override("font_color", Palette.RARITY_LINE[receipt.toRarity])
		preview.text = "%s → %s   %s" % [receipt.fromRarity, receipt.toRarity, _rules.equipment[_gear.weapon.kind].name]
		detail.text = "累计%s  ·  普通攻击时对方防御总值减半，向下取整" % Catalog.enhancement_text("weapon", receipt.enhanceLevel)


func _confirm() -> void:
	if submit.is_visible_in_tree() and not submit.disabled and not _action.is_empty():
		action_requested.emit(_action.duplicate())


func _exit_shop() -> void:
	if leave.is_visible_in_tree() and not leave.disabled:
		action_requested.emit({"type": "leaveForge"})
