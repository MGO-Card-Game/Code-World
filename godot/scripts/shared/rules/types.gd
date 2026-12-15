extends RefCounted


static func is_combat_tile(kind: String, combat_types: Array) -> bool:
	return kind in combat_types
