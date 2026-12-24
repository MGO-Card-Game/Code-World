extends "res://scripts/client/audio/loop_audio.gd"

## 首领战单独选曲，普通怪、精英和 PvP 共用常规曲库。抽曲不消耗规则或骰子的随机数。
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const TRACKS: Array[AudioStream] = [
	preload("res://assets/audio/battle_a.ogg"),
	preload("res://assets/audio/battle_b.ogg"),
]
const BOSS_TRACKS: Array[AudioStream] = [
	preload("res://assets/audio/boss_a.ogg"),
	preload("res://assets/audio/boss_b.ogg"),
]

const DUCK_SECONDS := 0.24
const RELEASE_SECONDS := 0.18
const DUCK_DB := -3.0

var _duck_left := 0.0
var _random := RandomNumberGenerator.new()
var _instance := -1
var _encounter := []


func _init() -> void:
	super(null, &"Music", 0.18, 0.08)
	_random.randomize()


func reset() -> void:
	super.reset()
	_duck_left = 0.0
	_instance = -1
	_encounter.clear()


## 只压低正在播放的战斗曲。合并相邻重击，释放使用真实时间，不改播放速率和用户总线。
func duck() -> void:
	if not _active:
		return
	_duck_left = DUCK_SECONDS
	volume_linear = _level * db_to_linear(DUCK_DB)
	set_process(true)


func clear_duck() -> void:
	if _duck_left > 0:
		_duck_left = 0.0
		volume_linear = _level


func _process(delta: float) -> void:
	super(delta)
	if _duck_left > 0:
		_duck_left = maxf(0, _duck_left - delta)
		var weight := minf(1.0, _duck_left / RELEASE_SECONDS)
		volume_linear = _level * db_to_linear(DUCK_DB * weight)
		if _duck_left > 0:
			set_process(true)


func sync(playback: Playback, fighting: bool, turn: int, resumed: bool) -> void:
	if not fighting or playback.queue.current_event().get("type") == "battleEnded":
		# 已经离开战斗后，即使回座时又遇到相同对手，也要重新选曲。
		_encounter.clear()
		present(false)
		return
	if _instance != playback.battle_instance:
		var battle := playback.lingering_battle
		# 回座快照会重建演出实例。同局同回合、同一对阵时保留曲目和播放位置。
		var key := [turn, battle.get("kind"), battle.get("aPlayerId"), battle.get("bPlayerId"), battle.get("enemyId")]
		if not resumed or key != _encounter:
			reset()
			var tracks := BOSS_TRACKS if battle.get("kind") == "boss" else TRACKS
			stream = tracks[_random.randi_range(0, tracks.size() - 1)]
		_encounter = key
		_instance = playback.battle_instance
	present(true)
