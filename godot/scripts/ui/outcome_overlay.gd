class_name OutcomeOverlay
extends "res://scripts/ui/reward_modal.gd"

const Playback = preload("res://scripts/anim/playback_controller.gd")
const ShopArt = preload("res://scripts/ui/shop_art.gd")
const Router = preload("res://scripts/ui/phase_overlay_router.gd")
const EMBLEMS := {
	"bossGateChoice": "key",
	"scrollDiscardChoice": "scroll", "pvpPenalty": "rival", "gameOver": "crown",
}
const PICKUPS := {
	"scrollGranted": "scroll", "equipmentGranted": "equipment", "blessingGranted": "blessing",
	"scrollTransferred": "scroll", "equipmentTransferred": "equipment", "blessingTransferred": "blessing",
}
const PICKUP_TITLES := {"scroll": "获得卷轴", "equipment": "获得装备", "blessing": "获得赐福"}


func set_game_state(state: Dictionary, viewer: String, playback: Playback, router: Router, can_restart: bool = false) -> void:
	var kind: String = "" if state.is_empty() else state.phase.kind
	var decision: Dictionary
	var owner: String
	var key := []
	var playing := playback.is_playing()
	var ready_to_show := true
	if playing and kind in ["shop", "turnComplete", "awaitingRoll"] and playback.lingering_battle.is_empty() \
			and _show_pickup(state, viewer, playback.queue.current_event()):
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
	options.locked = playing and kind != "gameOver"
	waiting.visible = not mine
	match kind:
		"pvpPenalty":
			_show_penalty(player, state.players[decision.winnerId].name, state.pvpPenaltyAmounts, mine)
		"pveReward":
			_show_reward(decision, player.name, mine, playback)
		"equipmentChoice":
			_show_equipment(decision, player, mine)
		"scrollDiscardChoice":
			_show_discard(decision, player, mine)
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
			_show_treasure(decision, player.name, mine, playback)
		"statGrowthChoice":
			_show_growth(decision, state.map.regions, player, mine)
		"gameOver":
			kicker.text = "登峰之冠"
			title.text = "%s获胜" % player.name
			details.text = "巨龙已经倒下，山巅见证了新的冠军。"
			waiting.text = "等待房主重新开局……"
			if can_restart:
				var offline: bool = not state.get("unavailablePlayerIds", []).is_empty()
				var label := "等待全员在线" if offline else "再来一局"
				options.set_action("restart", label, {"type": "restart"}, offline)


## 商栈购买、复制卷轴及转交物品没有确认阶段。仅在接收席的发放事件及紧随的旁白中展示，
## 不新增操作，不改变队列时长。营地旅商自带购买回执。
func _show_pickup(state: Dictionary, viewer: String, ev: Dictionary) -> bool:
	if ev.type == "narration" and phase_key.size() == 3 and phase_key[0] == "pickup" \
			and phase_key[1] == viewer and phase_key[2] + 1 == int(ev.id):
		title.text = ev.text
		return true
	if ev.type not in PICKUPS or ev.get("toId", ev.get("playerId")) != viewer or not ev.has("kind"):
		return false
	if ev.type == "scrollGranted" and state.get("canUseCampShop", false):
		return false
	_set_phase_key(["pickup", viewer, int(ev.id)])
	_set_reward_layout(true)
	var resource: String = PICKUPS[ev.type]
	kicker.text = PICKUP_TITLES[resource]
	title.text = "沿途商栈" if state.phase.kind == "shop" else state.players[viewer].name
	if ev.has("fromId"):
		title.text = "来自%s" % state.players[ev.fromId].name
	var pickup := LootCards.item(resource, ev.kind, "")
	if state.phase.kind == "shop" and resource == "equipment":
		pickup.icon = ShopArt.icon(ev.kind)
	loot.present([pickup])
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
	var boss := Catalog.enemy_name(choice.bossEnemyId)
	var lines := PackedStringArray()
	if purchased:
		lines.append("已取得首领钥匙，可以挑战%s。" % boss)
	else:
		lines.append("挑战前请先购买首领钥匙，价格为 %d 金币。" % int(state.bossGateKeyPrice))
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
	options.keep_order(["challenge" if purchased else "buy", "decline"])


func _show_blessing_choice(choice: Dictionary, state: Dictionary, winner: Dictionary, mine: bool) -> void:
	kicker.text = "赐福抉择"
	if choice.source == "pvp":
		title.text = "%s夺得了%s的赐福" % [winner.name, state.players[choice.loserId].name]
	else:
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


func _show_treasure(notice: Dictionary, player_name: String, mine: bool, playback: Playback) -> void:
	kicker.text = "空宝箱" if notice.empty else "宝箱已开启"
	title.text = "%s打开了%s" % [player_name, notice.tileLabel]
	if notice.empty:
		loot.present([LootCards.item("empty", "", "", "箱子里空空如也。")])
	else:
		loot.show_loot(notice, mine, playback.queue.seen_events(), int(playback.queue.current_event().get("id", 0)), true)
	waiting.text = "等待%s确认开箱结果……" % player_name
	if mine:
		_claim("acknowledgeTreasureReward", "继续前行" if notice.empty else "收下奖励")


func _show_discard(choice: Dictionary, target: Dictionary, mine: bool) -> void:
	kicker.text = choice.scrollName
	title.text = "%s选择要弃掉的卷轴" % target.name
	details.text = "被缴械的玩家自行决定损失哪一张暗牌。"
	waiting.text = "等待%s选择弃牌……" % target.name
	if not mine:
		return
	var keys := []
	for scroll: Dictionary in target.scrolls:
		if not scroll.get("hidden", false) and scroll.instanceId in choice.candidateIds:
			var info := Catalog.scroll_info(scroll.kind)
			keys.append(scroll.instanceId)
			options.set_action(scroll.instanceId, "弃掉%s\n%s" % [info.name, card_description(info)],
				{"type": "chooseScrollDiscard", "instanceId": scroll.instanceId}, false, Sprites.scroll_thumbnail(scroll.kind))
	options.keep_order(keys)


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
	var labels := {
		"attack": "攻击 +1\n永久提高攻击，每一次出手都更疼。\n当前基础 %d" % player.baseAttack,
		"defense": "防御 +1\n永久提高防御，挨打时少扣一点。\n当前基础 %d" % player.baseDefense,
		"maxHp": "生命上限 +5\n永久提高生命上限，并立即补上这 5 点。\n当前 %d/%d" % [player.hp, player.maxHp],
	}
	for option: String in labels:
		options.set_action(option, labels[option], {"type": "chooseStatGrowth", "option": option})


func _show_reward(notice: Dictionary, player_name: String, mine: bool, playback: Playback) -> void:
	title.text = "%s击败了%s" % [player_name, notice.enemyName]
	kicker.text = "精英战胜利" if notice.get("elite", false) else "战斗胜利"
	for reward: Dictionary in notice.get("rewards", []):
		if reward.source == "boss":
			kicker.text = "首领战胜利"
			break
	loot.show_loot(notice, mine, playback.queue.seen_events(), int(playback.queue.current_event().get("id", 0)))
	details.visible = loot.get_child_count() == 0
	details.text = "本场没有战利品。" if details.visible else ""
	waiting.text = "等待%s确认奖励" % player_name
	if mine:
		var label := "收下奖励并选择成长" if notice.get("statGrowth", false) else "收下奖励"
		_claim("acknowledgePveReward", label)


func _show_equipment(choice: Dictionary, player: Dictionary, mine: bool) -> void:
	var offered := LootCards.item("equipment", choice.offered.kind, "新装备")
	var shopping: bool = choice.get("resume", {}).get("kind") == "shop"
	if shopping:
		offered.icon = ShopArt.icon(choice.offered.kind)
	kicker.text = "装备槽已满"
	title.text = "%s获得了%s  ·  换下或放弃的装备将折算为金币" % [player.name, offered.name]
	waiting.text = "等待%s选择装备……" % player.name
	var keys := []
	var entries := []
	for item: Dictionary in player.get("equipment", []):
		var owned := LootCards.item("equipment", item.kind, "已装备")
		if owned.info.get("category") != offered.info.category:
			continue
		if shopping:
			owned.icon = ShopArt.icon(item.kind)
		entries.append(owned)
		if mine:
			var key := "replace-" + str(item.instanceId)
			keys.append(key)
			options.set_action(key, "替换%s" % owned.name, {"type": "chooseEquipment", "replaceInstanceId": item.instanceId},
				false, Sprites.equipment_icon(owned.info.category))
	entries.append(offered)
	keys.append("decline")
	if mine:
		options.set_action("decline", "放弃新装备", {"type": "chooseEquipment"})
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


func _show_penalty(loser: Dictionary, winner_name: String, amounts: Dictionary, mine: bool) -> void:
	kicker.text = "相遇战代价"
	title.text = "%s选择交付" % loser.name
	details.text = "胜者是%s。生命已经回溯，战斗中消耗的卷轴不会返还。" % winner_name
	waiting.text = "等待%s选择代价……" % loser.name
	if not mine:
		return
	var keys := []
	if amounts.gold > 0:
		keys.append("gold")
		options.set_action("gold", "支付 20%% 金币 · %d 金币" % amounts.gold, {"type": "choosePvpPenalty", "choice": "gold"})
	for item: Dictionary in loser.scrolls:
		if not item.get("hidden", false):
			keys.append(item.instanceId)
			options.set_action(item.instanceId, "交出卷轴 · %s" % Catalog.scroll_name(item.kind),
				{"type": "choosePvpPenalty", "choice": "resource", "resourceType": "scroll", "instanceId": item.instanceId},
				false, Sprites.scroll_thumbnail(item.kind))
	for item: Dictionary in loser.equipment:
		keys.append(item.instanceId)
		options.set_action(item.instanceId, "交出装备 · %s" % Catalog.equipment_info(item.kind).name,
			{"type": "choosePvpPenalty", "choice": "resource", "resourceType": "equipment", "instanceId": item.instanceId})
	if amounts.hp > 0:
		keys.append("hp")
		options.set_action("hp", "转移生命 · %d 点生命" % amounts.hp, {"type": "choosePvpPenalty", "choice": "hp"})
	options.keep_order(keys)
