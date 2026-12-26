extends RefCounted

const Values = preload("res://scripts/shared/data/description_values.gd")
const RulesData = preload("res://scripts/shared/data/rules_data.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")


static func describe(player: Dictionary, removed: Dictionary, offered := {}, changes_only := false) -> String:
	var result := compare(player, removed, offered, false, changes_only)
	var parts := PackedStringArray()
	if not offered.is_empty():
		parts.append("回收 +%d 金币" % result.gold)
	if removed.is_empty():
		parts.append("保留原装备")
	elif not result.delta.is_empty():
		parts.append(result.delta)
	return "装备的特殊效果失效" if parts.is_empty() else "    ".join(parts)


## 在玩家副本上按结算顺序计算。金额单独给按钮使用，不从预览文案反解析。
static func compare(player: Dictionary, removed: Dictionary, offered: Dictionary, blessing: bool, changes_only := true) -> Dictionary:
	var data := RulesData.load_rules()
	var copy := player.duplicate(true)
	var scratch := {"nextEventId": 1, "lastEvents": []}
	var gold := 0
	if blessing:
		Blessings.detach_blessing(scratch, copy, data, removed.instanceId)
		Blessings.apply_blessing(scratch, copy, offered.duplicate(true), data)
	elif not removed.is_empty():
		Resources.remove_equipment_stats(scratch, copy, removed.instanceId, data)
		if not offered.is_empty():
			Resources.apply_equipment_stats(scratch, copy, offered.duplicate(true), data)
	if not blessing and not offered.is_empty():
		var salvaged := offered if removed.is_empty() else removed
		gold = Economy.salvage_equipment(scratch, copy, salvaged, data)
	return {"gold": gold, "delta": "" if removed.is_empty() else _delta(player, copy, data, changes_only)}


static func _delta(player: Dictionary, copy: Dictionary, data: Dictionary, changes_only: bool) -> String:
	var parts := PackedStringArray()
	for stat: String in ["attack", "defense"]:
		var before := Selectors.combat_stat(player, stat, data)
		var after := Selectors.combat_stat(copy, stat, data)
		if changes_only and before == after:
			continue
		parts.append("%s %d → %d" % ["攻击" if stat == "attack" else "防御", before, after])
	if copy.maxHp != player.maxHp or copy.hp != player.hp:
		parts.append("生命 %d/%d → %d/%d" % [player.hp, player.maxHp, copy.hp, copy.maxHp])
	var previous := Resources.Hand.limit(player, data)
	var capacity := Resources.Hand.limit(copy, data)
	if capacity != previous:
		parts.append("手牌上限 %d → %d" % [previous, capacity])
		var excess := Resources.Hand.count(copy) - capacity
		if excess > 0:
			parts.append("需弃掉 %d 张卷轴" % excess)
	var old_move := Selectors.movement_dice(player, data)
	var new_move := Selectors.movement_dice(copy, data)
	if old_move != new_move:
		parts.append("移动 %s → %s" % [Values.dice(old_move.x, old_move.y), Values.dice(new_move.x, new_move.y)])
	for die: String in ["attack", "defense", "initiative"]:
		var label: String = {"attack":"攻击", "defense":"防御", "initiative":"先攻"}[die]
		var delta := Selectors.bonus(copy, "dieSides", die, data) - Selectors.bonus(player, "dieSides", die, data)
		if delta:
			parts.append("%s骰上限 %s" % [label, Values.signed(delta)])
		var count := Selectors.bonus(copy, "diceCount", die, data) - Selectors.bonus(player, "diceCount", die, data)
		if count:
			parts.append("%s骰数量 %s" % [label, Values.signed(count)])
	return "    ".join(parts)
