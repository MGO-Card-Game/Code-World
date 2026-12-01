extends RefCounted

const Tiles = preload("res://scripts/rules/tiles.gd")


static func settle_action_result(draft: Dictionary, previous: Dictionary, result: Variant, data: Dictionary) -> Dictionary:
	if result is bool and not result:
		return previous
	return draft if Tiles.settle_tile_debt(draft, result, data) else previous
