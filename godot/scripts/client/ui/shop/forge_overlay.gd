extends "res://scripts/client/ui/common/phase_modal.gd"

const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Quote = preload("res://scripts/client/ui/shop/forge_quote.gd")
const Forge = preload("res://scripts/shared/rules/forge.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Stage = preload("res://scripts/client/ui/shop/forge_stage.gd")
const Fixtures = preload("res://scripts/client/ui/shop/forge_fixtures.gd")
const BACKDROP = preload("res://assets/shop/forge_workshop.png")
const PAGE_SIZE := 3

var recycle := Fixtures.Smith.new()
var speech := recycle.bubble
var wallet := Label.new()
var slots := HBoxContainer.new()
var enhance := Fixtures.Tool.new(false)
var inscribe := Fixtures.Tool.new(true)
var materials := Control.new()
var previous := Button.new()
var following := Button.new()
var preview := Label.new()
var detail := Label.new()
var balance := Label.new()
var submit := Button.new()
var leave := Button.new()
var stage := Stage.new()
var _room := Control.new()
var _beam := Palette.wood_panel(6)
var _tools := Control.new()
var _heading := Label.new()
var _line := HBoxContainer.new()
var _copy := VBoxContainer.new()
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
var _elapsed := 0.0
var presentation_rate := 1.0
var _index := 0
var _action := {}
var _revealed := false


func _ready() -> void:
	visibility_changed.connect(func() -> void: set_process(is_visible_in_tree()))
	set_process(is_visible_in_tree())
	texture_filter = TEXTURE_FILTER_NEAREST
	accessibility_name = "雪岭铁匠铺"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	column.hide()
	add_child(_room)
	_place(recycle, Rect2(40, 24, 328, 350))
	_place(stage, Rect2(192, 78, 576, 220))
	_build_slots()
	_build_preview()
	_build_footer()
	var purse := PanelContainer.new()
	purse.add_theme_stylebox_override("panel", Palette.wood_panel(10))
	_place(purse, Rect2(12, 12, 0, 0))
	var line := HBoxContainer.new()
	purse.add_child(line)
	line.add_theme_constant_override("separation", 8)
	line.add_child(Sprites.icon(Art.icon("purse")))
	wallet.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	wallet.add_theme_font_size_override("font_size", 24)
	line.add_child(wallet)
	minimize.reparent(_room, false)
	minimize.position = Vector2(780, 12)
	minimize.size = Vector2(74, 32)


func _place(control: Control, rect: Rect2) -> void:
	_room.add_child(control)
	control.position = rect.position
	control.size = rect.size


func _build_slots() -> void:
	_place(slots, Rect2(652, 80, 288, 144))
	slots.add_theme_constant_override("separation", 6)
	for key: String in Fixtures.CATEGORIES:
		var slot := Fixtures.Slot.new(key)
		slots.add_child(slot)
		slot.pressed.connect(_select.bind(key))
	_place(_tools, Rect2(188, 310, 552, 136))
	for button in [enhance, inscribe]:
		_tools.add_child(button)
		button.size = Vector2(128, 134)
		button.pressed.connect(_mode.bind(button == inscribe))
	inscribe.position.x = 424
	_place(materials, Rect2(748, 235, 200, 202))
	_material_buttons()


func _build_preview() -> void:
	_panel.add_theme_stylebox_override("panel", Palette.parchment_panel(8))
	_panel.minimum_size_changed.connect(func() -> void: _panel.size.y = 82)
	_panel.draw.connect(func() -> void: Palette.draw_scroll_rods(_panel, Rect2(Vector2.ZERO, _panel.size)))
	_place(_panel, Rect2(148, 450, 628, 82))
	_copy.alignment = BoxContainer.ALIGNMENT_CENTER
	_copy.add_theme_constant_override("separation", 1)
	_panel.add_child(_copy)
	_line.add_theme_constant_override("separation", 14)
	_copy.add_child(_line)
	_line.add_child(_heading)
	balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	balance.size_flags_horizontal = SIZE_EXPAND_FILL
	_line.add_child(balance)
	for label: Label in [_heading, balance, preview, _description, detail]:
		label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		label.add_theme_color_override("font_color", Palette.PARCHMENT_INK)
	for label: Label in [preview, _description, detail]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_copy.add_child(label)
	_heading.add_theme_color_override("font_color", Color("6a2816"))
	preview.add_theme_color_override("font_color", Color("733211"))
	_description.add_theme_constant_override("line_spacing", 0)


## 强化的短数值和装备名同排，给加工附注保留三行。铭刻的消耗和覆盖提示单列。
func _format_order(show_stats: bool) -> void:
	_description.visible = show_stats
	detail.visible = not show_stats
	var parent: Container = _line if show_stats else _copy
	if preview.get_parent() != parent:
		preview.reparent(parent, false)
		parent.move_child(preview, 1)
	preview.autowrap_mode = TextServer.AUTOWRAP_OFF if show_stats else TextServer.AUTOWRAP_WORD_SMART


func _build_footer() -> void:
	leave.text = "离开铁匠铺"
	Palette.style_wood_button(leave, 12)
	_place(leave, Rect2(12, 468, 122, 46))
	leave.pressed.connect(_exit_shop)
	Palette.style_primary_button(submit, 12)
	_place(submit, Rect2(792, 463, 156, 56))
	submit.pressed.connect(_confirm)
	for button: Button in [leave, submit]:
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND


func _material_buttons() -> void:
	for button in [previous, following]:
		Palette.style_wood_button(button, 12)
		button.position = Vector2(0 if button == previous else 104, 162)
		button.size = Vector2(96, 36)
		button.text = "上一页" if button == previous else "下一页"
		button.pressed.connect(_page.bind(-1 if button == previous else 1))
		materials.add_child(button)
	for i in PAGE_SIZE:
		var button := Button.new()
		button.position = Vector2(0, i * 54)
		button.size = Vector2(200, 48)
		button.toggle_mode = true
		button.clip_text = true
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var style := Palette.parchment_panel(8)
			if state in ["pressed", "hover_pressed"]:
				style.modulate_color = Color(0.8, 1.1, 1.6)
			elif state == "hover":
				style.modulate_color = Color(1.18, 1.16, 1.12)
			button.add_theme_stylebox_override(state, style)
		for key in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
			button.add_theme_color_override(key, Palette.PARCHMENT_INK)
		button.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		button.pressed.connect(_pick.bind(i))
		button.add_child(RarityMark.new())
		materials.add_child(button)
		_pickers.append(button)
	materials.move_child(following, -1)


func _draw() -> void:
	draw_texture_rect(BACKDROP, Rect2(Vector2.ZERO, size), false)
	for i in 12:
		var t := fmod(_elapsed * (0.31 + i * 0.021) + i * 0.37, 1.0)
		var x := 6 + i * 19 % 34 + 8 * sin(t * 7 + i) + t * t * 47
		var p := Vector2(x, 280 - t * 142).round()
		draw_rect(Rect2(p, Vector2(2, 2 + i % 3)), Color(Palette.GOLD_BRIGHT, sin(PI * t)))
	if not slots.visible:
		return
	# 两根吊带支撑挂架。背板穿过三个挂钩，顶部给菜单和倍速留出空间。
	for x in [681, 910]:
		draw_rect(Rect2(x, 0, 10, 71), Palette.INK)
		for y in range(0, 70, 12):
			draw_rect(Rect2(x + 2, y, 6, 10), Color("744c41"))
			draw_rect(Rect2(x + 2, y, 4, 2), Color("dfa366"))
	draw_style_box(_beam, Rect2(638, 60, 314, 38))


## 只有炉膛余烬使用环境时钟。锤击、计费和进化始终由演出队列驱动。
func _process(delta: float) -> void:
	var tick := floori(_elapsed * 10)
	_elapsed += delta * presentation_rate
	if tick != floori(_elapsed * 10):
		queue_redraw()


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
	balance.visible = true
	var rack := not done or not playback.is_playing()
	if slots.visible != rack:
		slots.visible = rack
		queue_redraw()
	_tools.visible = not done and _mine and not _gear.is_empty()
	_heading.text = "雪岭铁匠铺"
	_wallet(_player.gold)
	if done:
		_receipt(playback)
	else:
		_refresh()


func _sync_gear(changed: bool) -> void:
	_gear.clear()
	for item: Dictionary in _player.equipment:
		var category: String = _rules.equipment[item.kind].category
		if category in Fixtures.CATEGORIES:
			_gear[category] = item
	if changed or _selected not in _gear:
		_selected = ""
		_index = 0
		_engraving = false
		for category: String in Fixtures.CATEGORIES:
			if _gear.has(category):
				_selected = category
				break


func _wallet(gold: int) -> void:
	wallet.text = "%d 金币" % gold


func _select(key: String) -> void:
	if _locked or key not in _gear:
		return
	if _selected != key:
		_selected = key
		_index = 0
	_engraving = _engraving and key in _rules.forge.inscriptions
	_refresh()


func _mode(engraving: bool) -> void:
	if _locked:
		return
	if _engraving != engraving:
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
	inscribe.tooltip_text = ""
	enhance.tooltip_text = ""
	enhance.set_pressed_no_signal(false)
	inscribe.set_pressed_no_signal(false)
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
	for slot: Fixtures.Slot in slots.get_children():
		slot.show_item(_gear.get(slot.category, {}), _mine and slot.category == _selected, _locked)
	balance.text = ""
	var info := Catalog.equipped_info(item) if not item.is_empty() else {}
	_description.text = "" if item.is_empty() else equipment_summary(item.kind, info)
	_description.tooltip_text = info.get("description", "")
	_description.accessibility_name = _description.tooltip_text
	if not _mine:
		_format_order(false)
		_clear_offer()
		speech.text = "这炉是给另一位旅者准备的。"
		preview.text = "等待%s选择" % _player.name
		detail.text = "每次停留可强化或铭刻一件装备。"
		return
	if item.is_empty():
		_format_order(false)
		_clear_offer()
		speech.text = "可以回收旧装备。" if not recycle.disabled else Quote.DEFAULT_SPEECH
		preview.text = "还没有可锻造的装备"
		detail.text = "穿上武器、防具或鞋具再来吧。饰品无法锻造。"
		return
	var quote := Quote.new(_player, item, _engraving, _index, _rules)
	_cards = quote.cards
	_index = quote.index
	stage.show()
	stage.present(item.kind, _engraving, "", true)
	_heading.text = "%s　·　%s　·　%s" % [info.name, Fixtures.CATEGORIES[quote.category], info.rarity]
	enhance.set_pressed_no_signal(not _engraving)
	inscribe.set_pressed_no_signal(_engraving)
	enhance.disabled = _locked or not quote.can_enhance
	inscribe.disabled = _locked or not quote.can_inscribe
	enhance.tooltip_text = "强化" if quote.can_enhance else "这件装备只能铭刻"
	inscribe.tooltip_text = "铭刻 · %d 张可用" % _cards.size() if quote.can_inscribe else "鞋具无法铭刻"
	materials.visible = _engraving and not _cards.is_empty()
	if materials.visible:
		_show_materials()
	preview.text = quote.preview
	detail.text = quote.detail
	speech.text = "要回收旧装备吗？" if quote.speech == Quote.DEFAULT_SPEECH else quote.speech
	_format_order(not _engraving and quote.preview_rarity.is_empty() and quote.can_enhance)
	_action = quote.action
	if _action.is_empty():
		submit.hide()
		submit.text = ""
		submit.accessibility_description = ""
	else:
		var overwrite := _engraving and item.has("inscription")
		if _overwriting != overwrite:
			_overwriting = overwrite
			Palette.style_primary_button(submit, 12, overwrite)
		_offer(quote.caption, quote.cost)
		submit.accessibility_description = "%s · %s。%s" % [info.name, preview.text.trim_suffix("。"), balance.text]


func _show_materials() -> void:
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
	submit.text = "%s\n%d 金币" % [caption, cost]
	var left := int(_player.gold) - cost
	balance.add_theme_color_override("font_color", Color("285331") if left >= 0 else Palette.PARCHMENT_CRIMSON)
	balance.text = "加工后剩余 %d 金币" % left if left >= 0 else "还差 %d 金币" % -left


func _receipt(playback: Playback) -> void:
	_clear_offer()
	_format_order(false)
	var receipt: Dictionary = _visit.receipt
	for slot: Fixtures.Slot in slots.get_children():
		var gear: Dictionary = _gear.get(slot.category, {})
		slot.show_item(gear, gear.get("instanceId") == receipt.equipmentId, true)
	var item := {}
	for gear: Dictionary in _gear.values():
		if gear.instanceId == receipt.equipmentId:
			item = gear
			break
	if item.is_empty():
		# 加工后也可回收，保留本次加工凭据，避免再次开炉。
		stage.hide()
		speech.text = "这把火用完了，下回再来！"
		preview.text = "加工过的装备已回收"
		detail.text = "本次加工已完成，仍可回收其他装备。"
		balance.text = "已支付 %d 金币" % receipt.cost
		return
	_show_receipt_item(item, receipt)
	balance.add_theme_color_override("font_color", Color("285331"))
	balance.text = "已支付 %d 金币" % receipt.cost
	animate(playback.queue.current_event(), playback.queue.progress())


func _show_receipt_item(item: Dictionary, receipt: Dictionary) -> void:
	var info := Catalog.equipped_info(item)
	var engraved: bool = receipt.operation == "inscribe"
	stage.present(item.kind, engraved, receipt.get("evolvedFrom", ""))
	_heading.text = "加工凭据"
	if stage.evolving:
		_evolution_caption(false)
		return
	preview.text = "%s · %s" % [info.name, "铭刻完成" if engraved else "强化完成"]
	if engraved:
		detail.text = "每场开战时获得 %d 张「%s」的临时副本。" % [
			Forge.Progress.inscription_copies(item, _rules), Catalog.scroll_name(item.inscription)]
		if receipt.has("replaced"):
			detail.text += "已覆盖「%s」。" % Catalog.scroll_name(receipt.replaced)
	elif receipt.has("enhanceLevel"):
		preview.text = "%s → %s   %s" % [receipt.fromRarity, receipt.toRarity, info.name]
		detail.text = "累计%s  ·  强化 %d 次" % [Catalog.enhancement_text(info.category, receipt.enhanceLevel), receipt.enhanceLevel]
	else:
		detail.text = Catalog.enhancement_text(info.category)


func animate(event: Dictionary, progress: float) -> void:
	if not visible or not stage.visible or not _visit.has("receipt"):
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
		if not recycle.disabled:
			speech.text = "收好啦！还有旧装备要回收吗？"


func _evolution_caption(revealed: bool) -> void:
	_revealed = revealed
	var receipt: Dictionary = _visit.receipt
	if not revealed:
		preview.text = "%s · %s" % [receipt.fromRarity, _rules.equipment[receipt.evolvedFrom].name]
		detail.text = "第三次强化  ·  即将进化"
	else:
		preview.text = "%s → %s   %s" % [receipt.fromRarity, receipt.toRarity, _rules.equipment[_gear.weapon.kind].name]
		detail.text = "累计%s  ·  %s" % [Catalog.enhancement_text("weapon", receipt.enhanceLevel),
			Catalog.equipment_info(_gear.weapon.kind).description]


func _confirm() -> void:
	if submit.is_visible_in_tree() and not submit.disabled and not _action.is_empty():
		action_requested.emit(_action.duplicate())


func _exit_shop() -> void:
	if leave.is_visible_in_tree() and not leave.disabled:
		action_requested.emit({"type": "leaveForge"})
