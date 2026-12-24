extends RefCounted

## screen 是本次事件的子画面。结果缓存、后续选择和最小化都使用同一个待办键。
const Values = preload("res://scripts/shared/data/description_values.gd")
const RulesData = preload("res://scripts/shared/data/rules_data.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Checks = preload("res://scripts/shared/rules/event_checks.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")

var screen := ""
var event_id := ""
var key := []
var decision := {}
var mine := false
var notice := false


func _init(state: Dictionary, viewer: String) -> void:
	var phase: Dictionary = state.get("phase", {})
	var kind: String = phase.get("kind", "")
	match kind:
		"mapEventNotice":
			notice = true
			decision = phase.notice
			event_id = decision.kind
			screen = _notice_screen()
			key = [screen, state.turn, viewer, decision.playerId, event_id, decision.get("revealAfterEventId")]
		"mapEventScrollChoice", "mapEventEquipmentChoice", "mapEventTravelChoice", "mapEventHarmonyChoice":
			decision = phase.choice
			screen = kind
			event_id = decision.eventKind
			key = [screen, state.turn, viewer, decision.playerId, event_id, decision.effectIndex, decision.get("targetTileIndex")]
		_:
			return
	mine = decision.playerId == viewer


func _notice_screen() -> String:
	if decision.get("checkPending", false):
		return "mapEventCheck"
	if decision.get("exchangePending", false):
		return "scrollCollector"
	if decision.has("lakeWeaponId"):
		return "lakeGoddess"
	return "coinRainRoll" if decision.get("rollPending", false) else "mapEventNotice"


func continues(previous: Array) -> bool:
	return not key.is_empty() and not previous.is_empty() and previous[0] == "mapEventNotice" \
		and screen != "mapEventNotice" and key.slice(1, 5) == previous.slice(1, 5)


func check_options(player: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if not mine or screen != "mapEventCheck":
		return entries
	var rules := RulesData.load_rules()
	var choices: Dictionary = rules.events[event_id].checks
	for id: String in choices:
		var choice: Dictionary = choices[id]
		var price := int(choice.get("price", 0))
		var shortfall := price - int(player.gold)
		var requirement := "普通骰 D6"  # event_checks.roll 的普通检定固定掷一颗六面骰。
		if choice.die != "normal":
			requirement = "%s %d + 骰点" % [Checks.LABELS[choice.die], Selectors.combat_stat(player, choice.die, rules)]
		requirement += " ≥ %d" % choice.difficulty
		if price:
			requirement = "先付 %d 金币　%s" % [price, requirement]
		var benefits := PackedStringArray()
		if choice.success.has("hp"):
			benefits.append("生命 +%d" % choice.success.hp)
		if choice.success.has("gold"):
			benefits.append("金币 +%d" % Economy.gold_gain(player, choice.success.gold, rules))
		var gain := "成功  " + "、".join(benefits)
		var risk := "失败  生命 " + Values.signed(choice.failure.hp) if choice.failure.has("hp") else "失败  不退赌注"
		if shortfall > 0:
			risk = "还差 %d 金币" % shortfall
		var label := "%s　%s\n%s　%s" % [choice.name, requirement, gain, risk]
		entries.append({"id":id, "name":choice.name, "requirement":requirement, "gain":gain,
			"risk":risk, "label":label, "die":choice.die, "disabled":shortfall > 0})
	return entries
