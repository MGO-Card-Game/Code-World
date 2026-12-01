extends RefCounted

## The TypeScript engine uses unsigned 32-bit xorshift. Mask between shifts
## so that GDScript's signed 64-bit integers give the same logical right shift.
static func normalize(value: int) -> int:
	var unsigned := value & 0xffffffff
	return unsigned if unsigned != 0 else 0x9e3779b9


static func unit(cursor: Dictionary) -> float:
	var value := int(cursor.rngSeed)
	value = (value ^ (value << 13)) & 0xffffffff
	value ^= value >> 17
	cursor.rngSeed = normalize(value ^ (value << 5))
	return float(cursor.rngSeed) / 4294967296.0


static func index(cursor: Dictionary, count: int) -> int:
	return floori(unit(cursor) * count)


static func die(cursor: Dictionary, sides := 6) -> int:
	return index(cursor, sides) + 1


static func weighted(cursor: Dictionary, entries: Array) -> String:
	var total := 0.0
	for entry: Array in entries:
		total += float(entry[1])
	var ticket := minf(0.999999999, unit(cursor)) * total
	for entry: Array in entries:
		ticket -= float(entry[1])
		if ticket < 0:
			return entry[0]
	return entries.back()[0]


static func draw_item(cursor: Dictionary, pool: Array, table: Dictionary, rarities: Array, weights: Dictionary) -> String:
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
	var group: Array = groups[weighted(cursor, entries)]
	return group[index(cursor, group.size())]
