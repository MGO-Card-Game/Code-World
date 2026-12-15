extends RefCounted

const Tiles = preload("res://scripts/shared/rules/tiles.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")


static func settle_action_result(draft: Dictionary, previous: Dictionary, result: Variant, data: Dictionary, last_rejection: Dictionary = {}) -> Dictionary:
	if result is Dictionary:
		result = Tiles.settle_tile_debt(draft, result, data)
	if (result is bool and not result) or draft.has("_ruleRejection"):
		last_rejection.assign(draft.get("_ruleRejection", Handlers.Registry.rejection("Action rejected")))
		return previous
	return draft
