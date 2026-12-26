extends "res://scripts/client/ui/common/phase_modal.gd"

const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Quote = preload("res://scripts/client/ui/shop/forge_quote.gd")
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
var _overwriting := false
var _index := 0
var _action := {}
var _revealed := false
var _frame := Palette.panel_style(Palette.BORDER_WARM)


class Slot extends Button:
	const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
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
		tooltip_text = "" if item.is_empty() else Modal.item_tooltip(info)
		accessibility_description = tooltip_text
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		if item.is_empty():
			draw_style_box(Palette.socket_box(0), rect)
			draw_string(Palette.FONT, Vector2(10, 18), CATEGORIES[category], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Palette.MUTED)
			var ghost := Sprites.equipment_icon(category)
			draw_texture(ghost, ((size - ghost.get_size()) * 0.5).floor(), Color(Color.WHITE, 0.32))
			draw_string(Palette.FONT, Vector2(0, size.y - 11), "未装备", HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Palette.MUTED)
			return
		var info := Catalog.equipped_info(item)
		var fill: Color = Palette.RARITY_LINE[info.rarity]
		var ground: Color = Palette.RARITY_GROUND.get(info.rarity, Palette.WOOD_INSET)
		draw_rect(rect.grow(-3), Palette.WOOD_INSET.lerp(ground, 0.24 if not button_pressed else 0.36))
		draw_rect(Rect2(4, 4, size.x - 8, 2), Color(fill, 0.3))
		draw_string(Palette.FONT, Vector2(10, 18), CATEGORIES[category], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Palette.MUTED)
		RarityMark.draw_top(self, info.rarity)
		draw_texture_rect(Art.equipment_icon(item.kind), Rect2(floorf(size.x / 2) - 32, 17, 64, 64), false)
		if info.get("forged", false):
			draw_texture(Sprites.FORGED, Vector2(size.x - 22, 65))
		draw_string(Palette.FONT, Vector2(0, size.y - 11), info.name, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, fill)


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
	_build_slots()
	_build_preview()
	_build_footer()


func _build_slots() -> void:
	column.add_child(slots)
	slots.add_theme_constant_override("separation", 8)
	for key: String in CATEGORIES:
		var slot := Slot.new(key)
		slots.add_child(slot)
		slot.pressed.connect(_select.bind(key))
	column.add_child(_description)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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


func _build_preview() -> void:
	column.add_child(stage)
	_panel.size_flags_vertical = SIZE_EXPAND_FILL
	_panel.add_theme_stylebox_override("panel", Palette.inset_panel(9))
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


func _build_footer() -> void:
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
	sign.add_theme_stylebox_override("panel", Palette.pixel_box(Color(Palette.WOOD_INSET, 0.94), Palette.BORDER_WARM, 6))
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
		button.add_child(RarityMark.new())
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
		_clear_offer()
		_gear.clear()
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
	_sync_gear(changed)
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


func _sync_gear(changed: bool) -> void:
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
		_pickers[_index % PAGE_SIZE].grab_focus()


func _pick(offset: int) -> void:
	if not _locked:
		_index = (_index / PAGE_SIZE) * PAGE_SIZE + offset
		_refresh()


func _clear_offer() -> void:
	_action = {}
	_cards.clear()
	submit.hide()
	submit.text = ""
	submit.accessibility_description = ""
	inscribe.text = ""
	materials.hide()
	for picker: Button in _pickers:
		_clear_picker(picker)


func _clear_picker(picker: Button) -> void:
	picker.text = ""
	picker.get_node("Rarity").present("")
	picker.accessibility_name = ""
	picker.tooltip_text = ""
	picker.accessibility_description = ""
	picker.icon = null
	picker.set_pressed_no_signal(false)


func _refresh() -> void:
	var item: Dictionary = _gear.get(_selected, {})
	for slot: Slot in slots.get_children():
		slot.show_item(_gear.get(slot.category, {}), slot.category == _selected, _locked)
	balance.text = ""
	preview.add_theme_font_size_override("font_size", 12)
	preview.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	var info := Catalog.equipped_info(item) if not item.is_empty() else {}
	_description.text = "" if item.is_empty() else equipment_summary(item.kind, info)
	_description.tooltip_text = info.get("description", "")
	_description.accessibility_name = _description.tooltip_text
	if not _mine:
		_clear_offer()
		speech.text = "这炉是给另一位旅者准备的。"
		preview.text = "等待%s选择" % _player.name
		detail.text = "每次停留可强化或铭刻一件装备。"
		return
	if item.is_empty():
		_clear_offer()
		speech.text = Quote.DEFAULT_SPEECH
		preview.text = "还没有可锻造的装备"
		detail.text = "穿上武器、防具或鞋具再来吧。饰品无法锻造。"
		return
	materials.hide()
	submit.hide()
	submit.accessibility_description = ""
	var quote := Quote.new(_player, item, _engraving, _index, _rules)
	_cards = quote.cards
	_index = quote.index
	enhance.set_pressed_no_signal(not _engraving)
	inscribe.set_pressed_no_signal(_engraving)
	enhance.disabled = _locked or not quote.can_enhance
	inscribe.disabled = _locked or not quote.can_inscribe
	inscribe.text = "铭刻 · %d 张可用" % _cards.size() if quote.can_inscribe else "鞋具无法铭刻"
	if not _engraving:
		preview.add_theme_font_size_override("font_size", 24)
	elif not _cards.is_empty():
		_show_materials()
	preview.text = quote.preview
	detail.text = quote.detail
	speech.text = quote.speech
	if not quote.preview_rarity.is_empty():
		preview.add_theme_color_override("font_color", Palette.RARITY_LINE[quote.preview_rarity])
	_action = quote.action
	if not _action.is_empty():
		var overwrite := _engraving and item.has("inscription")
		if _overwriting != overwrite:
			_overwriting = overwrite
			Palette.style_primary_button(submit, 12, overwrite)
		_offer(quote.caption, quote.cost)
		submit.accessibility_description = "%s · %s。%s" % [info.name, preview.text.trim_suffix("。"), balance.text]


func _show_materials() -> void:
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
			_clear_picker(button)
			continue
		var card := _cards[start + i]
		var info := Catalog.scroll_info(card.kind)
		var mark := button.get_node("Rarity") as RarityMark
		mark.present(info.rarity, true)
		mark.set_anchors_and_offsets_preset(PRESET_CENTER_TOP, PRESET_MODE_KEEP_SIZE)
		button.text = "%s\n%d 金币" % [info.name, card.price]
		button.accessibility_name = "%s · %s · %d 金币" % [info.name, info.rarity, card.price]
		button.icon = Sprites.scroll_thumbnail(card.kind)
		button.tooltip_text = item_tooltip(info)
		button.accessibility_description = button.tooltip_text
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
	_clear_offer()
	var receipt: Dictionary = _visit.receipt
	var item := {}
	for gear: Dictionary in _gear.values():
		if gear.instanceId == receipt.equipmentId:
			item = gear
			break
	if item.is_empty():
		# 加工后也可回收，保留本次加工凭据，避免再次开炉。
		stage.hide()
		_panel.size_flags_vertical = SIZE_EXPAND_FILL
		speech.text = "这把火用完了，下回再来！"
		preview.text = "加工过的装备已回收"
		detail.text = "本次加工已完成，仍可回收其他装备。"
		balance.text = "已支付 %d 金币" % receipt.cost
		return
	_show_receipt_item(item, receipt)
	balance.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	balance.text = "已支付 %d 金币" % receipt.cost
	animate(playback.queue.current_event(), playback.queue.progress())


func _show_receipt_item(item: Dictionary, receipt: Dictionary) -> void:
	var info := Catalog.equipped_info(item)
	var engraved: bool = receipt.operation == "inscribe"
	stage.present(item.kind, engraved, receipt.get("evolvedFrom", ""))
	preview.add_theme_font_size_override("font_size", 24)
	if stage.evolving:
		_evolution_caption(false)
		return
	preview.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	preview.text = "%s · %s" % [info.name, "铭刻完成" if engraved else "强化完成"]
	if engraved:
		detail.text = "每场开战时获得 %d 张「%s」的临时副本。" % [
			Forge.Progress.inscription_copies(item, _rules), Catalog.scroll_name(item.inscription)]
		if receipt.has("replaced"):
			detail.text += "已覆盖「%s」。" % Catalog.scroll_name(receipt.replaced)
	elif receipt.has("enhanceLevel"):
		preview.text = "%s → %s   %s" % [receipt.fromRarity, receipt.toRarity, info.name]
		preview.add_theme_color_override("font_color", Palette.RARITY_LINE[info.rarity])
		detail.text = "累计%s  ·  强化 %d 次" % [Catalog.enhancement_text(info.category, receipt.enhanceLevel), receipt.enhanceLevel]
	else:
		detail.text = Catalog.enhancement_text(info.category)


func animate(event: Dictionary, progress: float) -> void:
	if not visible or not stage.visible:
		return
	var forging: bool = event.get("reason") == "forge" and event.get("type") == "goldChanged"
	stage.animate(progress if forging else 1.0)
	# 留出固定的收据位置，落锤后淡入，避免铁砧随布局跳动。
	if stage.evolving:
		var at := Playback.Visual.EVOLUTION_AT
		if _revealed != (stage.progress >= at):
			_evolution_caption(not _revealed)
		_panel.modulate.a = smoothstep(at, 0.76, stage.progress) if _revealed else 1.0 - smoothstep(0.52, at, stage.progress)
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
		detail.text = "累计%s  ·  %s" % [Catalog.enhancement_text("weapon", receipt.enhanceLevel),
			Catalog.equipment_info(_gear.weapon.kind).description]


func _confirm() -> void:
	if submit.is_visible_in_tree() and not submit.disabled and not _action.is_empty():
		action_requested.emit(_action.duplicate())


func _exit_shop() -> void:
	if leave.is_visible_in_tree() and not leave.disabled:
		action_requested.emit({"type": "leaveForge"})
