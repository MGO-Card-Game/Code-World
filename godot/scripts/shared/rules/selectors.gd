extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Progress = preload("res://scripts/shared/data/equipment_progress.gd")
const Traps = preload("res://scripts/shared/rules/traps.gd")


static func bonus(player: Dictionary, type: String, target: String, data: Dictionary, battle_hp := -1) -> int:
	var total := 0
	for item: Dictionary in player.equipment:
		var definition: Dictionary = data.equipment[item.kind]
		total += _sum(definition.get("modifiers", []), type, target)
		if type == "statBonus" and target == "attack" and definition.category == "weapon":
			total += int(item.get("lakeAttackBonus", 0))
		var level := Progress.level(item, data)
		if level > 0:
			total += level * _sum([data.forge.enhancements[definition.category]], type, target)
		var effects: Dictionary = definition.get("effects", {})
		if effects.has("modifiers"):
			var context := {"player": player, "item": item, "ownMaxHp": player.maxHp,
				"ownHp": battle_hp if battle_hp >= 0 else player.hp}
			var result := Handlers.dispatch_effect(effects.modifiers, context, data)
			# Battle entry validates the complete equipment before mutating state.
			if result.ok:
				total += _sum(result.value, type, target)
	for blessing: Dictionary in player.blessings:
		total += _sum(data.blessings[blessing.kind].get("modifiers", []), type, target)
	if type == "diceCount" and target == "attack":
		total += Blessings.attack_dice_bonus(player, data)
	if type == "statBonus":
		for penalty: Dictionary in player.get("timedStatPenalties", []):
			total -= maxi(0, int(penalty.get(target, 0)))
	return total


static func _sum(modifiers: Array, type: String, target: String) -> int:
	var value := 0
	for modifier: Dictionary in modifiers:
		if modifier.type == type and modifier.get("stat", modifier.get("die", "")) == target:
			value += int(modifier.value)
	return value


## 只统计已经入手的牌。交易、交付和超限弃牌都无需维护另一份状态。
static func held_attack_penalty(player: Dictionary, data: Dictionary) -> int:
	var loss := 0
	for card: Dictionary in player.get("scrolls", []):
		if not card.get("hidden", false):
			loss += int(data.scrolls.get(card.get("kind", ""), {}).get("heldAttackPenalty", 0))
	return loss


static func combat_stat(player: Dictionary, stat: String, data: Dictionary, battle_hp := -1) -> int:
	var base: int = player.baseAttack if stat == "attack" else player.baseDefense
	var loss := held_attack_penalty(player, data) if stat == "attack" else 0
	return maxi(0, base + bonus(player, "statBonus", stat, data, battle_hp) - loss)


static func pvp_hp_transfer_amount(winner: Dictionary, loser: Dictionary, data: Dictionary) -> int:
	return maxi(0, mini(int(data.limits.hpTransfer), mini(winner.maxHp - winner.hp, loser.hp - 1)))


static func can_retreat(battle: Dictionary) -> bool:
	return battle.get("kind") in ["pve", "boss"] and battle.get("choiceA", {}).get("status") == "pending"


## 返回骰数与面数。固定规格优先于所有增减，步数修正留给移动结算。
static func movement_dice(player: Dictionary, data: Dictionary) -> Vector2i:
	for effect: Dictionary in Blessings.effects(player, data):
		if effect.type == "fixedMovementDice":
			return Vector2i(effect.count, effect.sides)
	var count := maxi(1, 1 + bonus(player, "diceCount", "movement", data))
	var sides := maxi(data.limits.minimumDie, int(data.limits.movementDie) + bonus(player, "dieSides", "movement", data))
	return Vector2i(count, sides)


static func derived(player: Dictionary, data: Dictionary) -> Dictionary:
	var movement := movement_dice(player, data)
	return {
		"attack": combat_stat(player, "attack", data),
		"defense": combat_stat(player, "defense", data),
		"blessingCapacity": Blessings.blessing_capacity(player),
		"movementSides": movement.y,
		"movementDiceCount": movement.x,
	}


static func enemy_modifiers(battle: Dictionary, data: Dictionary) -> Array:
	var enemy: Dictionary = data.enemies[battle.enemyId]
	var modifiers: Array = enemy.get("modifiers", []).duplicate()
	if battle.has("enemyAffix"):
		modifiers.append_array(data.eliteBaseModifiers)
		modifiers.append_array(data.affixes[battle.enemyAffix].modifiers)
	return modifiers


static func enemy_die_sides_bonus(battle: Dictionary, die: String, data: Dictionary) -> int:
	return _sum(enemy_modifiers(battle, data), "dieSides", die)


static func enemy_dice_count_bonus(battle: Dictionary, die: String, data: Dictionary) -> int:
	return _sum(enemy_modifiers(battle, data), "diceCount", die)


static func battle_has_elite_enemy(battle: Dictionary, data: Dictionary) -> bool:
	return data.enemies.get(battle.get("enemyId", ""), {}).get("tier") == "elite"


static func enemy_stats(battle: Dictionary, data: Dictionary) -> Dictionary:
	var enemy: Dictionary = data.enemies[battle.enemyId]
	var modifiers := enemy_modifiers(battle, data)
	var revived: bool = battle.get("enemyPhase", 1) == 2
	if revived:
		enemy = enemy.revival
	var title: String = enemy.name
	if battle.has("enemyAffix"):
		title = str(data.affixes[battle.enemyAffix].name) + title
	# 复活生命按新形态指定值，沿用同一词条的攻防和骰面修正。
	return {"name":title, "maxHp":int(enemy.maxHp) + (0 if revived else _sum(modifiers, "maxHp", "")),
		"attack":int(enemy.attack) + _sum(modifiers, "statBonus", "attack"),
		"defense":int(enemy.defense) + _sum(modifiers, "statBonus", "defense")}


## 普通掷骰、自选落点预览与提交共用同一套保底和惩罚，不在预览时取随机数。
static func movement_roll_spec(player: Dictionary, stats: Dictionary, data: Dictionary) -> Dictionary:
	var spec := {"ok": true, "minimumRoll": 1, "movementSides": stats.movementSides}
	var forced := player.has("forcedMovementRoll")
	if not forced:
		for item: Dictionary in player.equipment:
			var hooks: Dictionary = data.equipment[item.kind].get("effects", {})
			if hooks.has("beforeMovementRoll"):
				var result := Handlers.dispatch_effect(hooks.beforeMovementRoll, spec, data)
				if not result.ok:
					return result
		spec.minimumRoll = mini(stats.movementSides, spec.minimumRoll)
	spec.penalty = maxi(0, player.get("nextMovementRollPenalty", 0))
	if Blessings.chooses_movement_roll(player, data):
		var low: int = player.forcedMovementRoll if forced else stats.movementDiceCount * spec.minimumRoll
		var high: int = player.forcedMovementRoll if forced else stats.movementDiceCount * stats.movementSides
		spec.choice = {"minSteps": maxi(1, low - spec.penalty), "maxSteps": maxi(1, high - spec.penalty)}
	return spec


static func exclusive_movement(player: Dictionary, data: Dictionary) -> bool:
	for item: Dictionary in player.equipment:
		if data.equipment[item.kind].get("effects", {}).get("exclusiveMovement", false):
			return true
	return false


static func movement_roll_blocked(state: Dictionary, data: Dictionary) -> bool:
	return state.get("usedMovementScroll", false) and exclusive_movement(state.players[state.activePlayerId], data)


static func movement_scroll_blocked(state: Dictionary, data: Dictionary) -> bool:
	# 跳过、放弃和被替代的移动骰都没有实际投掷。
	return state.has("lastMovementRoll") and exclusive_movement(state.players[state.activePlayerId], data)


## 出牌提示和实际选人使用同一组条件，独自登山时不会消耗没有目标的卷轴。
static func scroll_targets(state: Dictionary, player: Dictionary, effect: Dictionary) -> Array:
	var candidates := []
	for id: String in state.turnOrder:
		if State.finished(state, id) or (id == player.id and not effect.get("allowSelf", false)):
			continue
		var other: Dictionary = state.players[id]
		match effect.apply.type:
			"startPvpBattle":
				if id in state.unavailablePlayerIds: continue
			"stealRandomScroll", "forceDiscardScroll":
				if other.scrolls.is_empty(): continue
			"swapPositions":
				if state.map.tiles[other.position].region != state.map.tiles[player.position].region: continue
		candidates.append(id)
	return candidates


static func playable_map_scrolls(state: Dictionary, data: Dictionary) -> Array:
	var player: Dictionary = state.players[state.activePlayerId]
	var ids := playable_scrolls(player, "map", {}, data)
	var blocked := movement_scroll_blocked(state, data)
	var trap_slots := -1
	for card: Dictionary in player.scrolls:
		if card.instanceId not in ids: continue
		if blocked and Catalog.is_movement_scroll(card.kind):
			ids.erase(card.instanceId)
			continue
		for effect: Dictionary in data.scrolls[card.kind].effects:
			if effect.type == "targetPlayer" and scroll_targets(state, player, effect).is_empty():
				ids.erase(card.instanceId)
			if effect.type == "placeTrap":
				# 所有放置牌共享本区的空格，一次刷新只检查一次。
				if trap_slots < 0:
					trap_slots = Traps.targets(state, player).size()
				if trap_slots == 0:
					ids.erase(card.instanceId)
	return ids


static func playable_scrolls(player: Dictionary, timing: String, battle: Dictionary, data: Dictionary,
		rejections: Dictionary = {}) -> Array:
	var playable := []
	for item: Dictionary in player.equipment:
		if timing in data.equipment[item.kind].get("effects", {}).get("blockedScrollTimings", []):
			return playable
	for card: Dictionary in player.scrolls:
		var definition: Dictionary = data.scrolls[card.kind]
		if timing not in definition.timings:
			continue
		if not weapon_restriction(player, definition, data).is_empty():
			continue
		if definition.has("usableAgainst") and not battle.is_empty():
			var id: String = definition.usableAgainst.handler
			var result := Handlers.registry.dispatch(id, [battle, data], data)
			if not result.ok:
				rejections[card.instanceId] = result
				continue
			if not result.value:
				continue
		playable.append(card.instanceId)
	return playable


static func requires_weapon(definition: Dictionary) -> bool:
	return not definition.effects.is_empty() and definition.effects[0].type == "weaponThrow"


## 选牌、提交与界面提示共用同一条件，包括铭刻生成的临时副本。
static func weapon_restriction(player: Dictionary, definition: Dictionary, data: Dictionary) -> String:
	if requires_weapon(definition) and Progress.weapon(player, data).is_empty():
		return definition.name + "需要装备武器"
	if definition.get("requiresUnarmed", false) and not Progress.weapon(player, data).is_empty():
		return definition.name + "仅在未装备武器时可用"
	return ""
