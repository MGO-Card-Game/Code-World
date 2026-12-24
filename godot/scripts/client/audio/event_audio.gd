extends "res://scripts/client/audio/voice_pool.gd"

const Beats = preload("res://scripts/client/playback/event_beats.gd")
const YOUR_TURN = preload("res://assets/audio/your_turn.wav")
const LAND = preload("res://assets/audio/dice_land.wav")
const FORGE = preload("res://assets/audio/forge_strike.wav")
const IMPACT = preload("res://assets/audio/impact.wav")
const VICTORY = preload("res://assets/audio/victory.wav")
const BLOCK = preload("res://assets/audio/block.wav")
const CAST = preload("res://assets/audio/cast_scroll.wav")
const DEFEAT = preload("res://assets/audio/defeat.wav")

var beats := Beats.new()


func _ready() -> void:
	super()
	beats.reached.connect(_play_beat)


func reset() -> void:
	beats.reset()
	stop_all()


## 只接入已有样本。保留语义不同的拍点，缺少专声时不借用无关的声音。
func _play_beat(id: int, cue: StringName, step: int) -> void:
	match cue:
		&"turn": play_cue(id, cue, step, YOUR_TURN, Priority.RESULT, 0)
		&"land": play_cue(id, cue, step, LAND, Priority.CONTACT, -3)
		&"forge": play_cue(id, cue, step, FORGE, Priority.CONTACT, -4)
		&"impact", &"clawHit": play_cue(id, cue, step, IMPACT, Priority.CONTACT, -4)
		&"guard": play_cue(id, cue, step, BLOCK, Priority.CONTACT, 0)
		&"absorb", &"zero": play_cue(id, cue, step, BLOCK, Priority.CONTACT, -3)
		&"cast": play_cue(id, cue, step, CAST, Priority.CAST, 0, 1, 2)
		&"victory", &"finale": play_cue(id, cue, step, VICTORY, Priority.RESULT, -2)
		&"defeat": play_cue(id, cue, step, DEFEAT, Priority.RESULT, 0)
