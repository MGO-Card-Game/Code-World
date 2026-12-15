extends RefCounted

const Random = preload("res://scripts/shared/rules/random.gd")
const Weighted = preload("res://scripts/shared/rules/content/weighted.gd")


static func pick_by_rarity(cursor: Dictionary, pool: Array, table: Dictionary, rarities: Array, weights: Dictionary) -> String:
	var groups := {}
	for kind: String in pool:
		var rarity: String = table[kind].rarity
		if not groups.has(rarity):
			groups[rarity] = []
		groups[rarity].append(kind)
	var entries := []
	for rarity: String in rarities:
		if groups.has(rarity) and weights[rarity] > 0:
			entries.append([rarity, weights[rarity]])
	var group: Array = groups[Weighted.pick_weighted(cursor, entries)]
	return group[Random.index(cursor, group.size())]
