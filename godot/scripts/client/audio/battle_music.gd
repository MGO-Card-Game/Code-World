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

var _random := RandomNumberGenerator.new()
var _instance := -1
var _encounter := []


func _init() -> void:
	super(null, &"Music", 0.18, 0.08)
	_random.randomize()


func reset() -> void:
	super.reset()
	_instance = -1
	_encounter.clear()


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
