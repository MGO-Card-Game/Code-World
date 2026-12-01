extends RefCounted

const Random = preload("res://scripts/rules/random.gd")
const Catalog = preload("res://scripts/data/content_catalog.gd")
const CAMP_NAMES := {"foothill": "山脚营地", "mountainside": "云腰营地", "summit": "峰顶营地"}


static func generate(seed_value: int) -> Dictionary:
	var seed32 := Random.normalize(seed_value)
	var layout := {"rngSeed": Random.normalize(seed32 ^ 0xa511e9b3)}
	var tunnels := {"rngSeed": Random.normalize(seed32 ^ 0x6d2b79f5)}
	var rules: Dictionary = Catalog.load_catalog().localRules.map
	var regions: Array = rules.regions.duplicate(true)
	var tiles := []
	for region: Dictionary in regions:
		var size := int(region.endIndex) - int(region.startIndex) + 1
		var types := _type_pool(rules, size - 2, layout)
		var next_type := 0
		for id in range(int(region.startIndex), int(region.endIndex) + 1):
			var tile := {"id": id, "region": region.id}
			if id == region.gateIndex:
				tile.merge({"type": "gate", "label": "龙巢入口" if region.id == "summit" else "守关之门", "safeZone": true})
			elif id == region.entryIndex:
				tile.merge({"type": "start", "label": CAMP_NAMES[region.id], "safeZone": true})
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
			tile.merge({"type": "tunnel", "label": "神秘隧道", "safeZone": true}, true)
	return {"seed": seed32, "columns": rules.columns, "regions": regions, "tiles": tiles}


static func _type_pool(rules: Dictionary, capacity: int, rng: Dictionary) -> Array:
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
	for attempt in 80:
		for i in range(pool.size() - 1, 0, -1):
			var j := Random.index(rng, i + 1)
			var saved: String = pool[i]
			pool[i] = pool[j]
			pool[j] = saved
		var streak := 0
		for kind: String in pool:
			streak = streak + 1 if _combat(kind) else 0
			if streak == 3:
				break
		if streak < 3:
			return pool
	return _arrange_remaining(pool, rng)


static func _combat(kind: String) -> bool:
	return kind == "battle" or kind == "elite"


## Same fallback as map.ts after 80 unsuccessful shuffles. Choose an index
## among all feasible remaining tiles, including repeated copies of a type.
static func _arrange_remaining(pool: Array, rng: Dictionary) -> Array:
	var result := []
	var streak := 0
	var battles := pool.count("battle") + pool.count("elite")
	while not pool.is_empty():
		var candidates := []
		for i in pool.size():
			var is_battle := _combat(pool[i])
			var next_streak := streak + 1 if is_battle else 0
			var battles_left := battles - int(is_battle)
			var others_left := pool.size() - 1 - battles_left
			if next_streak <= 2 and battles_left <= 2 - next_streak + others_left * 2:
				candidates.append(i)
		var kind: String = pool.pop_at(candidates[Random.index(rng, candidates.size())])
		result.append(kind)
		streak = streak + 1 if _combat(kind) else 0
		battles -= int(_combat(kind))
	return result
