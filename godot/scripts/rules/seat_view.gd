extends RefCounted

const State = preload("res://scripts/rules/game_state.gd")
const Catalog = preload("res://scripts/data/content_catalog.gd")


static func for_seat(state: Dictionary, viewer: String) -> Dictionary:
	if not state.players.has(viewer):
		return {}
	# The UI owns the returned dictionaries, including its copy of the map.
	var view := state.duplicate(true)
	view.playerDerived = {}
	for player: Dictionary in view.players.values():
		view.playerDerived[player.id] = State.derived(player)
		if player.id != viewer:
			player.scrolls = player.scrolls.map(func(card: Dictionary) -> Dictionary:
				return {"instanceId": card.instanceId, "hidden": true})
	var player: Dictionary = view.players[viewer]
	var phase: Dictionary = view.phase
	match phase.kind:
		"battle":
			var battle: Dictionary = phase.battle
			var enemy := Catalog.enemy_info(battle.enemyId)
			view.battleEnemy = {"name": enemy.name, "maxHp": enemy.maxHp, "attack": enemy.attack, "defense": enemy.defense}
			if viewer == battle.aPlayerId:
				view.viewerPlayableScrollIds = {
					"beforeAttackRoll": _playable(player, "beforeAttackRoll"),
					"beforeDefenseRoll": _playable(player, "beforeDefenseRoll"),
				}
			elif battle.choiceA.status != "pending":
				battle.choiceA = {"status": "submitted"}
		"pveReward":
			if phase.notice.playerId != viewer:
				for reward: Dictionary in phase.notice.rewards:
					reward.name = reward.publicName
		"awaitingRoll", "turnComplete":
			if viewer == state.activePlayerId:
				view.viewerPlayableScrollIds = {"map": _playable(player, "map")}
				var tile: Dictionary = state.map.tiles[player.position]
				if phase.kind == "turnComplete" and tile.type in ["gate", "start"]:
					view.canUseCampShop = true
				if phase.kind == "awaitingRoll" and tile.type == "gate" and State.boss_unlocked(player, State.region_at(state.map, player.position)):
					view.canOpenBossGate = true
	view.message = _log_entry(view.message, viewer)
	view.history = view.history.map(func(entry: Dictionary) -> Dictionary: return _log_entry(entry, viewer))
	for event: Dictionary in view.lastEvents:
		match event.type:
			"narration":
				event.text = _log_entry(event, viewer).text
				event.erase("secret")
			"scrollGranted":
				if event.playerId != viewer:
					event.erase("kind")
			"scrollTransferred":
				if viewer != event.fromId and viewer != event.toId:
					event.erase("kind")
	return view


static func _log_entry(entry: Dictionary, viewer: String) -> Dictionary:
	var secret: Dictionary = entry.get("secret", {})
	return {"text": secret.publicText if not secret.is_empty() and secret.owner != viewer else entry.text}


static func _playable(player: Dictionary, timing: String) -> Array:
	var result := []
	for card: Dictionary in player.scrolls:
		var info := Catalog.scroll_info(card.kind)
		if timing in info.timings and (timing == "map" or "eliteOnly" not in info.keywords):
			result.append(card.instanceId)
	return result
