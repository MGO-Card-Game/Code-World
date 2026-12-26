extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Weighted = preload("res://scripts/shared/rules/content/weighted.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const Rewards = preload("res://scripts/shared/rules/rewards.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")


static func open_treasure(state: Dictionary, player: Dictionary, tile: Dictionary, data: Dictionary) -> bool:
	var opened: Array = player.stageProgress[tile.region].openedTreasureTileIds
	# 每次真正开箱只判一次伏击。保留首次档位，直到胜利才登记已领取。
	var ambush: Dictionary = data.treasure.ambush
	if State.next_random(state) < ambush.chance:
		return Pve.start_battle(state, player, "pve", ambush.enemyId, data,
			{"stageId": tile.region, "tileIndex": tile.id, "treasureLabel": tile.label})
	var notice := {"playerId": player.id, "tileLabel": tile.label, "empty": false, "rewards": []}
	if not state.lastEvents.is_empty():
		notice.revealAfterEventId = state.lastEvents.back().id
	var outcome := Weighted.pick_weighted(state, data.treasure.outcomes)
	var tier: String = data.rarity.sources.repeatTreasure
	if tile.id not in opened:
		opened.append(tile.id)
		tier = data.rarity.sources.firstTreasure
	var gold := 0
	if outcome in ["gold", "combo", "jackpot"]:
		var base_gold: int = data.economy.treasureJackpotGold if outcome == "jackpot" else data.economy.treasureGold
		gold = Economy.grant_gold(state, player, base_gold, "treasure", data)
		if gold > 0:
			var amount := "%d 金币" % gold
			notice.rewards.append({"source": "treasure", "resourceType": "gold", "name": amount})
	var item := outcome
	if outcome == "combo":
		item = "scroll" if State.roll_die(state, data.limits.resourceDie) == data.limits.scrollFace else "equipment"
	var bonus := Blessings.bonus_treasure_equipment(player, data)
	var reward := {}
	if item == "scroll":
		reward = Resources.grant_scroll(state, player, data, "", tier)
	elif item == "equipment":
		var resume := {"kind": "showTreasureReward", "notice": notice}
		if bonus > 0:
			resume = {"kind": "continueTreasureReward", "remaining": bonus, "tier": tier, "notice": notice}
		reward = Resources.grant_equipment(state, player, data, Resources.pick_equipment(state, data, tier), resume)
		if reward.is_empty():
			return false
	if not reward.is_empty():
		notice.rewards.append(Resources.notice_item(reward, "treasure"))
	_announce_haul(state, player, tile, gold, reward, data)
	if reward.get("pendingEquipmentChoice", false):
		return true
	return Rewards.grant_treasure_equipment_reward(state, player, bonus, tier, notice, data)


static func _announce_haul(state: Dictionary, player: Dictionary, tile: Dictionary, gold: int, reward: Dictionary, data: Dictionary) -> void:
	var haul: String = reward.get("name", "")
	if gold > 0:
		haul += ("" if haul.is_empty() else "和") + "%d 金币" % gold
	State.add_history(state, "%s打开「%s」，获得%s。" % [player.name, tile.label, haul], {}, data.limits.history)
