extends RefCounted

## 头像、信息卡与详细档案共用的攻防明细。只在展示副本上还原尚未播到的变化。
const Values = preload("res://scripts/shared/data/description_values.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")

var visible: Dictionary
var held_attack_penalty: int
var _replaying := false
var _rules := Rules.load_rules()


func _init(player: Dictionary, pending: Array, battle: Dictionary = {}) -> void:
	visible = player.duplicate()
	visible.hp = Visual.visual_hp(player, pending, battle)
	visible.maxHp = Visual.visual_max_hp(player, pending)
	visible.baseAttack = Visual.visual_base_stat(player, "attack", pending)
	visible.baseDefense = Visual.visual_base_stat(player, "defense", pending)
	# 跨阶段移动尚未播到时，终极壁垒仍显示出发地的防御加成。
	visible.position = Visual.visual_position(player, pending)
	_replaying = player.get("pendingStatPenalty", false) or visible.baseAttack != player.baseAttack or visible.baseDefense != player.baseDefense
	_replaying = _replaying or visible.position != player.get("position", -1)
	_replaying = _replaying or visible.hp != player.get("hp", 0) or visible.maxHp != player.get("maxHp", 0)
	if not pending.is_empty():
		visible.scrolls = player.get("scrolls", []).filter(func(card: Dictionary) -> bool:
			return Visual.is_revealed(card.get("instanceId", ""), pending))
		_replaying = _replaying or visible.scrolls.size() != player.get("scrolls", []).size()
	held_attack_penalty = Selectors.held_attack_penalty(visible, _rules)
	for group: String in ["equipment", "blessings"]:
		visible[group] = []
		for item: Dictionary in player.get(group, []):
			if not Visual.is_revealed(item.instanceId, pending):
				_replaying = true
			elif _rules[group].has(item.kind):
				visible[group].append(item)


func describe(role: String, value: int, with_dice := false) -> Dictionary:
	var base: int = visible.baseAttack if role == "attack" else visible.baseDefense
	var label := "攻击" if role == "attack" else "防御"
	var parts := PackedStringArray()
	var total := base
	var types := ["statBonus", "dieSides", "diceCount"] if with_dice else ["statBonus"]
	for group: String in ["equipment", "blessings"]:
		for item: Dictionary in visible[group]:
			var source := visible.merged({"equipment": [], "blessings": [], "timedStatPenalties": []}, true)
			source[group].append(item)
			var changes := PackedStringArray()
			for type: String in types:
				var delta := Selectors.bonus(source, type, role, _rules)
				if delta:
					if type == "statBonus":
						total += delta
					var name: String = {"statBonus":label, "dieSides":"骰面", "diceCount":"骰数"}[type]
					changes.append("%s %s" % [name, Values.signed(delta)])
			if not changes.is_empty():
				parts.append("%s  %s" % [_rules[group][item.kind].name, " · ".join(changes)])
	if role == "attack" and held_attack_penalty > 0:
		total -= held_attack_penalty
		parts.append("虚弱  攻击 −%d" % held_attack_penalty)
	for penalty: Dictionary in visible.get("timedStatPenalties", []):
		var loss := maxi(0, int(penalty.get(role, 0)))
		if loss > 0:
			total -= loss
			var name: String = _rules.events.get(penalty.get("kind", ""), {}).get("name", "临时减益")
			parts.append("%s  %s −%d（剩余 %d 回合）" % [name, label, loss, penalty.remainingTurns])
	# 平时采用房主给出的实际值，变更尚未播到时才按可见状态重算。
	if _replaying or value < 0:
		value = Selectors.combat_stat(visible, role, _rules)
	if total < 0:
		parts.append("%s最低为 0" % label)
		total = 0
	if total != value:
		parts.append("其他修正 " + Values.signed(value - total))
	var change := Values.signed(value - base) if value != base else "0"
	var summary := "基础%s %d · 净修正 %s → %s %d" % [label, base, change, label, value]
	parts.insert(0, summary)
	return {"value": value, "summary": summary, "hint": "\n".join(parts)}
