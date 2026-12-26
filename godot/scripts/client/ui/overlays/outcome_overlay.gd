class_name OutcomeOverlay
extends "res://scripts/client/ui/common/reward_modal.gd"

const OutcomeView = preload("res://scripts/client/ui/overlays/outcome_view.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const ShopArt = preload("res://scripts/client/ui/art/shop_art.gd")
const Router = preload("res://scripts/client/ui/overlays/phase_overlay_router.gd")
const LossPicker = preload("res://scripts/client/ui/overlays/loss_picker.gd")
const JourneyArt = preload("res://scripts/client/ui/art/journey_art.gd")
const FinalStandings = preload("res://scripts/client/ui/overlays/final_standings.gd")
const GrowthCard = preload("res://scripts/client/ui/overlays/growth_card.gd")
const Replacement = preload("res://scripts/client/ui/overlays/replacement_choice.gd")
const PveView = preload("res://scripts/client/ui/overlays/pve_reward_view.gd")
const Spark = preload("res://scripts/client/ui/art/pixel_sparks.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const EMBLEMS := {
	"bossGateChoice": "key",
	"scrollDiscardChoice": "scroll", "pvpPenalty": "rival", "gameOver": "crown",
}
const PICKUP_TITLES := {"scroll": "获得卷轴", "equipment": "获得装备", "blessing": "获得赐福"}

var loss := LossPicker.new()
var standings := FinalStandings.new()
var art := JourneyArt.new()
var boss_skills := Label.new()
var comparison := Replacement.new()
var victory := PveView.new()
var _decision := ""
var _growth_before := {}
var _receipt: StringName
var _reveal := 1.0


func _ready() -> void:
	super._ready()
	kicker.draw.connect(_draw_receipt)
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
	body.add_child(comparison)
	_reward_footer.add_child(comparison.footer)
	comparison.chosen.connect(action_requested.emit)
	body.add_child(victory)
	# 释义可伸到三张卡片外，不能放进裁切正文的滚动区。
	add_child(victory.tooltip)
	_reward_footer.add_child(victory.footer)
	header.add_child(victory.tools)
	header.move_child(victory.tools, 0)
	victory.action_requested.connect(action_requested.emit)
	victory.heading_changed.connect(func(heading: String, subtitle: String) -> void:
		kicker.text = heading
		title.text = subtitle
		body_scroll.scroll_vertical = 0
		queue_redraw())


func _draw() -> void:
	if victory.visible:
		victory.draw_backdrop(self, _reveal)
	else:
		art.draw(self, _reveal)


func animate_receipt(progress: float) -> void:
	var next := 1.0 if _receipt == &"" else progress
	if next == _reveal:
		return
	_reveal = next
	victory.animate_rewards(next)
	kicker.queue_redraw()
	queue_redraw()


func _draw_receipt() -> void:
	if not _reward_layout or _reveal >= 1.0 or _receipt == &"":
		return
	var half := ceilf(Palette.FONT.get_string_size(kicker.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x * 0.5)
	var tint := Palette.WIND if _receipt == &"blessing" else Palette.GOLD_BRIGHT
	var center := (kicker.size * 0.5).round()
	for side in [-1, 1]:
		for j in 3:
			var t := smoothstep(0.1 * j, 1.0, _reveal)
			var spot := center + Vector2(side * (half + 24 + 12 * j + t * 32), (j - 1) * sin(PI * t) * 16)
			if _receipt == &"chest" and j == 1:
				Spark.coin(kicker, spot, t, sin(PI * t))
			else:
				Spark.star(kicker, spot, roundi(7 * sin(PI * t)), tint)


func _set_phase_key(key: Array) -> void:
	if key == phase_key:
		return
	if victory.visible:
		victory.clear()
		queue_redraw()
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
		options.size_flags_horizontal = SIZE_FILL
		body.alignment = BoxContainer.ALIGNMENT_BEGIN
		body.size_flags_vertical = SIZE_FILL
		_set_inset(_inset)
		add_theme_stylebox_override("panel", _decision_frame)
		_decision = ""
		queue_redraw()
	comparison.clear()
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
		var frame := Palette.wood_panel(16)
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


func needs_pending_refresh() -> bool:
	return not phase_key.is_empty() and phase_key[0] in [
		"scrollDiscardChoice", "pvpPenalty", "statGrowthChoice", "bossGateChoice", "pveReward",
	]


func set_game_state(state: Dictionary, viewer: String, playback: Playback, router: Router, can_restart: bool = false, kills: Dictionary = {}, pending := false) -> void:
	var playing := playback.is_playing()
	_receipt = OutcomeView.receipt(state.get("phase", {}), playback.queue.current_event())
	animate_receipt(playback.queue.progress())
	if playing and state.get("phase", {}).get("kind") in ["awaitingRoll", "turnComplete"] and _growth_receipt(state, viewer, playback):
		return
	if playing and not playback.queue.is_dealing() and playback.lingering_battle.is_empty() \
			and _show_pickup(state, viewer, playback):
		return
	var view := OutcomeView.new(state, viewer, can_restart)
	var kind := view.kind
	_set_phase_key(view.key)
	_set_reward_layout(view.reward_layout)
	if emblem.visible:
		emblem.texture = Sprites.scaled(EMBLEMS.get(kind, "star"), 24)
	visible = view.ready(router, playing) and playback.lingering_battle.is_empty() and not playback.waiting_for_landing()
	if not visible:
		return
	var player: Dictionary = state.players[view.owner]
	options.visible = view.mine
	options.columns = 1
	options.locked = pending or (playing and kind != "gameOver")
	waiting.visible = not view.mine
	if not _reward_layout:
		_arrange(kind, state, player, view.decision, view.mine)
	if kind == "gameOver":
		_show_standings(state, player, viewer, can_restart, kills)
	else:
		_present_decision(view, state, player, viewer, playback)


func _present_decision(view: OutcomeView, state: Dictionary, player: Dictionary, viewer: String, playback: Playback) -> void:
	var owner := view.owner
	var kind := view.kind
	var decision := view.decision
	var mine := view.mine
	match kind:
		"pvpPenalty":
			kicker.text = "相遇战结算"
			title.text = "%s选择战利品" % player.name
			var retreat := "已后退 %d 格" % decision.retreatSteps if decision.retreatSteps > 0 else "留在营地"
			details.text = "%s%s。双方生命已回溯，消耗的卷轴不返还。" % [
				state.players[decision.loserId].name, retreat]
			waiting.text = "等待%s选择战利品……" % player.name
			if mine:
				loss.present_loot(player, state.players[decision.loserId], state.pvpPenaltyAmounts, options.locked)
		"pveReward":
			options.hide()
			waiting.hide()
			victory.present(decision, player, mine, options.locked)
		"equipmentChoice", "blessingChoice":
			_show_comparison(decision, player, mine, kind == "blessingChoice", state.playerDerived[owner])
		"scrollDiscardChoice":
			kicker.text = decision.scrollName
			title.text = "%s选择要弃掉的卷轴" % player.name
			details.text = "由持牌玩家选择一张可弃的卷轴，确认后弃掉。"
			waiting.text = "等待%s选择弃牌……" % player.name
			if mine:
				loss.present_discard(player, decision, options.locked)
		"bossGateChoice":
			_show_gate(decision, state, player, mine)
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


func _show_standings(state: Dictionary, player: Dictionary, viewer: String, can_restart: bool, kills: Dictionary) -> void:
	kicker.text = "登峰之冠"
	title.text = "%s获胜" % player.name
	details.text = "全员登顶，首位击败巨龙的旅者获得冠军。"
	if not can_restart:
		details.text = "全员登顶，房间已解散。你可以在此查看战绩。"
	for reward: Dictionary in state.players[viewer].get("finishRewards", []):
		details.text += "  你的「战争财阀」奖励「%s」。" % reward.name
	standings.present(state, kills)
	var action := "restart" if can_restart else "returnLobby"
	options.size_flags_horizontal = SIZE_SHRINK_CENTER
	options.set_action(action, "再来一局" if can_restart else "返回大厅", {"type":action})
	Palette.style_primary_button(options.buttons[action], 12)
	options.buttons[action].custom_minimum_size = Vector2(204, 38)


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
	var resource := OutcomeView.pickup_resource(state, viewer, ev)
	if resource.is_empty():
		return false
	_set_phase_key(["pickup", viewer, int(ev.id)])
	_set_reward_layout(true)
	var item := LootCards.item(resource, ev.kind, "")
	if ev.type == "scrollTransferred" and ev.has("publicSource"):
		var giver: String = "你" if viewer == ev.fromId else state.players[ev.fromId].name
		var receiver: String = "你" if viewer == ev.toId else state.players[ev.toId].name
		if ev.publicSource == "plunder":
			kicker.text = "搜刮"
			title.text = "%s从%s手中抽走了「%s」。" % [receiver, giver, item.name]
		else:
			kicker.text = "相遇战结算"
			title.text = "%s从%s手中随机夺取了「%s」。" % [receiver, giver, item.name]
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
		skills.append("◆ %s    %s" % [skill.name, skill.description.replace("\n", "\n　")])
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


func _show_comparison(choice: Dictionary, player: Dictionary, mine: bool, blessing: bool, derived: Dictionary) -> void:
	options.hide()
	var items: Array = []
	if blessing:
		items = player.blessings
		kicker.text = "赐福槽已满"
		title.text = "%s    ·    %s    ·    赐福 %d/%d" % [
			player.name, choice.tileLabel, items.size(), derived.blessingCapacity]
		waiting.text = "等待%s选择赐福……" % player.name
	else:
		var info := Catalog.equipment_info(choice.offered.kind)
		for item: Dictionary in player.equipment:
			if Catalog.equipment_info(item.kind).category == info.category:
				items.append(item)
		kicker.text = "装备槽已满"
		title.text = "%s    ·    %s %d/%d" % [
			player.name, info.categoryName, items.size(), Rules.load_rules().slots[info.category]]
		if not choice.get("salvageOnDecline", true):
			title.text += "    ·    放弃新品不返金"
		waiting.text = "等待%s选择装备……" % player.name
	comparison.present(player, choice, items, blessing, mine, options.locked)


func _show_treasure(notice: Dictionary, player_name: String, mine: bool, playback: Playback, hand_pending: bool) -> void:
	kicker.text = "空宝箱" if notice.empty else "宝箱已开启"
	title.text = "%s打开了%s" % [player_name, notice.tileLabel]
	if notice.has("enemyName"):
		kicker.text = "战斗胜利"
		title.text = "%s击败了%s" % [player_name, notice.enemyName]
	if notice.empty:
		loot.present([LootCards.item("empty", "", "", "箱子里空空如也。")])
	else:
		loot.show_treasure(notice, playback.queue.seen_events(), int(playback.queue.current_event().get("id", 0)))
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
		var effect: String = {"attack":"永久提高基础攻击", "defense":"永久提高基础防御", "maxHp":"提高上限并立即恢复生命"}[option]
		options.set_action(option, "%s\n%s\n%s" % [info.name, info.description, current],
			{"type":"chooseStatGrowth", "option":option})
		var button := options.buttons[option]
		var card := button.get_node_or_null("Growth") as GrowthCard
		if card == null:
			card = GrowthCard.new(button, option)
		card.show_gain(info.name, after, effect, loot.presentation_rate)


func set_presentation_rate(rate: float) -> void:
	super.set_presentation_rate(rate)
	victory.presentation_rate = rate
	if _decision == "statGrowthChoice":
		for button: Button in options.get_children():
			button.get_node("Growth").set_rate(rate)
