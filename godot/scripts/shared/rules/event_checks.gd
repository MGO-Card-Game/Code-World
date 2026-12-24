extends RefCounted

const Round = preload("res://scripts/shared/rules/battle_round.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const State = preload("res://scripts/shared/rules/state.gd")
const LABELS := {"attack": "攻击", "defense": "防御", "normal": "普通骰"}


## 只有显式允许的纯骰子修正可参与。不给钩子传战斗、装备实例或随机源，
## 避免消耗首击、攻防总值比较与伤害效果。
static func _modify(state: Dictionary, player: Dictionary, timing: String, context: Dictionary, data: Dictionary) -> bool:
	for item: Dictionary in player.equipment:
		var effect: Dictionary = data.equipment[item.kind].get("effects", {}).get(timing, {})
		if effect.get("eventCheck", false):
			var result := Handlers.dispatch_effect(effect, context, data)
			if not result.ok:
				return Handlers.reject(state, result)
	return true


static func roll(state: Dictionary, player: Dictionary, choice: Dictionary, data: Dictionary) -> Dictionary:
	var die: String = choice.die
	var base := 0
	var mods := Round.new_roll_modifiers()
	var spec := Vector2i(1, 6)
	var context := {"dieKind": die, "modifiers": mods, "ownHp": player.hp, "ownMaxHp": player.maxHp,
		"addBattleLog": func(_line: String) -> void: pass}
	if die != "normal":
		if die not in ["attack", "defense"] or not _modify(state, player, "beforeRoll", context, data):
			return {}
		Blessings.apply_blessing_combat_roll(player, mods, data)
		base = Selectors.combat_stat(player, die, data)
		spec = Round.standard_dice_spec(player, {}, data, die, mods)
	var result := Round.roll_dice(state, spec, mods)
	context.roll = result
	if die != "normal" and not _modify(state, player, "afterRoll", context, data):
		return {}
	var total := base + int(result.sum) + int(mods.flatBonus)
	result.merge({"die": die, "base": base, "flatBonus": mods.flatBonus, "total": total,
		"difficulty": choice.difficulty, "passed": total >= choice.difficulty})
	State.emit(state, result.merged({"type": "mapEventRolled", "playerId": player.id}))
	return result


static func formula(result: Dictionary) -> String:
	var faces := " + ".join(result.dice.map(func(face): return str(int(face))))
	var terms := faces if result.die == "normal" else "%d + %s" % [result.base, faces]
	if result.flatBonus:
		terms += " %+d" % result.flatBonus
	if result.die != "normal":
		terms += " = %d" % result.total
	return "%s %s %s %d" % [LABELS[result.die], terms, "≥" if result.passed else "<", result.difficulty]
