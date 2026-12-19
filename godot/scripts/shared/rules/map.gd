extends RefCounted

const Random = preload("res://scripts/shared/rules/random.gd")
const Types = preload("res://scripts/shared/rules/types.gd")


static func generate_map(seed_value: int, rules: Dictionary) -> Dictionary:
	var seed32 := Random.normalize(seed_value)
	var layout := {"rngSeed": Random.normalize(seed32 ^ int(rules.layoutSalt))}
	var tunnels := {"rngSeed": Random.normalize(seed32 ^ int(rules.tunnelSalt))}
	var regions: Array = rules.regions.duplicate(true)
	var tiles := []
	for region: Dictionary in regions:
		var size := int(region.endIndex) - int(region.startIndex) + 1
		var types := _make_type_pool(rules, size - 2, layout)
		var next_type := 0
		for id in range(int(region.startIndex), int(region.endIndex) + 1):
			var tile := {"id": id, "region": region.id}
			if id == region.gateIndex:
				tile.merge({"type": "gate", "label": rules.fixedLabels[region.id].gate, "safeZone": true})
			elif id == region.entryIndex:
				tile.merge({"type": "start", "label": rules.fixedLabels[region.id].start, "safeZone": true})
			else:
				var kind: String = types[next_type]
				next_type += 1
				var labels: Array = rules.labels[region.id][kind]
				tile.type = kind
				tile.label = labels[Random.index(layout, labels.size())]
				if kind == "shop":
					tile.safeZone = true
			tiles.append(tile)
	if Random.unit(tunnels) < rules.tunnelChance:
		var region: Dictionary = regions[Random.index(tunnels, regions.size())]
		var candidates := tiles.filter(func(tile: Dictionary) -> bool: return tile.region == region.id and tile.type == "battle")
		for end in 2:
			var tile: Dictionary = candidates.pop_at(Random.index(tunnels, candidates.size()))
			tile.merge({"type": "tunnel", "label": rules.labels[region.id].tunnel[0], "safeZone": true}, true)
	# 独立抽取，保留同种子的原有道路、隧道配对与其他落点。
	# 先乘奇数打散相邻种子，避免小种子的首层总落在中段。
	var forges := {"rngSeed": Random.normalize(seed32 * int(rules.forgeSalt))}
	for region: Dictionary in regions:
		var battles := tiles.filter(func(tile: Dictionary) -> bool: return tile.region == region.id and tile.type == "battle")
		var forge: Dictionary = battles[Random.index(forges, battles.size())]
		forge.merge({"type": "forge", "label": rules.labels[region.id].forge[0], "safeZone": true}, true)
	return {"seed": seed32, "columns": rules.columns, "regions": regions, "tiles": tiles}


static func _make_type_pool(rules: Dictionary, capacity: int, rng: Dictionary) -> Array:
	var counts := {}
	var remaining := capacity - int(rules.expansionBattles)
	for quota: Dictionary in rules.quotas:
		counts[quota.type] = int(quota.min)
		remaining -= int(quota.min)
	for slot in remaining:
		var eligible: Array = rules.quotas.filter(func(q: Dictionary) -> bool: return counts[q.type] < q.max)
		counts[eligible[Random.index(rng, eligible.size())].type] += 1
	var pool := []
	for quota: Dictionary in rules.quotas:
		for slot in int(counts[quota.type]):
			pool.append(quota.type)
	for slot in int(rules.expansionBattles):
		pool.append("battle")
	for attempt in int(rules.shuffleAttempts):
		for i in range(pool.size() - 1, 0, -1):
			var j := Random.index(rng, i + 1)
			var saved: String = pool[i]
			pool[i] = pool[j]
			pool[j] = saved
		var streak := 0
		for kind: String in pool:
			streak = streak + 1 if Types.is_combat_tile(kind, rules.combatTypes) else 0
			if streak == 3:
				break
		if streak < 3:
			return pool
	return _arrange_remaining(pool, rng, rules.combatTypes)


## Fallback after exhausting the configured shuffle attempts. Choose an index
## among all feasible remaining tiles, including repeated copies of a type.
static func _arrange_remaining(pool: Array, rng: Dictionary, combat_types: Array) -> Array:
	var result := []
	var streak := 0
	var battles := pool.filter(func(kind: String) -> bool: return Types.is_combat_tile(kind, combat_types)).size()
	while not pool.is_empty():
		var candidates := []
		for i in pool.size():
			var is_battle := Types.is_combat_tile(pool[i], combat_types)
			var next_streak := streak + 1 if is_battle else 0
			var battles_left := battles - int(is_battle)
			var others_left := pool.size() - 1 - battles_left
			if next_streak <= 2 and battles_left <= 2 - next_streak + others_left * 2:
				candidates.append(i)
		var kind: String = pool.pop_at(candidates[Random.index(rng, candidates.size())])
		result.append(kind)
		streak = streak + 1 if Types.is_combat_tile(kind, combat_types) else 0
		battles -= int(Types.is_combat_tile(kind, combat_types))
	return result


static func region_for_position(board: Dictionary, position: int) -> Dictionary:
	for region: Dictionary in board.regions:
		if region.id == board.tiles[position].region:
			return region
	return {}
