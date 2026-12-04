extends RefCounted

const State = preload("res://scripts/rules/state.gd")
const Pve = preload("res://scripts/rules/pve.gd")
const Handlers = preload("res://scripts/rules/handlers.gd")


static func settle_tile_debt(state: Dictionary, result: Variant, data: Dictionary) -> bool:
	if result is Dictionary:
		return resolve_tile(state, state.map.tiles[result.resolveTile], result.get("checkEncounter", false), data)
	return true


static func resolve_tile(state: Dictionary, tile: Dictionary, check_encounter: bool, data: Dictionary) -> bool:
	var player: Dictionary = state.players[state.activePlayerId]
	if check_encounter and not tile.get("safeZone", false):
		for other: Dictionary in state.players.values():
			if other.id != player.id and other.position == player.position and other.id not in state.unavailablePlayerIds:
				return Handlers.reject(state, Handlers.Registry.rejection("Unsupported player encounter"))
	state.phase = {"kind": "turnComplete"}
	match tile.type:
		"battle", "elite", "boss":
			return Pve.encounter(state, player, tile, data)
		"start", "gate":
			State.add_history(state, "%s来到「%s」。" % [player.name, tile.label], {}, data.limits.history)
		"spring":
			var before: int = player.hp
			var healed := mini(data.limits.springHealing, int(player.maxHp) - before)
			player.hp += healed
			if healed:
				State.emit(state, {"type":"playerHpChanged", "playerId":player.id, "from":before,
					"to":player.hp, "maxHp":player.maxHp, "reason":"spring"})
			State.add_history(state, "%s在泉水恢复了 %d 点生命。" % [player.name, healed], {}, data.limits.history)
		"tunnel":
			for other: Dictionary in state.map.tiles:
				if other.type == "tunnel" and other.id != tile.id:
					player.position = other.id
					State.emit(state, {"type": "playerMoved", "playerId": player.id, "from": tile.id, "to": other.id})
					State.add_history(state, "%s穿过「%s」，从另一端出口抵达了「%s」。" % [player.name, tile.label, other.label], {}, data.limits.history)
					return true
			State.add_history(state, "%s进入「%s」，却没有找到另一端出口。" % [player.name, tile.label], {}, data.limits.history)
		_:
			return Handlers.reject(state, Handlers.Registry.rejection("Unsupported tile: " + str(tile.type)))
	return true
