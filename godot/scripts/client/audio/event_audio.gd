extends AudioStreamPlayer

const Visual = preload("res://scripts/client/playback/visual_state.gd")
const YOUR_TURN = preload("res://assets/audio/your_turn.wav")
const LAND = preload("res://assets/audio/dice_land.wav")
const FORGE = preload("res://assets/audio/forge_strike.wav")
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


func present(event: Dictionary, progress: float, viewer: String, viewer_side: String) -> void:
	if event.is_empty() or int(event.id) == _played_id:
		return
	match event.get("type"):
		"gameStarted", "turnStarted":
			# 第一回合由开局先攻决定，后续回合才有单独的交接事件。
			if event.get("starterId" if event.type == "gameStarted" else "playerId") != viewer:
				return
			stream = YOUR_TURN
		"goldChanged":
			if event.get("reason") != "forge" or progress < Visual.FORGE_STRIKE_AT:
				return
			stream = FORGE
		"movementRolled", "springRolled", "coinRainRolled", "mapEventRolled", "initiativeRolled", "attackRolled", "defenseRolled":
			if progress < Visual.ROLL_LAND_AT:
				return
			stream = LAND
		"battleDamage":
			if Visual.claw_approaching(event, progress):
				return
			stream = IMPACT if int(event.get("amount", 0)) > 0 else BLOCK
		"scrollConsumed", "trapTriggered":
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
