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
