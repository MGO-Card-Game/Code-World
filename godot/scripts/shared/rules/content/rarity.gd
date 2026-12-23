extends RefCounted

const Random = preload("res://scripts/shared/rules/random.gd")
const Weighted = preload("res://scripts/shared/rules/content/weighted.gd")


static func group_by_rarity(pool: Array, table: Dictionary) -> Dictionary:
	var groups := {}
	for kind: String in pool:
		var rarity: String = table[kind].rarity
		groups.get_or_add(rarity, []).append(kind)
	return groups


static func pick_grade(cursor: Dictionary, rarities: Array, weights: Dictionary, groups: Dictionary) -> String:
	var entries := []
	for rarity: String in rarities:
		if groups.has(rarity) and weights[rarity] > 0:
			entries.append([rarity, weights[rarity]])
	return Weighted.pick_weighted(cursor, entries)


static func pick_by_rarity(cursor: Dictionary, pool: Array, table: Dictionary, rarities: Array, weights: Dictionary) -> String:
	var groups := group_by_rarity(pool, table)
	var group: Array = groups[pick_grade(cursor, rarities, weights, groups)]
	return group[Random.index(cursor, group.size())]
