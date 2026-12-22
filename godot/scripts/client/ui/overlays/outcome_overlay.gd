class_name OutcomeOverlay
extends "res://scripts/client/ui/common/reward_modal.gd"

const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const ShopArt = preload("res://scripts/client/ui/art/shop_art.gd")
const Router = preload("res://scripts/client/ui/overlays/phase_overlay_router.gd")
const LossPicker = preload("res://scripts/client/ui/overlays/loss_picker.gd")
const JourneyArt = preload("res://scripts/client/ui/art/journey_art.gd")
const FinalStandings = preload("res://scripts/client/ui/overlays/final_standings.gd")
const GrowthCard = preload("res://scripts/client/ui/overlays/growth_card.gd")
const Preview = preload("res://scripts/client/ui/overlays/equipment_preview.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const EMBLEMS := {
	"bossGateChoice": "key",
	"scrollDiscardChoice": "scroll", "pvpPenalty": "rival", "gameOver": "crown",
}
const PICKUPS := {
	"scrollGranted": "scroll", "equipmentGranted": "equipment", "blessingGranted": "blessing",
	"scrollTransferred": "scroll", "equipmentTransferred": "equipment",
}
const PICKUP_TITLES := {"scroll": "获得卷轴", "equipment": "获得装备", "blessing": "获得赐福"}

var loss := LossPicker.new()
var standings := FinalStandings.new()
var art := JourneyArt.new()
var boss_skills := Label.new()
var equipment_hint := Label.new()
var _decision := ""
var _previews := {}
var _growth_before := {}


func _ready() -> void:
	super._ready()
	texture_filter = TEXTURE_FILTER_NEAREST
	column.add_child(loss)
	loss.confirmed.connect(action_requested.emit)
	boss_skills.hide()
	boss_skills.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	boss_skills.add_theme_constant_override("line_spacing", 4)
	boss_skills.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	body.add_child(boss_skills)
	body.move_child(boss_skills, 1)
	body.add_child(standings)
	body.move_child(standings, 2)
	equipment_hint.hide()
	equipment_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	equipment_hint.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	equipment_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	equipment_hint.custom_minimum_size.y = 20
	_reward_footer.add_child(equipment_hint)


func _draw() -> void:
	art.draw(self)


func _set_phase_key(key: Array) -> void:
	if key == phase_key:
		return
	if not _decision.is_empty():
		loss.clear()
		standings.clear()
		art.kind = ""
		boss_skills.hide()
		body_scroll.show()
		divider.show()
		if details.get_parent() != body:
			details.reparent(body, false)
		body.move_child(details, 3)
		details.remove_theme_color_override("font_color")
		body.alignment = BoxContainer.ALIGNMENT_BEGIN
		body.size_flags_vertical = SIZE_FILL
		_set_inset(_inset)
		add_theme_stylebox_override("panel", _decision_frame)
		_decision = ""
		queue_redraw()
	equipment_hint.hide()
	_previews.clear()
	_growth_before = {}
	super._set_phase_key(key)


func _arrange(kind: String, state: Dictionary, player: Dictionary, choice: Dictionary, mine: bool) -> void:
	var growth := kind == "statGrowthChoice"
	var picker := kind in ["scrollDiscardChoice", "pvpPenalty"]
	var final := kind == "gameOver"
	var half := Vector2(450, 224)
	if growth:
		half = Vector2(376, 182)
	elif kind == "bossGateChoice":
		half = Vector2(410, 198)
	if _decision != kind:
		_decision = kind
		var frame := Palette.pixel_box(Palette.PANEL, Palette.BORDER_WARM, 16)
		if not growth:
			frame.content_margin_left = 304
		add_theme_stylebox_override("panel", frame)
		set_anchors_preset(PRESET_CENTER)
		offset_left = -half.x
		offset_top = -half.y
		offset_right = half.x
		offset_bottom = half.y
		if picker or final:
			divider.hide()
			details.reparent(column, false)
			column.move_child(details, 2)
			details.add_theme_color_override("font_color", Palette.MUTED)
		if not picker or not mine:
			body.alignment = BoxContainer.ALIGNMENT_CENTER
			body.size_flags_vertical = SIZE_EXPAND_FILL
		body_scroll.visible = not picker or not mine
	if not growth:
		art.present(state, player, choice)
		queue_redraw()


func set_game_state(state: Dictionary, viewer: String, playback: Playback, router: Router, can_restart: bool = false, kills: Dictionary = {}, pending := false) -> void:
	var kind: String = "" if state.is_empty() else state.phase.kind
	var decision: Dictionary
	var owner: String
	var key := []
	var playing := playback.is_playing()
	var ready_to_show := true
	if kind in ["awaitingRoll", "turnComplete"] and playing and _growth_receipt(state, viewer, playback):
		return
	if playing and not playback.queue.is_dealing() and playback.lingering_battle.is_empty() \
			and _show_pickup(state, viewer, playback):
		return
	match kind:
		"pvpPenalty":
			decision = state.phase.penalty
			owner = decision.loserId
			if not decision.get("waived", false):
				key = [kind, state.turn, decision.winnerId, owner, viewer]
		"pveReward":
			decision = state.phase.notice
			owner = decision.playerId
			key = [kind, state.turn, owner, decision.enemyName, decision.get("revealAfterEventId"), viewer]
			ready_to_show = router.presentation_ready(decision.get("revealAfterEventId"))
		"equipmentChoice":
			decision = state.phase.choice
			owner = decision.playerId
			key = [kind, state.turn, owner, decision.offered.instanceId, viewer]
			ready_to_show = router.presentation_ready(decision.get("revealAfterEventId"))
		"bossGateChoice":
			decision = state.phase.choice
			owner = decision.playerId
			key = [kind, state.turn, owner, decision.stageId, viewer]
			ready_to_show = not playing
		"blessingChoice":
			decision = state.phase.choice
			owner = decision.winnerId
			key = [kind, state.turn, owner, decision.offered.instanceId, viewer]
		"blessingReward", "treasureReward":
			decision = state.phase.notice
			owner = decision.playerId
			key = [kind, state.turn, owner, viewer, decision.blessing.instanceId if kind == "blessingReward" else decision.tileLabel, decision.get("revealAfterEventId")]
			ready_to_show = router.presentation_ready(decision.get("revealAfterEventId"))
		"scrollDiscardChoice":
			decision = state.phase.choice
			owner = decision.targetPlayerId
			key = [kind, state.turn, owner, viewer]
			ready_to_show = not playing
		"statGrowthChoice":
			decision = state.phase.choice
			owner = decision.playerId
			key = [kind, state.turn, owner, decision.stageId, viewer]
		"gameOver":
			owner = state.phase.winnerId
			key = [kind, state.turn, owner, viewer, can_restart]
	_set_phase_key(key)
	_set_reward_layout(kind in ["pveReward", "treasureReward", "blessingReward", "equipmentChoice", "blessingChoice"])
	if emblem.visible:
		emblem.texture = Sprites.scaled(EMBLEMS.get(kind, "star"), 24)
	visible = not key.is_empty() and ready_to_show and playback.lingering_battle.is_empty() and not playback.waiting_for_landing()
	if not visible:
		return
	var player: Dictionary = state.players[owner]
	var mine := can_restart if kind == "gameOver" else owner == viewer
	options.visible = mine
	options.columns = 1
	options.locked = pending or (playing and kind != "gameOver")
	waiting.visible = not mine
	if not _reward_layout:
		_arrange(kind, state, player, decision, mine)
	match kind:
		"pvpPenalty":
			kicker.text = "相遇战代价"
			title.text = "%s选择交付" % player.name
			details.text = "%s获胜。败方已后退 %d 格，双方生命已回溯，消耗的卷轴不返还。" % [
				state.players[decision.winnerId].name, decision.retreatSteps]
			waiting.text = "等待%s选择代价……" % player.name
			if mine:
				loss.present(player, state.pvpPenaltyAmounts, decision, options.locked)
		"pveReward":
			_show_reward(decision, player.name, mine, playback, state.phase.get("handPending", false))
		"equipmentChoice":
			_show_equipment(decision, player, mine)
		"scrollDiscardChoice":
			kicker.text = decision.scrollName
			title.text = "%s选择要弃掉的卷轴" % player.name
			details.text = "由持牌玩家选择一张可弃的卷轴，确认后弃掉。"
			waiting.text = "等待%s选择弃牌……" % player.name
			if mine:
				loss.present(player, {}, decision, options.locked)
		"bossGateChoice":
			_show_gate(decision, state, player, mine)
		"blessingChoice":
			_show_blessing_choice(decision, state, player, mine)
		"blessingReward":
			kicker.text = "获得赐福"
			title.text = "%s在%s获得了新的赐福" % [player.name, decision.tileLabel]
			loot.present([LootCards.item("blessing", decision.blessing.kind, "")])
			waiting.text = "等待%s确认新赐福……" % player.name
			if mine:
				_claim("acknowledgeBlessingReward")
		"treasureReward":
			_show_treasure(decision, player.name, mine, playback, state.phase.get("handPending", false))
		"statGrowthChoice":
			_growth_before = {"seat": owner, "viewer": viewer, "attack": player.baseAttack, "defense": player.baseDefense, "maxHp": player.maxHp}
			_show_growth(decision, state.map.regions, player, mine)
		"gameOver":
			kicker.text = "登峰之冠"
			title.text = "%s获胜" % player.name
			details.text = "巨龙已经倒下，山巅见证了新的冠军。"
			for reward: Dictionary in state.phase.get("rewards", []):
				details.text += "「战争财阀」奖励「%s」。" % reward.name
			standings.present(state, kills)
			waiting.text = "等待房主重新开局……"
			if can_restart:
				var offline: bool = not state.get("unavailablePlayerIds", []).is_empty()
				var label := "等待全员在线" if offline else "再来一局"
				options.set_action("restart", label, {"type": "restart"}, offline)
				Palette.style_primary_button(options.buttons.restart, 12)
				options.buttons.restart.custom_minimum_size.y = 36


## 公开交牌和紧随的旁白先于落点或手牌取舍展示。卷轴入手也向全桌展示。
func _show_pickup(state: Dictionary, viewer: String, playback: Playback) -> bool:
	var ev := playback.queue.current_event()
	if ev.type == "narration":
		var previous := playback.queue.previous_event()
		if previous.has("publicSource"):
			ev = previous
		elif phase_key.size() == 3 and phase_key[0] == "pickup" and phase_key[1] == viewer and phase_key[2] + 1 == int(ev.id):
			title.text = ev.text
			return true
	if ev.type not in PICKUPS or not ev.has("kind") or ev.get("reason") == "trade":
		return false
	var public_scroll: bool = ev.type == "scrollTransferred" and ev.has("publicSource")
	if not public_scroll:
		if state.phase.kind not in ["shop", "turnComplete", "awaitingRoll"]:
			return false
		if ev.type != "scrollGranted" and ev.get("toId", ev.get("playerId")) != viewer:
			return false
		if ev.type == "scrollGranted" and state.get("canUseCampShop", false):
			return false
	_set_phase_key(["pickup", viewer, int(ev.id)])
	_set_reward_layout(true)
	var resource: String = PICKUPS[ev.type]
	var item := LootCards.item(resource, ev.kind, "")
	if public_scroll:
		var giver: String = "你" if viewer == ev.fromId else state.players[ev.fromId].name
		var receiver: String = "你" if viewer == ev.toId else state.players[ev.toId].name
		if ev.publicSource == "plunder":
			kicker.text = "搜刮"
			title.text = "%s从%s手中抽走了「%s」。" % [receiver, giver, item.name]
		else:
			kicker.text = "相遇战代价"
			title.text = "%s将「%s」交给了%s。" % [giver, item.name, receiver]
	else:
		kicker.text = PICKUP_TITLES[resource]
		title.text = "沿途商栈" if state.phase.kind == "shop" else state.players[ev.get("playerId", viewer)].name
		if ev.has("fromId"):
			title.text = "来自%s" % state.players[ev.fromId].name
	loot.present([item])
	options.hide()
	waiting.hide()
	show()
	return true


## Esc 只收尾当前演出。终局和旁观成长选择时保留原来的菜单操作。
func can_finish_playback() -> bool:
	return is_visible_in_tree() and not phase_key.is_empty() and phase_key[0] != "gameOver" \
		and (phase_key[0] != "statGrowthChoice" or options.visible)


func _show_gate(choice: Dictionary, state: Dictionary, player: Dictionary, mine: bool) -> void:
	var progress: Dictionary = player.stageProgress[choice.stageId]
	var purchased: bool = progress.bossKeyPurchased
	var info := Catalog.enemy_info(choice.bossEnemyId)
	var boss: String = info.name
	var skills := PackedStringArray(["攻击骰  D%d      防御骰  D%d" % [info.attackSides, info.defenseSides]])
	for skill: Dictionary in info.abilities:
		skills.append("◆ %s    %s" % [skill.name, skill.description])
	boss_skills.text = "\n".join(skills)
	boss_skills.show()
	var lines := PackedStringArray()
	if purchased:
		lines.append("已取得首领钥匙，可以挑战%s。" % boss)
	else:
		lines.append("挑战前请先购买首领钥匙，价格为 %d 金币。" % int(state.bossGateKeyPrice))
		if player.gold >= state.bossGateKeyPrice:
			lines.append("金币  %d → %d" % [player.gold, player.gold - state.bossGateKeyPrice])
	for region: Dictionary in state.map.regions:
		if region.id == choice.stageId:
			kicker.text = "%s · 首领挑战" % region.name
			for req: Dictionary in region.requirements:
				lines.append("%s · %d/%d" % [req.label, mini(progress[req.type], req.target), req.target])
			break
	title.text = boss
	details.text = "\n".join(lines)
	waiting.text = "等待%s决定是否挑战%s" % [player.name, boss] if purchased else "等待%s决定是否购买钥匙" % player.name
	if not mine:
		return
	if purchased:
		options.set_action("challenge", "挑战%s" % boss, {"type": "chooseBossChallenge", "challenge": true})
	else:
		var price: int = state.bossGateKeyPrice
		var label := "还差 %d 金币" % (price - int(player.gold)) if player.gold < price else "购买钥匙 · %d 金币" % price
		options.set_action("buy", label, {"type": "buyBossKey"}, player.gold < price)
	options.set_action("decline", "暂不挑战" if purchased else "暂不购买", {"type": "chooseBossChallenge", "challenge": false})
	var primary := "challenge" if purchased else "buy"
	options.keep_order([primary, "decline"])
	options.columns = 2
	options.buttons[primary].custom_minimum_size.y = 38
	Palette.style_primary_button(options.buttons[primary], 12)
	Palette.style_ghost_button(options.buttons.decline)


func _show_blessing_choice(choice: Dictionary, state: Dictionary, winner: Dictionary, mine: bool) -> void:
	kicker.text = "赐福抉择"
	title.text = "%s在%s发现新的赐福" % [winner.name, choice.tileLabel]
	title.text += "  ·  赐福槽位 %d/%d" % [winner.blessings.size(), state.playerDerived[choice.winnerId].blessingCapacity]
	waiting.text = "等待%s选择赐福……" % winner.name
	var entries := [LootCards.item("blessing", choice.offered.kind, "新赐福")]
	var keys := ["decline"]
	if mine:
		options.set_action("decline", "放弃新赐福", {"type": "chooseBlessing", "replace": false})
	for current: Dictionary in winner.blessings:
		var item := LootCards.item("blessing", current.kind, "已有赐福")
		entries.append(item)
		if mine:
			keys.append(current.instanceId)
			options.set_action(current.instanceId, "替换%s" % item.name,
				{"type": "chooseBlessing", "replace": true, "replaceInstanceId": current.instanceId})
	_compare(entries, keys, mine)


func _show_treasure(notice: Dictionary, player_name: String, mine: bool, playback: Playback, hand_pending: bool) -> void:
	kicker.text = "空宝箱" if notice.empty else "宝箱已开启"
	title.text = "%s打开了%s" % [player_name, notice.tileLabel]
	if notice.empty:
		loot.present([LootCards.item("empty", "", "", "箱子里空空如也。")])
	else:
		loot.show_loot(notice, playback.queue.seen_events(), int(playback.queue.current_event().get("id", 0)), true)
	waiting.text = "等待%s确认开箱结果……" % player_name
	if mine:
		var label := "继续前行" if notice.empty else "收下奖励"
		_claim("acknowledgeTreasureReward", "整理手牌" if hand_pending else label)


## 按房主返回的实际增量展示成长，沿用该次操作的演出窗口，跳过旁白会同时收起。
func _growth_receipt(state: Dictionary, viewer: String, playback: Playback) -> bool:
	if not phase_key.is_empty() and phase_key[0] == "growthReceipt":
		return phase_key[1] == viewer and int(playback.queue.current_event().id) <= phase_key[2]
	if _growth_before.get("viewer") != viewer or _growth_before.get("seat") != state.activePlayerId:
		return false
	var player: Dictionary = state.players[state.activePlayerId]
	var current := {"attack":player.baseAttack, "defense":player.baseDefense, "maxHp":player.maxHp}
	for option: String in current:
		if current[option] <= _growth_before[option]:
			continue
		var change := "%d → %d" % [_growth_before[option], current[option]]
		_set_phase_key(["growthReceipt", viewer, playback.queue.watermark()])
		_set_reward_layout(true)
		kicker.text = "永久成长"
		title.text = player.name
		var item := LootCards.item("statGrowth", option, change)
		item.icon = ShopArt.icon(option)
		loot.present([item])
		options.hide()
		waiting.hide()
		show()
		return true
	return false


func _show_growth(choice: Dictionary, regions: Array, player: Dictionary, mine: bool) -> void:
	for region: Dictionary in regions:
		if region.id == choice.stageId:
			kicker.text = "%s·登顶之证" % region.name
			break
	title.text = "%s的永久成长" % player.name
	details.text = "击败阶段首领的奖赏，一局只有两次，选定后不可更改。"
	waiting.text = "等待%s分配成长……" % player.name
	if not mine:
		return
	var growth: Dictionary = Rules.load_rules().growth
	options.columns = 3
	options.add_theme_constant_override("h_separation", 12)
	for option: String in growth.options:
		var info: Dictionary = growth.stats[option]
		var health := option == "maxHp"
		var base: int = player.baseAttack if option == "attack" else player.baseDefense
		var current := "当前 %d/%d" % [player.hp, player.maxHp] if health else "当前基础 %d" % base
		var after := "基础 %d → %d" % [base, base + info.value]
		if health:
			after = "生命 %d/%d → %d/%d" % [player.hp, player.maxHp, player.hp + info.value, player.maxHp + info.value]
		var effect: String = {"attack":"提高每次攻击的基础值", "defense":"提高每次防御的基础值", "maxHp":"提高上限并立即恢复生命"}[option]
		options.set_action(option, "%s\n%s\n%s" % [info.name, info.description, current],
			{"type":"chooseStatGrowth", "option":option})
		var button := options.buttons[option]
		var card := button.get_node_or_null("Growth") as GrowthCard
		if card == null:
			card = GrowthCard.new(button, option)
		card.show_gain(info.name, after, effect, loot.presentation_rate)


func sync_growth_rate(speed: float) -> void:
	if _decision == "statGrowthChoice":
		for button: Button in options.get_children():
			button.get_node("Growth").set_rate(speed)


func _show_reward(notice: Dictionary, player_name: String, mine: bool, playback: Playback, hand_pending: bool) -> void:
	title.text = "%s击败了%s" % [player_name, notice.enemyName]
	kicker.text = "精英战胜利" if notice.get("elite", false) else "战斗胜利"
	for reward: Dictionary in notice.get("rewards", []):
		if reward.source == "boss":
			kicker.text = "首领战胜利"
			break
	loot.show_loot(notice, playback.queue.seen_events(), int(playback.queue.current_event().get("id", 0)))
	details.visible = loot.get_child_count() == 0
	details.text = "本场没有战利品。" if details.visible else ""
	waiting.text = "等待%s确认奖励" % player_name
	if mine:
		var label := "收下奖励并选择成长" if notice.get("statGrowth", false) else "收下奖励"
		_claim("acknowledgePveReward", "整理手牌" if hand_pending else label)


func _show_equipment(choice: Dictionary, player: Dictionary, mine: bool) -> void:
	var offered := LootCards.item("equipment", choice.offered.kind, "新装备")
	offered.info = Catalog.equipped_info(choice.offered)
	kicker.text = "装备槽已满"
	var salvage: bool = choice.get("salvageOnDecline", true)
	var policy := "换下或放弃的装备将折算为金币" if salvage else "放弃新品不返金，换下的旧装备照常回收"
	title.text = "%s获得了%s  ·  %s" % [player.name, offered.name, policy]
	waiting.text = "等待%s选择装备……" % player.name
	var keys := []
	var entries := []
	for item: Dictionary in player.get("equipment", []):
		var owned := LootCards.item("equipment", item.kind, "已装备")
		owned.info = Catalog.equipped_info(item)
		if owned.info.get("category") != offered.info.category:
			continue
		entries.append(owned)
		if mine:
			var key := "replace-" + str(item.instanceId)
			keys.append(key)
			options.set_action(key, "替换%s" % owned.name, {"type": "chooseEquipment", "replaceInstanceId": item.instanceId},
				false, owned.icon)
			_equipment_preview(key, Preview.describe(player, item, choice.offered))
	entries.append(offered)
	keys.append("decline")
	if mine:
		options.set_action("decline", "放弃新装备", {"type": "chooseEquipment"})
		_equipment_preview("decline", Preview.describe(player, {}, choice.offered) if salvage else "不返还金币    保留原装备")
		equipment_hint.show()
		_refresh_equipment_hint()
	_compare(entries, keys, mine)


func _compare(entries: Array, keys: Array, mine: bool) -> void:
	for entry: Dictionary in entries:
		entry.info = entry.info.merged({"description": card_description(entry.info)}, true)
	loot.present(entries)
	if not mine:
		return
	# 与上方物品同列，滚动长说明时也能看到要替换的对象。
	options.keep_order(keys)
	options.columns = loot.columns
	options.add_theme_constant_override("h_separation", LootCards.GAP)
	for button: Button in options.get_children():
		button.custom_minimum_size = Vector2(LootCards.WIDTHS[loot.columns], 38)


func _equipment_preview(key: String, hint: String) -> void:
	var button := options.buttons[key]
	if not _previews.has(key):
		button.mouse_entered.connect(_refresh_equipment_hint.bind(key))
		button.focus_entered.connect(_refresh_equipment_hint.bind(key))
		button.mouse_exited.connect(_refresh_equipment_hint)
		button.focus_exited.connect(_refresh_equipment_hint)
	button.accessibility_description = hint
	_previews[key] = hint


func _refresh_equipment_hint(key := "") -> void:
	if key.is_empty():
		for id: String in _previews:
			if options.buttons[id].has_focus() or options.buttons[id].is_hovered():
				key = id
				break
	if _previews.has(key):
		equipment_hint.text = options.buttons[key].text + "    ·    " + _previews[key]
	elif _previews.has("decline"):
		equipment_hint.text = "放弃新装备    ·    %s    ·    悬停或聚焦查看替换效果" % _previews.decline.get_slice("    ", 0)
