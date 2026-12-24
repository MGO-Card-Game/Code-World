class_name MapEventOverlay
extends "res://scripts/client/ui/common/reward_modal.gd"

signal exchange_requested(count: int)

const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Router = preload("res://scripts/client/ui/overlays/phase_overlay_router.gd")
const Art = preload("res://scripts/client/ui/map_event/map_event_art.gd")
const Results = preload("res://scripts/client/ui/map_event/map_event_results.gd")
const RulesData = preload("res://scripts/shared/data/rules_data.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Checks = preload("res://scripts/shared/rules/event_checks.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")
const CHECK_ICONS := {"attack": "sword", "defense": "shield", "normal": "d6"}
const LAKE_OPTIONS := {"gold": "金色武器", "silver": "银色武器", "honest": "都不是"}
const CATEGORIES := {"recovery": "休整", "hazard": "险情", "reward": "机遇", "boon": "际遇", "casino": "赌局"}
const CONTINUE_LABELS := {
	"casino": "走进赌场", "equipmentChoice": "处理装备", "mapEventScrollChoice": "选择卷轴",
	"mapEventEquipmentChoice": "决定是否交易", "mapEventTravelChoice": "决定是否启程",
	"mapEventHarmonyChoice": "选择调和方向", "resolveTile": "追踪精英",
}

var art := Art.new()
var results := Results.new()
var refuse := ActionList.new()
var exchange_amounts := HBoxContainer.new()
var _story := VBoxContainer.new()
var _layout := ""
var _event_items: Array = []
var _changes: Array = []
var _received_events := false
var _arrival: Tween
var _preview := {}
var _ordinary_text := ""


## Button 保留原生文本供读屏和键盘操作，子标签分别给动作、收益与代价着色。
class OptionText extends VBoxContainer:
	var verb := Label.new()
	var benefit := Label.new()
	var cost := Label.new()
	var requirement: Label

	func _init(button: Button, with_check := false) -> void:
		name = "Caption"
		alignment = BoxContainer.ALIGNMENT_CENTER
		button.custom_minimum_size.y = 66 if with_check else 46
		button.add_theme_stylebox_override("pressed", Palette.pixel_box(Palette.PANEL_RAISED, Palette.GOLD, 7))
		for setting in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color", "font_disabled_color"]:
			button.add_theme_color_override(setting, Color.TRANSPARENT)
		mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		button.add_child(self)
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		offset_left = 44
		offset_right = -14
		verb.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
		verb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		verb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		benefit.custom_minimum_size.x = 90
		cost.custom_minimum_size.x = 86
		cost.add_theme_color_override("font_color", Palette.DANGER)
		var row := HBoxContainer.new()
		add_child(row)
		row.add_child(verb)
		if with_check:
			requirement = Label.new()
			requirement.add_theme_color_override("font_color", Palette.GOLD)
			row.add_child(requirement)
			row = HBoxContainer.new()
			add_child(row)
			benefit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(benefit)
		row.add_child(cost)

	func show_option(label: String, positive: String, negative: String, disabled: bool) -> void:
		verb.text = label
		verb.add_theme_color_override("font_color", Palette.MUTED if disabled else Palette.TEXT)
		benefit.visible = not positive.is_empty()
		benefit.text = positive
		benefit.add_theme_color_override("font_color", Palette.MUTED if disabled else Palette.HEALING)
		cost.text = negative


func _ready() -> void:
	super._ready()
	_decision_frame = Art.panel_style()
	grow_vertical = Control.GROW_DIRECTION_BOTH
	_story.add_theme_constant_override("separation", 10)
	_story.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_story)
	column.move_child(_story, 3)
	details.reparent(_story, false)
	_story.add_child(results)
	_story.add_child(exchange_amounts)
	exchange_amounts.hide()
	exchange_amounts.add_theme_constant_override("separation", 8)
	column.add_child(refuse)
	refuse.chosen.connect(action_requested.emit)
	kicker.draw.connect(_draw_rule)
	body_scroll.get_v_scroll_bar().value_changed.connect(_on_list_scroll)
	options.add_theme_constant_override("v_separation", 6)
	minimize.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _draw() -> void:
	art.draw(self, _reward_layout)


func _draw_rule() -> void:
	if not _reward_layout:
		art.draw_rule(kicker)


func set_presentation_rate(rate: float) -> void:
	super.set_presentation_rate(rate)
	if _arrival != null and _arrival.is_valid():
		_arrival.set_speed_scale(rate)


func can_finish_playback(playing: bool) -> bool:
	return is_visible_in_tree() and (playing or (_arrival != null and _arrival.is_running()) or loot.is_revealing())


func finish_reveal() -> void:
	if _arrival != null:
		_arrival.kill()
		_arrival = null
	modulate.a = 1.0
	loot.finish_reveal()


func _enter(event_id: String, category: String) -> void:
	if art.id == event_id:
		return
	art.set_event(event_id, category)
	emblem.texture = art.icon
	kicker.add_theme_color_override("font_color", Palette.GOLD if _reward_layout else art.color)
	queue_redraw()
	modulate.a = 0.0
	_arrival = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_arrival.set_speed_scale(loot.presentation_rate)
	_arrival.tween_property(self, "modulate:a", 1.0, 0.20)


## 一般选项固定在正文下方，只有候选物品才放入滚动区。领奖仍由共用弹层布局。
func _arrange(mode: String) -> void:
	if _layout == mode:
		return
	_layout = mode
	var receipt := mode == "receipt"
	var listing := mode == "list"
	_set_reward_layout(receipt)
	_story.visible = not receipt
	body_scroll.visible = receipt or listing
	column.add_theme_constant_override("separation", 7 if receipt else 10)
	if receipt:
		title.reparent(column, false)
		column.move_child(title, 2)
		return
	add_theme_stylebox_override("panel", _decision_frame)
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -Art.PANEL_SIZE.x / 2
	offset_right = Art.PANEL_SIZE.x / 2
	offset_top = -Art.PANEL_SIZE.y / 2
	offset_bottom = Art.PANEL_SIZE.y / 2
	divider.hide()
	_story.size_flags_vertical = Control.SIZE_FILL if listing else Control.SIZE_EXPAND_FILL
	if title.get_parent() != _story:
		title.reparent(_story, false)
		_story.move_child(title, 0)
	title.add_theme_font_size_override("font_size", 36)
	if waiting.get_parent() != column:
		waiting.reparent(column, false)
	var parent := body if listing else column
	if options.get_parent() != parent:
		options.reparent(parent, false)


func _change_phase(key: Array) -> void:
	# 通知与紧接着的选择共用插画。换席、换局或离开本次事件时清空所有私有内容。
	var continuing: bool = not key.is_empty() and not phase_key.is_empty() and phase_key[0] == "mapEventNotice" \
		and key[0] != "mapEventNotice" and key.slice(1, 5) == phase_key.slice(1, 5)
	if not continuing:
		finish_reveal()
		art.clear()
		emblem.texture = null
	_event_items = []
	_changes = []
	_received_events = false
	results.clear()
	exchange_amounts.hide()
	refuse.keep_order([])
	refuse.hide()
	_preview.clear()
	_ordinary_text = ""
	_set_phase_key(key)


func set_game_state(state: Dictionary, viewer: String, playback: Playback, router: Router, pending := false) -> void:
	var phase: Dictionary = state.get("phase", {})
	var kind: String = phase.get("kind", "")
	var key := []
	var decision: Dictionary
	var ready_to_show := not playback.is_playing()
	match kind:
		"mapEventNotice":
			decision = phase.notice
			var screen := "coinRainRoll" if decision.get("rollPending", false) else kind
			if decision.get("checkPending", false):
				screen = "mapEventCheck"
			elif decision.get("exchangePending", false):
				screen = "scrollCollector"
			elif decision.has("lakeWeaponId"):
				screen = "lakeGoddess"
			key = [screen, state.turn, viewer, decision.playerId, decision.kind, decision.get("revealAfterEventId")]
			ready_to_show = router.presentation_ready(decision.get("revealAfterEventId"))
		"mapEventScrollChoice", "mapEventEquipmentChoice", "mapEventTravelChoice", "mapEventHarmonyChoice":
			decision = phase.choice
			key = [kind, state.turn, viewer, decision.playerId, decision.eventKind, decision.effectIndex,
				decision.get("targetTileIndex")]
	if key != phase_key:
		_change_phase(key)
	if key.is_empty():
		hide()
		return
	var mine: bool = decision.playerId == viewer
	var event := Catalog.map_event_info(key[4])
	if key[0] == "mapEventNotice":
		if _event_items.is_empty() and event.category == "reward":
			_event_items = _collect_rewards(decision, state, viewer)
		if not _received_events:
			var events: Array = state.get("lastEvents", [])
			_received_events = not events.is_empty() and events.back().id > decision.get("revealAfterEventId", 0)
			_changes = Results.changes(decision, events)
	visible = ready_to_show and playback.lingering_battle.is_empty() and not playback.waiting_for_landing()
	if not visible:
		return
	var player: Dictionary = state.players[decision.playerId]
	var listing := mine and kind in ["mapEventScrollChoice", "mapEventEquipmentChoice"]
	_arrange("receipt" if not _event_items.is_empty() else ("list" if listing else "story"))
	_enter(key[4], event.category)
	waiting.visible = not mine
	options.visible = mine
	options.locked = playback.is_playing() or pending
	refuse.locked = options.locked
	waiting.text = "等待%s确认……" % player.name
	if _reward_layout:
		_show_receipt(decision, event, mine, player.name, state.phase.get("handPending", false))
		return
	kicker.text = CATEGORIES[event.category]
	title.text = event.name
	match key[0]:
		"lakeGoddess":
			_show_lake(player, decision.lakeWeaponId, event.description, mine)
		"scrollCollector":
			_show_collector(player, event.description, mine)
		"mapEventCheck":
			_show_checks(decision.kind, event.description, player, mine)
		"coinRainRoll":
			details.text = event.description
			waiting.text = "等待%s掷骰……" % player.name
			if mine:
				var first := not options.buttons.has("roll")
				options.set_action("roll", "掷骰接金币", {"type": "rollCoinRain"}, false, Sprites.scaled("d6", 36), true)
				if first:
					Palette.style_primary_button(options.buttons.roll)
					options.buttons.roll.custom_minimum_size.y = 54
		"mapEventNotice":
			var playing_id := int(playback.queue.current_event().get("id", 0))
			if decision.has("lakeResult"):
				_show_lake_result(decision)
			elif decision.has("check"):
				_show_check_result(decision)
			else:
				details.text = results.describe(decision, event, player, mine, _changes, playing_id, _received_events)
			if mine:
				var label: String = CONTINUE_LABELS.get(decision.get("resume", {}).get("kind", ""), "继续前行")
				if state.phase.get("handPending", false):
					label = "整理手牌"
				if options.locked:
					label = "正在确认……" if pending else "事件结算中……"
				_claim("acknowledgeMapEvent", label, "ack")
				options.buttons.ack.custom_minimum_size.y = 44
		"mapEventScrollChoice", "mapEventEquipmentChoice":
			_show_cards(kind == "mapEventScrollChoice", player, decision, mine)
		"mapEventTravelChoice":
			_show_travel(player, decision, state.map.tiles[int(decision.targetTileIndex)].label, mine)
		"mapEventHarmonyChoice":
			_show_harmony(player, decision.amount, mine)
	for button: Button in options.buttons.values():
		button.mouse_default_cursor_shape = Control.CURSOR_ARROW if button.disabled else Control.CURSOR_POINTING_HAND


func _show_lake(player: Dictionary, weapon_id: String, story: String, mine: bool) -> void:
	var weapon_name := "武器"
	for item: Dictionary in player.equipment:
		if item.instanceId == weapon_id:
			weapon_name = Catalog.equipment_info(item.kind).name
			break
	details.text = story % weapon_name
	waiting.text = "等待%s回答女神……" % player.name
	if not mine:
		return
	for option: String in LAKE_OPTIONS:
		options.set_action(option, LAKE_OPTIONS[option], {"type":"chooseLakeGoddess", "option":option})
		var button := options.buttons[option]
		button.custom_minimum_size.y = 46
		button.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)


func _show_lake_result(notice: Dictionary) -> void:
	var result: Dictionary = notice.lakeResult
	var weapon: String = Catalog.equipment_info(result.weaponKind).name
	var event: Dictionary = RulesData.load_rules().events.lakeGoddess
	kicker.text = "湖畔的回答 · " + LAKE_OPTIONS[result.option]
	details.text = notice.lines[0].text
	var rows := []
	match result.option:
		"gold":
			rows.append(Results.row("sword", "失去「%s」" % weapon, Palette.DANGER))
			rows.append(Results.row("coin", "金币", Palette.HEALING, "%d → %d" % [
				result.goldBefore, result.goldBefore + result.gold], "+%d" % result.gold))
		"silver":
			rows.append(Results.row("sword", "取回「%s」" % weapon, Palette.TEXT))
			rows.append(Results.row("star", "武器攻击", Palette.HEALING,
				"女神加成累计 +%d" % result.bonus, "+%d" % event.weaponAttack))
		"honest":
			rows.append(Results.row("sword", "取回「%s」" % weapon, Palette.TEXT))
			rows.append(Results.row("heart", "生命上限", Palette.HEALING, "%d / %d → %d / %d" % [result.hpBefore,
				result.maxHpBefore, result.hpAfter, result.maxHpBefore + event.maxHp], "+%d" % event.maxHp))
	results.present(rows)


func _show_collector(player: Dictionary, story: String, mine: bool) -> void:
	details.text = story
	waiting.text = "等待%s决定是否置换卷轴……" % player.name
	if not mine:
		return
	var held := Hand.count(player)
	if held == 0:
		details.text += "\n你手中没有可置换的卷轴。"
	else:
		details.text += "\n" + Catalog.scroll_exchange_hint() + "。请选择数量。"
	if exchange_amounts.get_child_count() == 0:
		var limit := int(RulesData.load_rules().events.scrollCollector.exchangeLimit)
		for count in range(1, limit + 1):
			var button := Button.new()
			button.text = "换 %d 张" % count
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.custom_minimum_size.y = 50
			button.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
			button.pressed.connect(_choose_amount.bind(button, count))
			exchange_amounts.add_child(button)
	exchange_amounts.show()
	for button: Button in exchange_amounts.get_children():
		button.disabled = options.locked or button.get_index() >= held
		button.mouse_default_cursor_shape = Control.CURSOR_ARROW if button.disabled else Control.CURSOR_POINTING_HAND
	options.set_action("leave", "不换，直接离开", {"type":"exchangeEventScrolls", "instanceIds":[]})
	_style_decline(options.buttons.leave)


func _choose_amount(button: Button, count: int) -> void:
	if button.is_visible_in_tree() and not button.disabled:
		exchange_requested.emit(count)


func _show_checks(kind: String, story: String, player: Dictionary, mine: bool) -> void:
	details.text = story
	waiting.text = "等待%s选择路线并掷骰……" % player.name
	if not mine:
		return
	var rules := RulesData.load_rules()
	var choices: Dictionary = rules.events[kind].checks
	for id: String in choices:
		var choice: Dictionary = choices[id]
		var price := int(choice.get("price", 0))
		var shortfall := price - int(player.gold)
		var requirement := "普通骰 1D6"
		if choice.die != "normal":
			requirement = "%s %d + 骰点" % [Checks.LABELS[choice.die], Selectors.combat_stat(player, choice.die, rules)]
		requirement += " ≥ %d" % choice.difficulty
		if price:
			requirement = "先付 %d 金币　%s" % [price, requirement]
		var benefits := PackedStringArray()
		if choice.success.has("hp"):
			benefits.append("生命 +%d" % choice.success.hp)
		if choice.success.has("gold"):
			benefits.append("金币 +%d" % Economy.gold_gain(player, choice.success.gold, rules))
		var gain := "成功  " + "、".join(benefits)
		var risk := "失败  生命 %d" % choice.failure.hp if choice.failure.has("hp") else "失败  不退赌注"
		if shortfall > 0:
			risk = "还差 %d 金币" % shortfall
		var label := "%s　%s\n%s　%s" % [choice.name, requirement, gain, risk]
		options.set_action(id, label, {"type": "chooseMapEventCheck", "option": id}, shortfall > 0,
			Sprites.scaled(CHECK_ICONS[choice.die], 24))
		var button := options.buttons[id]
		var caption := button.get_node_or_null("Caption") as OptionText
		if caption == null:
			caption = OptionText.new(button, true)
		caption.requirement.text = requirement
		caption.show_option(choice.name, gain, risk, button.disabled)


func _show_check_result(notice: Dictionary) -> void:
	var result: Dictionary = notice.check
	var choice: Dictionary = RulesData.load_rules().events[notice.kind].checks[result.option]
	var verdict := "检定成功" if result.passed else "检定失败"
	var tint := Palette.HEALING if result.passed else Palette.DANGER
	kicker.text = "%s · %s" % [choice.name, verdict]
	details.text = notice.lines[0].text
	results.present([Results.row(CHECK_ICONS[result.die], Checks.formula(result), tint),
		Results.row("coin" if choice.has("price") or (result.passed and choice.success.has("gold")) else "heart",
			result.changes, Palette.TEXT)])


## 优先读取通知上保留的公开结果。其他奖励只使用事件边界后的发放记录。
func _collect_rewards(notice: Dictionary, state: Dictionary, viewer: String) -> Array:
	if notice.has("goldChange"):
		return [LootCards.coins(notice.goldChange, "事件奖励")]
	var entries := []
	var owner: String = notice.playerId
	var boundary := int(notice.get("revealAfterEventId", 0))
	if notice.has("exchanges"):
		for pair: Dictionary in notice.exchanges:
			var source := "用「%s」换得" % Catalog.scroll_name(pair.offered)
			var entry := LootCards.item("scroll", pair.received, source)
			entry.separateSource = true
			entries.append(entry)
		return entries
	if notice.kind == "requisition":
		for transfer: Dictionary in notice.get("publicTransfers", []):
			var from_viewer: bool = transfer.fromId == viewer
			var source := "来自你" if from_viewer else "来自" + str(state.players[transfer.fromId].name)
			var entry := LootCards.item("scroll", transfer.kind, source)
			entry.fromViewer = from_viewer
			entry.separateSource = true
			entries.append(entry)
		return entries
	for ev: Dictionary in state.get("lastEvents", []):
		if int(ev.id) <= boundary:
			continue
		if ev.get("playerId") == owner:
			match ev.type:
				"scrollGranted":
					entries.append(LootCards.item("scroll", ev.get("kind", ""), "事件奖励", "一张卷轴"))
				"equipmentGranted":
					entries.append(LootCards.item("equipment", ev.kind, "事件奖励"))
				"goldChanged":
					if ev.get("reason") == "event" and ev.to > ev.from:
						entries.append(LootCards.coins(ev, "事件奖励"))
	var resume: Dictionary = notice.get("resume", {})
	if resume.get("kind") == "equipmentChoice" and resume.choice.playerId == owner:
		entries.append(LootCards.item("equipment", resume.choice.offered.kind, "待选择"))
	return entries


func _show_receipt(notice: Dictionary, event: Dictionary, mine: bool, recipient: String, hand_pending: bool) -> void:
	kicker.text = event.name
	var lines := Results.narration(notice, mine)
	if notice.kind == "requisition":
		title.text = "%s共收到 %d 张卷轴。" % [recipient, _event_items.size()]
		for entry: Dictionary in _event_items:
			if entry.fromViewer:
				title.text = "%s拿走了你的「%s」。" % [recipient, entry.name]
				break
	else:
		title.text = "  ·  ".join(lines) if not lines.is_empty() else CATEGORIES[event.category]
	loot.present(_event_items)
	if mine:
		var label: String = CONTINUE_LABELS.get(notice.get("resume", {}).get("kind", ""), "收下奖励")
		_claim("acknowledgeMapEvent", "整理手牌" if hand_pending else label, "ack")


func _show_cards(scrolls: bool, player: Dictionary, choice: Dictionary, mine: bool) -> void:
	var bonus := 0
	if not scrolls:
		bonus = int(RulesData.load_rules().events[choice.eventKind].effects[int(choice.effectIndex)].defenseBonus)
	_ordinary_text = "选择一张卷轴复制。保留原卷轴，复制品加入手牌。" if scrolls else \
		"永久交出一件装备并失去其加成，基础防御 +%d。" % bonus
	details.text = _ordinary_text
	waiting.text = ("等待%s选择卷轴……" if scrolls else "等待%s决定是否交易……") % player.name
	if not mine:
		return
	var keys := []
	for card: Dictionary in (player.scrolls if scrolls else player.equipment):
		if card.instanceId not in choice.candidateIds or card.get("hidden", false):
			continue
		var info := Catalog.scroll_info(card.kind) if scrolls else Catalog.equipped_info(card)
		keys.append(card.instanceId)
		var verb := "复制" if scrolls else "交出 · %s" % info.categoryName
		var description := card_description(info) if scrolls else "原效果　" + card_description(info)
		options.set_action(card.instanceId, "%s · %s\n%s" % [verb, info.name, description],
			{"type": "chooseMapEventScroll" if scrolls else "chooseMapEventEquipment", "instanceId": card.instanceId},
			false, Sprites.scroll_thumbnail(card.kind) if scrolls else Sprites.equipment_icon(info.category))
		options.buttons[card.instanceId].custom_minimum_size.y = 52 if scrolls else 60
		if not scrolls:
			_bind_preview(card.instanceId, _defense_preview(player, card.instanceId, bonus))
	options.keep_order(keys)
	if not scrolls:
		_refresh_preview()
		refuse.show()
		refuse.set_action("decline", "拒绝交易", {"type": "chooseMapEventEquipment"})
		_style_decline(refuse.buttons.decline)


## 交易增加的是基础值。只过滤本席的装备副本，用现有计算函数展示卸装后的防御。
func _defense_preview(player: Dictionary, id: String, bonus: int) -> String:
	var data := RulesData.load_rules()
	var remaining: Array = player.equipment.filter(func(item: Dictionary): return item.instanceId != id)
	var after := player.merged({"equipment":remaining, "baseDefense":player.baseDefense + bonus}, true)
	return "交出后　基础防御 %d → %d　　实际防御 %d → %d" % [player.baseDefense, after.baseDefense,
		Selectors.combat_stat(player, "defense", data), Selectors.combat_stat(after, "defense", data)]


func _show_travel(player: Dictionary, choice: Dictionary, target: String, mine: bool) -> void:
	var balance := int(player.gold) - int(choice.price)
	details.text = "搭乘商队前往「%s」，抵达后进入商店。" % target
	waiting.text = "等待%s决定是否启程……" % player.name
	var hint := "还差 %d 金币" % -balance if balance < 0 else "支付后剩余 %d 金币" % balance
	results.present([Results.row("coin", "持有 %d 金币" % player.gold, Palette.DANGER if balance < 0 else Palette.TEXT, hint)])
	if not mine:
		return
	var label := "前往" + target
	var cost := "-%d 金币" % choice.price
	options.set_action("accept", "支付 %d 金币 · %s" % [choice.price, label],
		{"type": "chooseMapEventTravel", "accept": true}, balance < 0, Sprites.scaled("bag", 24))
	var button := options.buttons.accept
	var caption := button.get_node_or_null("Caption") as OptionText
	if caption == null:
		caption = OptionText.new(button)
	caption.show_option(label, "", cost, button.disabled)
	options.set_action("decline", "放弃行程", {"type": "chooseMapEventTravel", "accept": false})
	_style_decline(options.buttons.decline)


func _show_harmony(player: Dictionary, amount: int, mine: bool) -> void:
	var atk := int(player.baseAttack)
	var defense := int(player.baseDefense)
	_ordinary_text = "基础攻击  %d　　　　基础防御  %d" % [atk, defense]
	details.text = _ordinary_text
	waiting.text = "等待%s选择调和方向……" % player.name
	if not mine:
		return
	_harmony_option("attack", "attackToDefense", amount, atk,
		"基础攻击  %d → %d　　　　基础防御  %d → %d" % [atk, atk - amount, defense, defense + amount])
	_harmony_option("defense", "defenseToAttack", amount, defense,
		"基础攻击  %d → %d　　　　基础防御  %d → %d" % [atk, atk + amount, defense, defense - amount])
	options.set_action("decline", "放弃调和", {"type": "chooseMapEventHarmony", "option": "decline"})
	_style_decline(options.buttons.decline)
	_refresh_preview()


func _harmony_option(key: String, option: String, amount: int, available: int, preview: String) -> void:
	var gain := "防御" if key == "attack" else "攻击"
	var cost := "攻击" if key == "attack" else "防御"
	var label := "强化" + gain
	var glyph := "shield" if key == "attack" else "sword"
	var unable := available < amount
	var positive := "%s +%d" % [gain, amount]
	var negative := "基础%s不足" % cost if unable else "%s -%d" % [cost, amount]
	var first := key not in options.buttons
	options.set_action(key, "%s    %s    %s" % [label, positive, negative],
		{"type": "chooseMapEventHarmony", "option": option}, unable, Sprites.scaled(glyph, 24))
	var button := options.buttons[key]
	if first:
		OptionText.new(button)
	var caption: OptionText = button.get_node("Caption")
	caption.show_option(label, positive, negative, button.disabled)
	_bind_preview(key, negative if unable else preview)


func _bind_preview(key: String, preview: String) -> void:
	var button := options.buttons[key]
	if key not in _preview:
		button.mouse_entered.connect(_refresh_preview.bind(key))
		button.focus_entered.connect(_refresh_preview.bind(key))
		button.mouse_exited.connect(_refresh_preview)
		button.focus_exited.connect(_refresh_preview)
	_preview[key] = preview
	button.accessibility_description = preview


func _on_list_scroll(_value: float) -> void:
	if _layout == "list":
		_clear_offscreen_focus.call_deferred()


func _clear_offscreen_focus() -> void:
	if not is_inside_tree() or _layout != "list":
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and options.is_ancestor_of(focus) and not body_scroll.get_global_rect().intersects(focus.get_global_rect()):
		focus.release_focus()


func _refresh_preview(preferred := "") -> void:
	if _preview.is_empty():
		return
	if preferred in options.buttons and preferred in _preview and not options.buttons[preferred].disabled:
		details.text = _preview[preferred]
		return
	details.text = _ordinary_text
	for key: String in options.buttons:
		if key not in _preview:
			continue
		var button := options.buttons[key]
		if not button.disabled and (button.is_hovered() or button.has_focus()):
			details.text = _preview[key]
			if button.is_hovered():
				return


func _style_decline(button: Button) -> void:
	button.custom_minimum_size.y = 32
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Palette.style_ghost_button(button)
