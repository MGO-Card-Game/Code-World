extends RefCounted

## 队列负责时长，本对象只读地图与事件。棋子、路径和镜头共享同一帧的步号及格内进度。
var origin := {}
var destination := {}
var steps := 0
var jump := ""
var arrival_only: bool
var _ring: Array[int] = []
var _start := 0

var trip := 0.0
var distance := 0.0
var passed := 0
var fraction := 0.0
var tile_id := -1
var next_id := -1
var region := ""
var landing_pulse := 0.0


func _init(tiles: Array, event: Dictionary, queued_steps: int, arrival := false) -> void:
	arrival_only = arrival
	for tile: Dictionary in tiles:
		if int(tile.id) == int(event.from):
			origin = tile
		if int(tile.id) == int(event.to):
			destination = tile
	if not valid():
		return
	if queued_steps != 0:
		for tile: Dictionary in tiles:
			if tile.region == origin.region:
				_ring.append(int(tile.id))
		_start = _ring.find(int(origin.id))
		# 旧回放可能只给骰点。过门被拦停时以实际落点为准，完整绕圈仍保留原步数。
		if _ring[posmod(_start + queued_steps, _ring.size())] == int(destination.id):
			steps = queued_steps
		elif queued_steps > 0 and origin.region == destination.region:
			steps = posmod(_ring.find(int(destination.id)) - _start, _ring.size())
	if steps == 0:
		if event.type == "playerRetreated":
			jump = "retreat"
		elif origin.type == "tunnel" and destination.type == "tunnel":
			jump = "tunnel"
		else:
			jump = "teleport"
	sample(0.0)


func valid() -> bool:
	return not origin.is_empty() and not destination.is_empty()


func sample(progress: float) -> void:
	trip = 1.0 if arrival_only else clampf((progress - 0.06) / 0.66, 0, 1)
	distance = trip * absi(steps)
	passed = floori(distance)
	fraction = distance - passed
	if steps != 0:
		var index := _start + passed * signi(steps)
		tile_id = _ring[posmod(index, _ring.size())]
		next_id = _ring[posmod(index + signi(steps), _ring.size())]
	else:
		tile_id = int(destination.id if trip >= 0.5 else origin.id)
		next_id = tile_id
	region = destination.region if tile_id == int(destination.id) else origin.region
	landing_pulse = sin(PI * clampf((progress - 0.72) / 0.28, 0, 1))
