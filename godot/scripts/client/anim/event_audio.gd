extends AudioStreamPlayer

const Face = preload("res://scripts/client/ui/roll_face.gd")
const Visual = preload("res://scripts/client/anim/visual_state.gd")
const LAND = preload("res://assets/audio/dice_land.wav")
const IMPACT = preload("res://assets/audio/impact.wav")
const VICTORY = preload("res://assets/audio/victory.wav")

const BLOCK = preload("res://assets/audio/block.wav")
const CAST = preload("res://assets/audio/cast_scroll.wav")
const DEFEAT = preload("res://assets/audio/defeat.wav")

var _played_id := -1


func _ready() -> void:
	bus = &"SFX"


func reset() -> void:
	stop()
	_played_id = -1


func present(event: Dictionary, progress: float, viewer_side: String) -> void:
	if event.is_empty() or int(event.id) == _played_id:
		return
	match event.get("type"):
		"movementRolled", "initiativeRolled", "attackRolled", "defenseRolled":
			if progress < Face.LAND_AT:
				return
			stream = LAND
		"battleDamage":
			if Visual.claw_approaching(event, progress):
				return
			stream = IMPACT if int(event.get("amount", 0)) > 0 else BLOCK
		"scrollConsumed":
			if not event.has("castCards"):
				return
			stream = CAST
		"battleEnded":
			match event.get("outcome"):
				"playerWon": stream = VICTORY
				"playerLost": stream = DEFEAT
				"pvpDecided":
					if viewer_side.is_empty():
						return
					stream = VICTORY if viewer_side == event.get("winnerSide") else DEFEAT
				_: return
		_:
			return
	_played_id = int(event.id)
	play()
