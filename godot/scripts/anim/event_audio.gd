extends AudioStreamPlayer

const Face = preload("res://scripts/ui/roll_face.gd")
const LAND = preload("res://assets/audio/dice_land.wav")
const IMPACT = preload("res://assets/audio/impact.wav")
const VICTORY = preload("res://assets/audio/victory.wav")

var _played_id := -1


func reset() -> void:
	stop()
	_played_id = -1


func present(event: Dictionary, progress: float) -> void:
	if event.is_empty() or int(event.id) == _played_id:
		return
	match event.get("type"):
		"movementRolled", "initiativeRolled", "attackRolled", "defenseRolled":
			if progress < Face.LAND_AT:
				return
			stream = LAND
		"battleDamage":
			if int(event.get("amount", 0)) <= 0:
				return
			stream = IMPACT
		"battleEnded":
			if event.get("outcome") != "playerWon":
				return
			stream = VICTORY
		_:
			return
	_played_id = int(event.id)
	play()
