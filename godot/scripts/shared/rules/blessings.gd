extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Random = preload("res://scripts/shared/rules/random.gd")
const Weighted = preload("res://scripts/shared/rules/content/weighted.gd")


static func effects(player: Dictionary, data: Dictionary) -> Array:
	var result := []
	for blessing: Dictionary in player.get("blessings", []):
		result.append_array(data.blessings[blessing.kind].get("effects", []))
	return result


static func apply_blessing_combat_roll(player: Dictionary, modifiers: Dictionary, data: Dictionary) -> void:
	for effect: Dictionary in effects(player, data):
		if effect.type == "minimumCombatRoll":
			modifiers.minimumRoll = maxi(modifiers.minimumRoll, effect.value)


static func _attack_only(scroll: Dictionary) -> bool:
	# 仅限进攻时机。力量药剂同样是攻击牌，但带治疗效果。
	return scroll.timings == ["beforeAttackRoll"] and not scroll.effects.any(func(effect): return effect.type == "heal")


static func grant_attack_scrolls(state: Dictionary, player: Dictionary, data: Dictionary, grant: Callable) -> void:
	for effect: Dictionary in effects(player, data):
		if effect.type != "randomAttackScroll":
			continue
		var pool: Array = data.pools.scrolls.filter(func(kind: String) -> bool:
			return _attack_only(data.scrolls[kind]))
		if not pool.is_empty():
			grant.call(pool[Random.index(state, pool.size())])


static func attack_dice_bonus(player: Dictionary, data: Dictionary) -> int:
	var bonus := 0
	for effect: Dictionary in effects(player, data):
		if effect.type != "combatScrollAttackDice":
			continue
		var count := 0
		for card: Dictionary in player.scrolls:
			# 公开手牌按实际类型计算，缺少种类的占位牌不参与加成。
			if card.get("hidden", false):
				continue
			var timings: Array = data.scrolls[card.kind].timings
			if "beforeAttackRoll" in timings or "beforeDefenseRoll" in timings:
				count += 1
		if count >= int(effect.threshold):
			bonus += 1 + (count - int(effect.threshold)) / int(effect.step)
	return bonus


static func chooses_movement_roll(player: Dictionary, data: Dictionary) -> bool:
	for effect: Dictionary in effects(player, data):
		if effect.type == "chooseMovementRoll":
			return true
	return false


static func guaranteed_initiative(player: Dictionary, data: Dictionary) -> bool:
	for effect: Dictionary in effects(player, data):
		if effect.type == "guaranteedInitiative":
			return true
	return false


static func respawns_in_place_on_defeat(player: Dictionary, data: Dictionary) -> bool:
	for effect: Dictionary in effects(player, data):
		if effect.type == "respawnInPlaceOnDefeat":
			return true
	return false


static func bonus_pve_victory_scrolls(player: Dictionary, data: Dictionary) -> int:
	var count := 0
	for effect: Dictionary in effects(player, data):
		if effect.type == "extraPveVictoryScroll":
			count += int(effect.count)
	return count


static func blessing_capacity(player: Dictionary) -> int:
	var capacity := 1
	for progress: Dictionary in player.stageProgress.values():
		capacity += int(progress.bossDefeated)
	return capacity


static func has_free_blessing_slot(player: Dictionary) -> bool:
	return player.blessings.size() < blessing_capacity(player)


static func bonus_treasure_equipment(player: Dictionary, data: Dictionary) -> int:
	var count := 0
	for effect: Dictionary in effects(player, data):
		if effect.type == "extraTreasureEquipment":
			count += int(effect.count)
	return count


static func draw_random_blessing(state: Dictionary, excluded: Array, data: Dictionary) -> Dictionary:
	var entries := []
	for kind: String in data.pools.blessings:
		var info: Dictionary = data.blessings[kind]
		if info.get("enabled", true) and kind not in excluded:
			entries.append([kind, info.weight])
	if entries.is_empty():
		return {}
	var kind := Weighted.pick_weighted(state, entries)
	return {"kind": kind, "instanceId": State.make_instance_id(state, "blessing")}


static func owned_kinds(player: Dictionary) -> Array:
	return player.blessings.map(func(item: Dictionary) -> String: return item.kind)


static func grant_random_blessing(state: Dictionary, player: Dictionary, data: Dictionary) -> Dictionary:
	if not has_free_blessing_slot(player):
		return {}
	var item := draw_random_blessing(state, owned_kinds(player), data)
	if not item.is_empty() and accept_drawn_blessing(state, player, item, data):
		return item
	return {}


static func accept_drawn_blessing(state: Dictionary, player: Dictionary, item: Dictionary, data: Dictionary) -> bool:
	if not has_free_blessing_slot(player):
		return false
	apply_blessing(state, player, item, data)
	State.emit(state, {"type": "blessingGranted", "playerId": player.id, "instanceId": item.instanceId, "kind": item.kind})
	return true


static func apply_blessing(state: Dictionary, player: Dictionary, item: Dictionary, data: Dictionary) -> void:
	player.blessings.append(item)
	_change_max_hp(state, player, item, true, data)


static func remove_blessing(state: Dictionary, player: Dictionary, item: Dictionary, data: Dictionary) -> void:
	_change_max_hp(state, player, item, false, data)


static func detach_blessing(state: Dictionary, player: Dictionary, data: Dictionary, instance_id: Variant = null) -> Dictionary:
	for i in player.blessings.size():
		var item: Dictionary = player.blessings[i]
		if instance_id == null or item.instanceId == instance_id:
			player.blessings.remove_at(i)
			remove_blessing(state, player, item, data)
			return item
	return {}


static func _change_max_hp(state: Dictionary, player: Dictionary, item: Dictionary, adding: bool, data: Dictionary) -> void:
	var bonus := 0
	for modifier: Dictionary in data.blessings[item.kind].modifiers:
		if modifier.type == "maxHp":
			bonus += int(modifier.value)
	if bonus == 0:
		return
	var maximum: int = player.maxHp
	var hp: int = player.hp
	player.maxHp += bonus if adding else -bonus
	player.hp = mini(player.maxHp, hp + bonus if adding else hp)
	State.emit(state, {"type": "maxHpChanged", "playerId": player.id, "from": maximum, "to": player.maxHp})
	if hp != player.hp:
		State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": hp, "to": player.hp,
			"maxHp": player.maxHp, "reason": "blessing"})
