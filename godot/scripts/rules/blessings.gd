extends RefCounted


static func effects(player: Dictionary, data: Dictionary) -> Array:
	var result := []
	for blessing: Dictionary in player.blessings:
		result.append_array(data.blessings[blessing.kind].get("effects", []))
	return result


static func apply_blessing_combat_roll(player: Dictionary, modifiers: Dictionary, data: Dictionary) -> void:
	for effect: Dictionary in effects(player, data):
		if effect.type == "minimumCombatRoll":
			modifiers.minimumRoll = maxi(modifiers.minimumRoll, effect.value)


static func respawns_in_place_on_defeat(player: Dictionary, data: Dictionary) -> bool:
	for effect: Dictionary in effects(player, data):
		if effect.type == "respawnInPlaceOnDefeat":
			return true
	return false


static func bonus_pve_victory_scrolls(player: Dictionary, data: Dictionary) -> int:
	var count := 0
	for effect: Dictionary in effects(player, data):
		if effect.type == "extraPveVictoryScroll":
			count += int(effect.count)
	return count
