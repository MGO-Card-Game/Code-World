extends RefCounted

const Random = preload("res://scripts/shared/rules/random.gd")


static func pick_weighted(cursor: Dictionary, entries: Array) -> String:
	var total := 0.0
	for entry: Array in entries:
		total += float(entry[1])
	var ticket := minf(0.999999999, Random.unit(cursor)) * total
	for entry: Array in entries:
		ticket -= float(entry[1])
		if ticket < 0:
			return entry[0]
	return entries.back()[0]
