extends RefCounted

## 只保留当前待办的身份和原快照引用。奖励、成长和替换草稿由各自视图持有。
const Router = preload("res://scripts/client/ui/overlays/phase_overlay_router.gd")
const PICKUPS := {
	"scrollGranted": "scroll", "equipmentGranted": "equipment", "blessingGranted": "blessing",
	"scrollTransferred": "scroll", "equipmentTransferred": "equipment",
}

var kind: String
var owner := ""
var mine := false
var key := []
var decision := {}
var reward_layout: bool


func _init(state: Dictionary, viewer: String, can_restart: bool) -> void:
	kind = "" if state.is_empty() else state.phase.kind
	match kind:
		"pvpPenalty":
			decision = state.phase.penalty
			owner = decision.winnerId
			if not decision.get("waived", false):
				key = [kind, state.turn, owner, decision.loserId, viewer]
		"pveReward":
			decision = state.phase.notice
			owner = decision.playerId
			key = [kind, state.turn, owner, decision.enemyName, decision.get("revealAfterEventId"), viewer]
		"equipmentChoice":
			decision = state.phase.choice
			owner = decision.playerId
			key = [kind, state.turn, owner, decision.offered.instanceId, viewer]
		"bossGateChoice", "statGrowthChoice":
			decision = state.phase.choice
			owner = decision.playerId
			key = [kind, state.turn, owner, decision.stageId, viewer]
		"blessingChoice":
			decision = state.phase.choice
			owner = decision.winnerId
			key = [kind, state.turn, owner, decision.offered.instanceId, viewer]
		"blessingReward", "treasureReward":
			decision = state.phase.notice
			owner = decision.playerId
			key = [kind, state.turn, owner, viewer, decision.blessing.instanceId if kind == "blessingReward" else decision.tileLabel, decision.get("revealAfterEventId")]
		"scrollDiscardChoice":
			decision = state.phase.choice
			owner = decision.targetPlayerId
			key = [kind, state.turn, owner, viewer]
		"gameOver":
			owner = state.phase.winnerId
			key = [kind, state.turn, owner, viewer, can_restart]
	mine = kind == "gameOver" or owner == viewer
	reward_layout = kind in ["pveReward", "treasureReward", "blessingReward", "equipmentChoice", "blessingChoice"]


func ready(router: Router, playing: bool) -> bool:
	if key.is_empty():
		return false
	match kind:
		"pveReward", "equipmentChoice", "blessingReward", "treasureReward":
			return router.presentation_ready(decision.get("revealAfterEventId"))
		"bossGateChoice", "scrollDiscardChoice":
			return not playing
	return true


## 只给首次公开的奖励加光。后续取舍、同批金币和历史快照都不重新点亮。
static func receipt(phase: Dictionary, event: Dictionary) -> StringName:
	if event.is_empty() or event.get("hidden", false):
		return &""
	if event.get("type") == "gameOver" and phase.get("kind") == "gameOver":
		return &"crown"
	var notice: Dictionary = phase.get("notice", {})
	if phase.get("kind") == "pveReward" and int(event.id) == int(notice.get("revealAfterEventId", -2)) + 1:
		return &"victory"
	if event.get("publicReceipt") == &"chest" and not notice.get("empty", false):
		return &"chest"
	if event.get("publicReceipt") == &"blessing":
		return &"blessing"
	return &""


static func pickup_resource(state: Dictionary, viewer: String, ev: Dictionary) -> String:
	if ev.get("hidden", false) or ev.type not in PICKUPS or not ev.has("kind") or ev.get("reason") in ["trade", "pveReward"]:
		return ""
	if ev.type == "scrollTransferred" and ev.has("publicSource"):
		return PICKUPS[ev.type]
	if state.phase.kind not in ["shop", "turnComplete", "awaitingRoll"]:
		return ""
	if ev.type != "scrollGranted" and ev.get("toId", ev.get("playerId")) != viewer:
		return ""
	if ev.type == "scrollGranted" and state.get("canUseCampShop", false):
		return ""
	return PICKUPS[ev.type]
