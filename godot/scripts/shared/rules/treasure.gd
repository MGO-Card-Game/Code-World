extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Weighted = preload("res://scripts/shared/rules/content/weighted.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const Rewards = preload("res://scripts/shared/rules/rewards.gd")


static func open_treasure(state: Dictionary, player: Dictionary, tile: Dictionary, data: Dictionary) -> bool:
	var opened: Array = player.stageProgress[tile.region].openedTreasureTileIds
	var notice := {"playerId": player.id, "tileLabel": tile.label, "empty": false, "rewards": []}
	if not state.lastEvents.is_empty():
		notice.revealAfterEventId = state.lastEvents.back().id
	var outcome := Weighted.pick_weighted(state, data.treasure.outcomes)
	if outcome == "empty":
		notice.empty = true
		State.add_history(state, "%s翻遍「%s」，这一趟什么都没剩下。" % [player.name, tile.label], {}, data.limits.history)
		state.phase = {"kind": "treasureReward", "notice": notice}
		return true
	var tier: String = data.rarity.sources.repeatTreasure
	if tile.id not in opened:
		opened.append(tile.id)
		tier = data.rarity.sources.firstTreasure
	var gold := 0
	if outcome in ["gold", "combo"]:
		gold = Economy.grant_gold(state, player, data.economy.treasureGold, "treasure", data)
		if gold > 0:
			var amount := "%d 金币" % gold
			notice.rewards.append({"source": "treasure", "resourceType": "gold", "name": amount, "publicName": amount})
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
	var private_name: String = reward.get("name", "")
	var public_name: String = reward.get("publicName", "")
	if gold > 0:
		var coins := "%d 金币" % gold
		var suffix := coins if reward.is_empty() else "和" + coins
		private_name += suffix
		public_name += suffix
	var line := "%s打开「%s」，获得%s。" % [player.name, tile.label, private_name]
	var public_line := "%s打开「%s」，获得%s。" % [player.name, tile.label, public_name]
	State.add_history(state, line, Resources.reward_secret(player, line, public_line), data.limits.history)
