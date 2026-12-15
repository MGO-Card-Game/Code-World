extends RefCounted

static func make_state() -> Dictionary:
	var progress := {}
	for region: String in ["foothill", "mountainside", "summit"]:
		progress[region] = {"laps": 0, "eliteVictories": 0, "bossKeyPurchased": false,
			"openedTreasureTileIds": [], "bossDefeated": false}
	var hero_progress := progress.duplicate(true)
	hero_progress.foothill.laps = 1
	return {
		"players": {
			"player1": {"id": "player1", "name": "青岚", "hp": 16, "maxHp": 18, "gold": 70, "baseAttack": 4, "baseDefense": 2,
				"color": "#42cc88", "position": 0, "stageProgress": hero_progress, "statPurchases": 0,
				"equipment": [], "blessings": [],
				"scrolls": [{"instanceId": "s-1", "kind": "plunder"}, {"instanceId": "s-2", "kind": "remoteDice"}]},
			"player2": {"id": "player2", "name": "白石", "hp": 15, "maxHp": 18, "gold": 50, "baseAttack": 4, "baseDefense": 2,
				"color": "#cca144", "position": 1, "stageProgress": progress, "statPurchases": 0,
				"scrolls": [], "equipment": [], "blessings": []},
		},
		"activePlayerId": "player1", "turnOrder": ["player1", "player2"], "unavailablePlayerIds": [],
		"playerDerived": {
			"player1": {"attack": 4, "defense": 2, "blessingCapacity": 1, "movementSides": 6, "movementDiceCount": 1},
			"player2": {"attack": 4, "defense": 2, "blessingCapacity": 1, "movementSides": 6, "movementDiceCount": 1},
		},
		"turn": 3, "phase": {"kind": "awaitingRoll"}, "message": {"text": "准备登山"},
		"startingPlayerId": "player1", "rngSeed": 42, "nextInstanceId": 6, "nextEventId": 1, "history": [],
		"viewerPlayableScrollIds": {"map": ["s-1", "s-2"]}, "lastEvents": [],
		"map": {"seed": 42, "columns": 12, "regions": [
			{"id": "foothill", "name": "山脚", "startIndex": 0, "endIndex": 31, "entryIndex": 1, "gateIndex": 0,
				"bossEnemyId": "banditChief", "requirements": [{"type": "laps", "target": 2, "label": "山脚环数"}]},
			{"id": "mountainside", "name": "山腰", "startIndex": 32, "endIndex": 63, "entryIndex": 33, "gateIndex": 32,
				"bossEnemyId": "frostFang", "requirements": []},
		], "tiles": [
			{"id": 0, "region": "foothill", "type": "gate", "label": "关门"},
			{"id": 1, "region": "foothill", "type": "start", "label": "营地"},
			{"id": 32, "region": "mountainside", "type": "gate", "label": "山腰关门"},
		]},
	}
