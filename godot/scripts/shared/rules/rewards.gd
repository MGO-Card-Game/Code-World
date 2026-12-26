extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const BoardMap = preload("res://scripts/shared/rules/map.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const Growth = preload("res://scripts/shared/rules/growth.gd")
const Random = preload("res://scripts/shared/rules/random.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")


## 伏击胜利替代开箱。卷轴一次入手，先处理固定防具，再延续宝物猎人的装备取舍。
static func grant_ambush_reward(state: Dictionary, player: Dictionary, battle: Dictionary, enemy_name: String,
		ended: Dictionary, data: Dictionary) -> bool:
	var config: Dictionary = data.treasure.ambush
	var pool: Array = data.pools.scrolls.filter(func(id): return data.scrolls[id].rarity == config.scrollRarity)
	if pool.is_empty():
		return Handlers.reject(state, Handlers.Registry.rejection("宝箱伏击缺少指定品质的卷轴"))
	var opened: Array = player.stageProgress[battle.stageId].openedTreasureTileIds
	var tier: String = data.rarity.sources.repeatTreasure
	if battle.tileIndex not in opened:
		opened.append(battle.tileIndex)
		tier = data.rarity.sources.firstTreasure
	var notice := {"playerId":player.id, "tileLabel":battle.treasureLabel, "enemyName":enemy_name, "empty":false,
		"revealAfterEventId":state.lastEvents.back().id, "rewards":[]}
	var coins := Economy.grant_gold(state, player, config.gold, "treasure", data)
	notice.rewards.append({"source":"ambush", "resourceType":"gold", "name":"%d 金币" % coins})
	var scroll := Resources.grant_scroll(state, player, data, pool[Random.index(state, pool.size())])
	notice.rewards.append(Resources.notice_item(scroll, "ambush"))
	var stage := Economy.stage_rewards(battle.stageId, data)
	for i in Blessings.bonus_pve_victory_scrolls(player, data):
		var extra := Resources.grant_scroll(state, player, data, "", stage.battleScroll)
		notice.rewards.append(Resources.notice_item(extra, "warTycoon"))
		State.add_history(state, "%s因战争财阀获得「%s」。" % [player.name, extra.name], {}, data.limits.history)
	var bonus := Blessings.bonus_treasure_equipment(player, data)
	var resume := {"kind":"continueTreasureReward", "remaining":bonus, "tier":tier, "notice":notice}
	var gear := Resources.grant_equipment(state, player, data, config.equipment, resume)
	if gear.is_empty():
		return false
	notice.rewards.append(Resources.notice_item(gear, "ambush"))
	ended.note = "%s击败%s，战利品为 %d 金币、「%s」和「%s」。" % [player.name, enemy_name, coins, scroll.name, gear.name]
	State.add_history(state, ended.note, {}, data.limits.history)
	if gear.get("pendingEquipmentChoice", false):
		return true
	return grant_treasure_equipment_reward(state, player, bonus, tier, notice, data)


static func grant_treasure_equipment_reward(state: Dictionary, player: Dictionary, remaining: int, tier: String,
		notice: Dictionary, data: Dictionary) -> bool:
	if remaining <= 0:
		state.phase = {"kind": "turnComplete"} if notice.is_empty() else {"kind": "treasureReward", "notice": notice}
		return true
	var resume := {"kind": "turnComplete"} if notice.is_empty() else {"kind": "showTreasureReward", "notice": notice}
	if remaining > 1:
		resume = {"kind": "grantTreasureEquipment", "remaining": remaining - 1, "tier": tier}
		if not notice.is_empty():
			resume.kind = "continueTreasureReward"
			resume.notice = notice
	var kind := Resources.pick_equipment(state, data, tier)
	var reward := Resources.grant_equipment(state, player, data, kind, resume)
	if reward.is_empty():
		return false
	if not notice.is_empty():
		notice.rewards.append(Resources.notice_item(reward, "blessing"))
	if not reward.get("pendingEquipmentChoice", false):
		if not grant_treasure_equipment_reward(state, player, remaining - 1, tier, notice, data):
			return false
	State.add_history(state, "%s因宝物猎人额外获得%s。" % [player.name, reward.name], {}, data.limits.history)
	return true


static func resume_after_equipment_choice(state: Dictionary, player: Dictionary, resume: Dictionary, data: Dictionary) -> Variant:
	match resume.kind:
		"turnComplete":
			state.phase = {"kind": "turnComplete"}
		"resolveTile":
			return {"resolveTile": resume.tileIndex}
		"grantTreasureEquipment", "continueTreasureReward":
			return grant_treasure_equipment_reward(state, player, resume.remaining, resume.tier, resume.get("notice", {}), data)
		"showTreasureReward":
			state.phase = {"kind": "treasureReward", "notice": resume.notice}
		"shop":
			state.phase = {"kind": "shop", "shop": resume.shop}
		"casino":
			state.phase = {"kind": "casino", "casino": resume.casino}
		_:
			return Handlers.reject(state, Handlers.Registry.rejection("Unsupported equipment resume: " + str(resume.kind)))
	return true


static func choose_equipment(state: Dictionary, replace_id: Variant, data: Dictionary) -> Variant:
	if state.phase.kind != "equipmentChoice":
		return false
	var choice: Dictionary = state.phase.choice
	var player: Dictionary = state.players[choice.playerId]
	var before: int = player.gold
	if not apply_equipment_choice(state, choice, replace_id, data):
		return false
	# 伏击可能连续取舍两件装备。每件都在进入下一次取舍前记下实际回收额。
	var notice: Dictionary = choice.resume.get("notice", {})
	if notice.has("enemyName") and choice.resume.kind in ["continueTreasureReward", "showTreasureReward"]:
		var reward: Dictionary = notice.rewards.back()
		reward.declined = replace_id == null or replace_id == ""
		reward.salvageGold = player.gold - before
	return resume_after_equipment_choice(state, player, choice.resume, data)


static func apply_equipment_choice(state: Dictionary, choice: Dictionary, replace_id: Variant, data: Dictionary) -> bool:
	if replace_id != null and replace_id is not String:
		return false
	var player: Dictionary = state.players[choice.playerId]
	var offered: Dictionary = choice.offered
	var info: Dictionary = data.equipment[offered.kind]
	if replace_id == null or replace_id == "":
		if choice.get("salvageOnDecline", true):
			var gold := Economy.salvage_equipment(state, player, offered, data)
			State.add_history(state, "%s放弃了%s，折算为 %d 金币。" % [player.name, info.name, gold], {}, data.limits.history)
		else:
			State.add_history(state, "%s放弃了%s，摊主不退钱。" % [player.name, info.name], {}, data.limits.history)
	else:
		var existing := {}
		for item: Dictionary in player.equipment:
			if item.instanceId == replace_id and data.equipment[item.kind].category == info.category:
				existing = item
				break
		if existing.is_empty() or Resources.remove_equipment_stats(state, player, existing.instanceId, data).is_empty():
			return false
		if choice.source == "reward":
			State.emit(state, {"type": "equipmentGranted", "playerId": player.id, "instanceId": offered.instanceId, "kind": offered.kind})
		if not Resources.apply_equipment_stats(state, player, offered, data):
			return false
		var gold := Economy.salvage_equipment(state, player, existing, data)
		State.add_history(state, "%s用%s替换了%s，旧装备折算为 %d 金币。" % [player.name, info.name, data.equipment[existing.kind].name, gold], {}, data.limits.history)
	return true


static func acknowledge_pve_reward(state: Dictionary) -> bool:
	if state.phase.kind != "pveReward":
		return false
	var notice: Dictionary = state.phase.notice
	if notice.get("statGrowth", false):
		var region := BoardMap.region_for_position(state.map, state.players[notice.playerId].position)
		state.phase = {"kind": "statGrowthChoice", "choice": {"playerId": notice.playerId, "stageId": region.id}}
	else:
		state.phase = {"kind": "turnComplete"}
	return true


static func acknowledge_treasure_reward(state: Dictionary) -> bool:
	if state.phase.kind != "treasureReward":
		return false
	state.phase = {"kind": "turnComplete"}
	return true


static func acknowledge_blessing_reward(state: Dictionary) -> bool:
	if state.phase.kind != "blessingReward":
		return false
	state.phase = {"kind": "turnComplete"}
	return true


static func choose_stat_growth(state: Dictionary, option: Variant, data: Dictionary) -> bool:
	if state.phase.kind != "statGrowthChoice":
		return false
	var player: Dictionary = state.players.get(state.phase.choice.playerId, {})
	if player.is_empty() or not Growth.apply_stat_growth(state, player, option, data):
		return false
	state.phase = {"kind": "turnComplete"}
	State.add_history(state, "%s选择了%s。" % [player.name, data.growth.stats[option].name], {}, data.limits.history)
	return true


static func choose_blessing(state: Dictionary, replace: Variant, replace_id: Variant, data: Dictionary) -> bool:
	if state.phase.kind != "blessingChoice" or replace is not bool:
		return false
	var choice: Dictionary = state.phase.choice
	if choice.source != "tile":
		return Handlers.reject(state, Handlers.Registry.rejection("Unsupported blessing source: " + str(choice.source)))
	var player: Dictionary = state.players[choice.winnerId]
	var offered: String = data.blessings[choice.offered.kind].name
	var previous_limit := Resources.Hand.limit(player, data)
	var line: String
	if replace:
		var removed := Blessings.detach_blessing(state, player, data, replace_id)
		if removed.is_empty() or not Blessings.accept_drawn_blessing(state, player, choice.offered, data):
			return false
		line = "%s放弃%s，在「%s」接纳了%s。" % [player.name, data.blessings[removed.kind].name, choice.tileLabel, offered]
	else:
		line = "%s保留当前赐福，%s的力量从「%s」消散。" % [player.name, offered, choice.tileLabel]
	State.add_history(state, line, {}, data.limits.history)
	state.phase = {"kind": "turnComplete"}
	if replace and Resources.Hand.limit(player, data) < previous_limit:
		Resources.Hand.settle_reduced_limit(state, player, data)
	return true
