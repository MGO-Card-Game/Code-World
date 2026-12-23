extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const MapEvents = preload("res://scripts/shared/rules/map_events.gd")
const Treasure = preload("res://scripts/shared/rules/treasure.gd")
const Shop = preload("res://scripts/shared/rules/shop.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Encounters = preload("res://scripts/shared/rules/encounters.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const Traps = preload("res://scripts/shared/rules/traps.gd")


static func settle_tile_debt(state: Dictionary, result: Variant, data: Dictionary) -> bool:
	if result is Dictionary:
		return resolve_tile(state, state.map.tiles[result.resolveTile], result.get("checkEncounter", false), data)
	return true


static func resolve_tile(state: Dictionary, tile: Dictionary, check_encounter: bool, data: Dictionary) -> bool:
	var player: Dictionary = state.players[State.landing_player_id(state)]
	if Traps.trigger(state, player, tile, data) and state.get("pendingHands", {}).has(player.id):
		# 超限取舍先于相遇和原格。保留太空步等移动原本的相遇规则。
		state.phase = {"kind":"resolveTile", "tileIndex":tile.id, "checkEncounter":check_encounter}
		return true
	if check_encounter and not tile.get("safeZone", false):
		var opponents := []
		for other: Dictionary in state.players.values():
			if other.id != player.id and other.position == player.position \
					and not State.finished(state, other.id) and other.id not in state.unavailablePlayerIds:
				opponents.append(other.id)
		if opponents.size() == 1:
			Encounters.start_encounter_decision(state, player, state.players[opponents[0]], tile.id, data)
			return true
		if opponents.size() > 1:
			state.phase = {"kind": "encounterChoice", "choice": {"challengerId": player.id, "opponentIds": opponents, "tileIndex": tile.id}}
			State.add_history(state, "%s遇到多名旅者，需要选择一名对手。" % player.name, {}, data.limits.history)
			return true
	state.phase = {"kind": "turnComplete"}
	match tile.type:
		"battle", "elite", "boss":
			return Pve.encounter(state, player, tile, data)
		"treasure":
			return Treasure.open_treasure(state, player, tile, data)
		"event":
			return MapEvents.new(state, data).resolve_random_map_event(player, tile.region)
		"blessing":
			_resolve_blessing(state, player, tile, data)
		"shop":
			state.phase = {"kind": "shop", "shop": Shop.roll_shop_stock(state, player, data)}
			State.add_history(state, "%s走进「%s」，货架已经摆好。" % [player.name, tile.label], {}, data.limits.history)
		"forge":
			state.phase = {"kind": "forge", "forge": {"playerId": player.id, "tileIndex": tile.id, "resaleId": state.nextEventId}}
			State.add_history(state, "%s走进「%s」。" % [player.name, tile.label], {}, data.limits.history)
		"start", "gate":
			State.add_history(state, "%s来到「%s」。" % [player.name, tile.label], {}, data.limits.history)
		"spring":
			state.phase = {"kind": "springRoll"}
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


static func roll_spring(state: Dictionary, data: Dictionary) -> bool:
	if state.phase.kind != "springRoll":
		return false
	var player: Dictionary = state.players[State.landing_player_id(state)]
	var spring: Dictionary = data.limits.springHealing
	var face := State.roll_die(state, spring.sides)
	var before: int = player.hp
	var healed := mini(face + int(spring.bonus), int(player.maxHp) - before)
	State.emit(state, {"type": "springRolled", "playerId": player.id, "value": face, "sides": spring.sides})
	if healed > 0:
		player.hp += healed
		State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": before,
			"to": player.hp, "maxHp": player.maxHp, "reason": "spring"})
	var result := "恢复了 %d 点生命" % healed if healed > 0 else "生命已满"
	State.add_history(state, "%s在泉水掷出 %d，%s。" % [player.name, face, result], {}, data.limits.history)
	state.phase = {"kind": "turnComplete"}
	return true


static func _resolve_blessing(state: Dictionary, player: Dictionary, tile: Dictionary, data: Dictionary) -> void:
	var line: String
	if Blessings.has_free_blessing_slot(player):
		var notice := {"playerId": player.id, "tileLabel": tile.label}
		if not state.lastEvents.is_empty():
			notice.revealAfterEventId = state.lastEvents.back().id
		var item := Blessings.grant_random_blessing(state, player, data)
		if item.is_empty():
			line = "%s来到「%s」，但赐福内容尚未配置。" % [player.name, tile.label]
		else:
			notice.blessing = item
			state.phase = {"kind": "blessingReward", "notice": notice}
			line = "%s在「%s」获得永久赐福：%s。" % [player.name, tile.label, data.blessings[item.kind].name]
	else:
		var offered := Blessings.draw_random_blessing(state, Blessings.owned_kinds(player), data)
		if offered.is_empty():
			line = "%s来到「%s」，但没有可更换的新赐福。" % [player.name, tile.label]
		else:
			state.phase = {"kind": "blessingChoice", "choice": {"source": "tile", "winnerId": player.id,
				"offered": offered, "tileIndex": tile.id, "tileLabel": tile.label}}
			line = "%s在「%s」发现%s，但赐福槽位已满，需要决定是否更换。" % [player.name, tile.label, data.blessings[offered.kind].name]
	State.add_history(state, line, {}, data.limits.history)
