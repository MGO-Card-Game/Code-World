extends RefCounted

const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Movement = preload("res://scripts/shared/rules/movement.gd")
const Traps = preload("res://scripts/shared/rules/traps.gd")

## 交互只分两类。按效果参数推导，固定步数或固定目的地都不需要玩家选点。
## 逐格走和直接传送的区别由原有规则结算，不能用来判断是否要选点。
enum Mode { DIRECT, PICK_TILE }

var mode := Mode.DIRECT
var action: Dictionary
var is_movement: bool


func _init(id: String, info: Dictionary) -> void:
	is_movement = info.get("group") == "movement"
	action = {"type": "useMapScroll", "instanceId": id}
	match info.mapConfig:
		"chooseMovement", "teleportAnywhere", "placeTrap":
			mode = Mode.PICK_TILE
		"teleport":
			if int(info.teleportMaxDistance) == 1:
				action.distance = 1
			else:
				mode = Mode.PICK_TILE


## 地图底栏和档案共用展示顺序。同类按入手顺序排列，不改规则快照或战斗手牌。
static func hand_order(state: Dictionary, player: Dictionary) -> Array:
	if state.phase.kind == "battle":
		return player.scrolls
	var groups := {"movement": [], "recovery": [], "interference": [], "trap": [],
		"combatSwing": [], "diceBoost": [], "passive": []}
	for card: Dictionary in player.scrolls:
		var group := ""
		if not card.get("hidden", false) and card.has("kind"):
			group = Catalog.scroll_info(card.kind).get("group", "")
		groups.get_or_add(group, []).append(card)
	var ordered := []
	for cards: Array in groups.values():
		ordered.append_array(cards)
	return ordered


## 守关门拦停时合并相同路径，绕行一整圈到达同一格则保留两条路径。
static func walking_destinations(state: Dictionary, minimum: int, maximum: int) -> Dictionary:
	var targets := {}
	var player: Dictionary = state.players[state.activePlayerId]
	for distance in range(minimum, maximum + 1):
		var probe := {"position": player.position, "stageProgress": player.stageProgress.duplicate(true)}
		var travel := Movement.advance_along_loop(state, probe, distance)
		if not targets.has(probe.position):
			var hint := "前进 %d 格" % travel.steps
			if travel.interceptedAtGate:
				hint += "  ·  门前停下"
			elif travel.passedCamp:
				hint += "  ·  经过营地"
			targets[probe.position] = {"args": {"distance": distance}, "hint": hint, "steps": travel.steps}
		elif travel.steps != targets[probe.position].steps:
			var target: Dictionary = targets[probe.position]
			target.get_or_add("routes", [target.args.distance]).append(distance)
			target.hint = "有多条路线，点击选择步数"
		if travel.interceptedAtGate:
			break
	return targets


static func destinations(state: Dictionary, info: Dictionary, region: Dictionary) -> Dictionary:
	var targets := {}
	var player: Dictionary = state.players[state.activePlayerId]
	var origin := int(player.position)
	var start := int(region.startIndex)
	var end := int(region.endIndex) + 1
	match info.mapConfig:
		"placeTrap":
			for tile: int in Traps.targets(state, player):
				targets[tile] = {"args":{"targetPosition":tile}, "hint":"脚下放置，下次落地才触发" if tile == origin else "放置陷阱"}
		"chooseMovement":
			return walking_destinations(state, 1, int(state.playerDerived[player.id].movementSides))
		"teleport":
			for distance in range(1, int(info.teleportMaxDistance) + 1):
				targets[wrapi(origin + distance, start, end)] = {
					"args": {"distance": distance}, "hint": "前方 %d 格" % distance}
		"teleportAnywhere":
			for tile in range(start, end):
				targets[tile] = {"args": {"targetPosition": tile}, "hint": "当前所在格" if tile == origin else ""}
	return targets


## Callers pass only a revealed card owned by the viewer.
static func disabled_reason(state: Dictionary, viewer: String, id: String, info: Dictionary, playing: bool) -> String:
	if info.timings.is_empty():
		return "%s · 持有生效，无法打出" % info.rarity
	if "map" not in info.timings:
		return "只能在战斗中使用"
	var phase: String = state.phase.kind
	if viewer != state.activePlayerId or phase not in ["awaitingRoll", "turnComplete"]:
		return "现在不是你的地图阶段"
	if playing:
		return "等待演出结束"
	var player: Dictionary = state.players[viewer]
	if info.get("mapConfig") == "placeTrap" and id not in state.viewerPlayableScrollIds.map:
		return "本区域没有可放置陷阱的格子"
	if info.healsHp and player.hp >= player.maxHp:
		return "生命已满"
	var spent: bool = phase == "turnComplete" and not state.phase.get("movementRollBlocked", false)
	if (info.forfeitsMovement or info.replacesMovement) and spent:
		return "本回合已无移动骰可跳过"
	if info.get("group") == "movement" and state.phase.get("movementScrollBlocked", false):
		return "穿戴猎踪靴且已掷移动骰，本回合无法使用移动卷轴"
	if info.retracesPosition:
		var previous: int = player.get("previousStopPosition", player.position)
		if previous == player.position or previous < 0 or previous >= state.map.tiles.size() \
				or state.map.tiles[previous].region != state.map.tiles[player.position].region:
			return "还没有可折返的上一次停留位置"
	if id not in state.viewerPlayableScrollIds.map:
		return "当前无法使用这张地图卷轴"
	return ""
