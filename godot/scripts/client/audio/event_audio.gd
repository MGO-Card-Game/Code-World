extends "res://scripts/client/audio/voice_pool.gd"

const Beats = preload("res://scripts/client/playback/event_beats.gd")
const YOUR_TURN = preload("res://assets/audio/your_turn.wav")
const ROLL = preload("res://assets/audio/dice_roll.wav")
const LAND = preload("res://assets/audio/dice_land.wav")
const STEP = preload("res://assets/audio/pawn_step.wav")
const FORGE = preload("res://assets/audio/forge_strike.wav")
const IMPACT = preload("res://assets/audio/impact.wav")
const CLAW_LAND = preload("res://assets/audio/claw_land.wav")
const GUARD = preload("res://assets/audio/guard.wav")
const ABSORB = preload("res://assets/audio/absorb.wav")
const BLOCK = preload("res://assets/audio/block.wav")
const CAST = preload("res://assets/audio/cast_scroll.wav")
const TRAP_SET = preload("res://assets/audio/trap_set.wav")
const VICTORY = preload("res://assets/audio/victory.wav")
const DEFEAT = preload("res://assets/audio/defeat.wav")

const SLIDE = preload("res://assets/audio/deal_slide.wav")
const CHIME = preload("res://assets/audio/deal_chime.wav")
const CHIME_PITCH := {"R":1.0, "SR":1.125, "PR":1.25}

var beats := Beats.new()
var _deal_id := -1
var _last_slide := -1
var _last_reveal := -1


func _ready() -> void:
	super()
	beats.reached.connect(_play_beat)


func reset() -> void:
	beats.reset()
	_deal_id = -1
	stop_all()


## 只在牌面已揭示后接收稀有度。静音也推进水位，重新开启不会补放历史拍点。
func deal_step(id: int, index: int, rarity := "") -> void:
	if id < _deal_id:
		return
	if id != _deal_id:
		_deal_id = id
		_last_slide = -1
		_last_reveal = -1
	if rarity.is_empty():
		if index > _last_slide:
			_last_slide = index
			play_cue(id, &"slide", index, SLIDE, Priority.DETAIL, -12, 0.94 + 0.035 * index, 4)
	elif index > _last_reveal:
		_last_reveal = index
		if CHIME_PITCH.has(rarity):
			play_cue(id, &"chime", index, CHIME, Priority.DETAIL, -17, CHIME_PITCH[rarity], 4)


func finish_deal() -> void:
	stop_cue(&"slide")
	stop_cue(&"chime")


## 布置与踩中、探爪与落爪各有拍点。未配音的动作保持静默。
func _play_beat(id: int, cue: StringName, step: int) -> void:
	match cue:
		&"turn": play_cue(id, cue, step, YOUR_TURN, Priority.RESULT, 0)
		&"roll": play_cue(id, cue, step, ROLL, Priority.DETAIL, -5)
		&"land": play_cue(id, cue, step, LAND, Priority.CONTACT, -3)
		&"step": play_cue(id, cue, step, STEP, Priority.DETAIL, -10, 1, 2)
		&"forge": play_cue(id, cue, step, FORGE, Priority.CONTACT, -4)
		&"impact": play_cue(id, cue, step, IMPACT, Priority.CONTACT, -4)
		&"clawHit": play_cue(id, cue, step, CLAW_LAND, Priority.CONTACT, 0)
		&"guard": play_cue(id, cue, step, GUARD, Priority.CONTACT, -2)
		&"absorb": play_cue(id, cue, step, ABSORB, Priority.CONTACT, -5)
		&"zero": play_cue(id, cue, step, BLOCK, Priority.CONTACT, -3)
		&"trapSet": play_cue(id, cue, step, TRAP_SET, Priority.CONTACT, -3)
		&"cast": play_cue(id, cue, step, CAST, Priority.CAST, 0, 1, 2)
		&"victory", &"finale": play_cue(id, cue, step, VICTORY, Priority.RESULT, -2)
		&"defeat": play_cue(id, cue, step, DEFEAT, Priority.RESULT, 0)
