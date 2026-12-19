extends RefCounted

const Tiles = preload("res://scripts/shared/rules/tiles.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")


static func settle_action_result(draft: Dictionary, previous: Dictionary, result: Variant, data: Dictionary, last_rejection: Dictionary = {}) -> Dictionary:
	if result is Dictionary:
		result = Tiles.settle_tile_debt(draft, result, data)
	if (result is bool and not result) or draft.has("_ruleRejection"):
		last_rejection.assign(draft.get("_ruleRejection", Handlers.Registry.rejection("Action rejected")))
		return previous
	# 只在整条落点结算链结束时恢复。中间的战斗、奖励和选项仍独占操作。
	if draft.has("resumeRollAfterScroll"):
		if draft.turn != previous.turn or draft.phase.kind == "gameOver":
			draft.erase("resumeRollAfterScroll")
		elif draft.phase.kind == "turnComplete":
			draft.erase("resumeRollAfterScroll")
			draft.phase = {"kind": "awaitingRoll"}
	return draft
