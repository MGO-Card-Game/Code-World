extends RefCounted

## 地形在各次操作的快照之间共享。陷阱只写入对局草稿，格号用字符串以便 JSON 往返。
const BoardMap = preload("res://scripts/shared/rules/map.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const State = preload("res://scripts/shared/rules/state.gd")


static func can_place(state: Dictionary, player: Dictionary, target: Variant) -> bool:
	if typeof(target) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(target) or target != floor(target):
		return false
	var tiles: Array = state.map.tiles
	if target < 0 or target >= tiles.size():
		return false
	var tile: Dictionary = tiles[int(target)]
	return tile.region == tiles[player.position].region and tile.type not in ["start", "gate"] \
		and not state.get("traps", {}).has(str(int(target)))


## 客户端和旅程测试使用同一份候选。提交时仍按房主的最新状态重验。
static func targets(state: Dictionary, player: Dictionary) -> Array[int]:
	var region := BoardMap.region_for_position(state.map, player.position)
	var result: Array[int] = []
	for id in range(region.startIndex, region.endIndex + 1):
		if can_place(state, player, id):
			result.append(id)
	return result


static func place(state: Dictionary, player: Dictionary, card: Dictionary, target: Variant, data: Dictionary) -> bool:
	if not can_place(state, player, target):
		return false
	var index := int(target)
	if Resources.consume_scroll(state, player, card.instanceId).is_empty():
		return false
	var trap := {"kind":card.kind, "ownerId":player.id}
	state.get_or_add("traps", {})[str(index)] = trap
	State.emit(state, trap.merged({"type":"trapPlaced", "tileIndex":index}))
	State.add_history(state, "%s在第 %d 格「%s」放置了%s。" % [
		player.name, index, state.map.tiles[index].label, data.scrolls[card.kind].name], {}, data.limits.history)
	return true


## 仅在实际结算落点时调用。按配置组合效果，后续整理手牌、相遇和原格均由 Tiles 继续。
static func trigger(state: Dictionary, player: Dictionary, tile: Dictionary, data: Dictionary) -> bool:
	var key := str(int(tile.id))
	var traps: Dictionary = state.get("traps", {})
	if not traps.has(key):
		return false
	var trap: Dictionary = traps[key]
	traps.erase(key)
	if traps.is_empty():
		state.erase("traps")
	var info: Dictionary = data.scrolls[trap.kind]
	var effect: Dictionary = info.effects[0]
	State.emit(state, trap.merged({"type":"trapTriggered", "playerId":player.id, "tileIndex":tile.id}))
	var prefix := "%s踩中了%s的「%s」" % [player.name, state.players[trap.ownerId].name, info.name]
	if effect.has("hpLoss"):
		var before: int = player.hp
		player.hp = maxi(1, before - int(effect.hpLoss))
		if before != player.hp:
			State.emit(state, {"type":"playerHpChanged", "playerId":player.id, "from":before, "to":player.hp,
				"maxHp":player.maxHp, "reason":"trap"})
		State.add_history(state, "%s，失去 %d 点生命。" % [prefix, before - player.hp], {}, data.limits.history)
	if effect.has("movementPenalty"):
		player.nextMovementRollPenalty = int(player.get("nextMovementRollPenalty", 0)) + int(effect.movementPenalty)
		State.add_history(state, "%s下次移动骰总步数 −%d，累计 −%d。" % [
			player.name, effect.movementPenalty, player.nextMovementRollPenalty], {}, data.limits.history)
	if effect.has("grantScroll"):
		var reward := Resources.grant_scroll(state, player, data, effect.grantScroll, "", "trap")
		State.add_history(state, "%s，获得「%s」。" % [prefix, reward.name], {}, data.limits.history)
	if effect.get("skipMovement", false):
		player.skipNextMovement = {"reason":info.name}
		State.add_history(state, "%s，下回合跳过移动骰，仍可出牌和交易。" % prefix, {}, data.limits.history)
	return true
