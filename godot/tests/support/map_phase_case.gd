extends "res://tests/support/action_case.gd"

const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const MapUse = preload("res://scripts/client/ui/board/map_scroll_use.gd")
const EventOverlay = preload("res://scripts/client/ui/map_event/map_event_overlay.gd")
const Inspect = preload("res://scripts/client/ui/inspect/inspect_overlay.gd")
const Pointer = preload("res://tests/support/pointer.gd")
const A := "player1"
const B := "player2"
const EVENT_CHOICES := {
	"mapEventScrollChoice": {"eventKind": "twinSlayer", "candidateIds": ["s-2"]},
	"mapEventEquipmentChoice": {"eventKind": "weaponCollector", "candidateIds": ["armor"]},
	"mapEventTravelChoice": {"eventKind": "commerceOutpost", "targetTileIndex": 3, "price": 50},
	"mapEventHarmonyChoice": {"eventKind": "harmony", "amount": 1},
}

var hero: Dictionary
var event: EventOverlay
var inspect_ui: Inspect
var code := "MTHRC"


func _init(check_fn: Callable, scene: Node, fixture: Dictionary) -> void:
	super(check_fn, scene, fixture)
	event = main.map_event_overlay
	inspect_ui = main.inspect_overlay
	hero = state.players[A]
	main.router.dispatch_callable = _capture
	main.roster.dispatch_callable = _capture


func _broadcast(viewer := A) -> void:
	var view := _seat_view(viewer)
	if viewer != view.activePlayerId or view.phase.kind not in ["awaitingRoll", "turnComplete"]:
		view.erase("viewerPlayableScrollIds")
	match view.phase.kind:
		"bossGateChoice": view.bossGateKeyPrice = 100
		"casino": view.casinoSpinPrice = 100
		"pvpPenalty": view.pvpPenaltyAmounts = {"hp": 2, "gold": 14, "scroll": 1}
	if view.phase.kind == "battle":
		view.viewerPlayableScrollIds = {"beforeAttackRoll": [], "beforeDefenseRoll": []}
	if view.phase.kind == "mapEventNotice" and viewer != view.phase.notice.playerId:
		for line: Dictionary in view.phase.notice.lines:
			if line.has("secret"):
				line.text = line.secret.publicText
				line.erase("secret")
	_send_room({
		"code": code, "status": "playing", "seat": viewer, "hostSeat": A, "capacity": 2, "state": view,
		"members": [{"seat": A, "name": hero.name, "connected": true}, {"seat": B, "name": state.players[B].name, "connected": true}],
	})


func _event_choice(kind: String) -> Dictionary:
	return {"kind": kind, "choice": EVENT_CHOICES[kind].merged({"playerId": A, "effectIndex": 0})}


func _notice() -> Dictionary:
	return {"kind": "mapEventNotice", "notice": {"playerId": A, "kind": "hotSpring",
		"lines": [{"text": "第一条"}, {"text": "秘密牌名", "secret": {"owner": A, "publicText": "获得了卷轴"}}]}}


static func _labels(parent: Control) -> String:
	var lines := PackedStringArray()
	for label: Label in parent.find_children("*", "Label", true, false):
		if label.is_visible_in_tree():
			lines.append(label.text)
	return "\n".join(lines)


func _settle_layout() -> void:
	await main.get_tree().process_frame
	await main.get_tree().process_frame


func _test_enemy_sizes(id: String) -> void:
	var window := inspect_ui.get_window()
	var original_size := window.size
	var original_mode := window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var texture := load("res://assets/battle/enemies/%s.png" % id) as Texture2D
	for canvas: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = canvas
		await _settle_layout()
		var image := inspect_ui.portrait.get_global_rect()
		var mat: Rect2 = inspect_ui.get_node("%Landscape").get_global_rect()
		var intel: Rect2 = inspect_ui.get_node("%IntelFrame").get_global_rect()
		check.call(Rect2(Vector2.ZERO, canvas).encloses(inspect_ui.get_global_rect()) and inspect_ui.get_global_rect().encloses(intel)
			and not mat.intersects(intel) and mat.encloses(image) and mat.get_center().distance_to(image.get_center()) < 1.0
			and image.size == texture.get_size() * 2 and inspect_ui.portrait.texture.get_image().get_data() == texture.get_image().get_data(),
			"doubled %s portrait is centered beside the intel at %s" % [id, canvas])
	window.size = original_size
	window.content_scale_mode = original_mode
	await _settle_layout()


func _phase_fixtures() -> Dictionary:
	var offered := {"instanceId": "new-armor", "kind": "bloodthirstyBattleplate"}
	var blessing := {"instanceId": "new-blessing", "kind": "dragonScale"}
	var pair := {"tileIndex": 1, "aPlayerId": A, "bPlayerId": B}
	var pending := {"status": "pending"}
	var offer := {"gold": 2, "scrolls": [], "equipment": []}
	var phases := {
		"awaitingRoll": {}, "springRoll": {}, "turnComplete": {},
		"handOverflow": {"choice":{"playerId":A, "cards":[{"instanceId":"new-scroll", "kind":"might"}]}},
		"encounterChoice": {"choice": {"challengerId": A, "opponentIds": [B], "tileIndex": 1}},
		"scrollTargetChoice": {"choice": {"playerId": A, "candidateIds": [B], "scrollKind": "plunder",
			"effectIndex": 0, "resume": "awaitingRoll"}},
		"scrollDiscardChoice": {"choice": {"sourcePlayerId": B, "targetPlayerId": A, "candidateIds": ["s-1"],
			"scrollName": "缴械", "resume": "awaitingRoll"}},
		"encounterDecision": {"encounter": pair.merged({"choiceA": pending, "choiceB": pending})},
		"tradeOffer": {"trade": {"fromId": A, "toId": B, "give": offer, "want": {"gold": 0, "scrolls": [], "equipment": []},
			"counterCount": 0, "resume": "awaitingRoll"}},
		"bossGateChoice": {"choice": {"playerId": A, "stageId": "foothill", "gateTileIndex": 0, "bossEnemyId": "banditChief", "source": "standing"}},
		"battle": {"battle": pair.merged({"kind": "pvp", "attacker": "a", "round": 1, "hpA": 16, "hpB": 15,
			"initiativeA": 6, "initiativeB": 3, "choiceA": pending, "choiceB": {"status": "submitted"},
			"scrollsUsedA": 0, "scrollsUsedB": 0, "log": []})},
		"blessingChoice": {"choice": {"source": "tile", "winnerId": A, "offered": blessing, "tileIndex": 1, "tileLabel": "祭坛"}},
		"pvpPenalty": {"penalty": {"winnerId": B, "loserId": A, "tileIndex": 1, "retreatSteps": 5, "resume": "turnComplete"}},
		"equipmentChoice": {"choice": {"playerId": A, "offered": offered, "source": "reward", "resume": {"kind": "turnComplete"}}},
		"pveReward": {"notice": {"playerId": A, "enemyName": "山匪", "elite": false, "stageId": "foothill", "rewardTier": "ordinary",
			"scrollOptions": ["might", "guard", "fate"], "revealAfterEventId": 0,
			"rewards": [{"source": "battle", "resourceType": "gold", "amount": 25, "name": "25 金币"}]}},
		"treasureReward": {"notice": {"playerId": A, "tileLabel": "宝箱", "empty": true, "rewards": []}},
		"blessingReward": {"notice": {"playerId": A, "tileLabel": "祭坛", "blessing": blessing}},
		"mapEventNotice": _notice(),
		"statGrowthChoice": {"choice": {"playerId": A, "stageId": "foothill"}},
		"shop": {"shop": {"playerId": A, "tileIndex": 3, "offers": []}},
		"forge": {"forge": {"playerId": A, "tileIndex": 3}},
		"casino": {"casino": {"playerId": A, "tileIndex": 4, "spins": 0}},
		"gameOver": {"winnerId": A}, "waitingForPlayers": {},
	}
	for kind: String in EVENT_CHOICES:
		phases[kind] = _event_choice(kind)
	for kind: String in phases:
		phases[kind].kind = kind
	return phases


func _click(button: Button) -> void:
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	Pointer.click_button(button)
