extends RefCounted

const Movement = preload("res://scripts/shared/rules/movement.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const RulesData = preload("res://scripts/shared/data/rules_data.gd")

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
		"chooseMovement", "teleportAnywhere":
			mode = Mode.PICK_TILE
		"teleport":
			if int(info.teleportMaxDistance) == 1:
				action.distance = 1
			else:
				mode = Mode.PICK_TILE


## 用落点查原始动作参数。指定移动要交给房主的是骰点，不能把赐福加成再算一次。
static func destinations(state: Dictionary, info: Dictionary, region: Dictionary) -> Dictionary:
	var targets := {}
	var player: Dictionary = state.players[state.activePlayerId]
	var origin := int(player.position)
	var start := int(region.startIndex)
	var end := int(region.endIndex) + 1
	match info.mapConfig:
		"chooseMovement":
			var sides := int(state.playerDerived[player.id].movementSides)
			var bonus := Blessings.movement_roll_bonus(player, RulesData.load_rules())
			for face in range(1, sides + 1):
				# 只在副本上模拟计圈、拦停。多种点数都到同一格时，保留最小点数。
				var probe := {"position": origin, "stageProgress": player.stageProgress.duplicate(true)}
				var travel := Movement.advance_along_loop(state, probe, face + bonus)
				if not targets.has(probe.position):
					var hint := "指定 %d 点  ·  前进 %d 格" % [face, travel.steps]
					if travel.interceptedAtGate:
						hint += "  ·  门前停下"
					elif travel.passedCamp:
						hint += "  ·  经过营地"
					targets[probe.position] = {"args": {"distance": face}, "hint": hint}
				if travel.interceptedAtGate:
					break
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
	if "map" not in info.timings:
		return "只能在战斗中使用"
	var phase: String = state.phase.kind
	if viewer != state.activePlayerId or phase not in ["awaitingRoll", "turnComplete"]:
		return "现在不是你的地图阶段"
	if playing:
		return "等待演出结束"
	var player: Dictionary = state.players[viewer]
	if info.healsHp and player.hp >= player.maxHp:
		return "生命已满"
	var spent: bool = phase == "turnComplete" and not state.phase.get("movementRollBlocked", false)
	if info.forfeitsMovement and spent:
		return "本回合已无移动骰可放弃"
	if info.replacesMovement and spent:
		return "这张牌需要代替本回合的移动骰"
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
