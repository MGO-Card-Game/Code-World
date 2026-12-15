extends RefCounted

const TALISMAN_ATTACK := 1
const TALISMAN_DEFENSE := 2
const WAR_DRUM_ATTACK := 1
const WAR_DRUM_DEFENSE := 2
const HOURGLASS_ATTACK_SPENT := 1
const HOURGLASS_DEFENSE_SPENT := 2


static func black_sun_on_scroll_used(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.loseHp.call(1, "黑日碎片吞下余烬，%s损失 1 点生命。" % context.player.name)


static func blank_talisman_battle_start(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	var attack: bool = context.random.call() < 0.5
	context.item.battleMemo = TALISMAN_ATTACK if attack else TALISMAN_DEFENSE
	var die_name := "攻击" if attack else "防御"
	context.addBattleLog.call("空白护符浮现出%s的纹路，本场%s骰上限 +2。" % [die_name, die_name])


static func blank_talisman_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	var engraved := TALISMAN_ATTACK if context.dieKind == "attack" else TALISMAN_DEFENSE
	if context.item.get("battleMemo") == engraved:
		context.modifiers.sidesOverride = int(context.modifiers.get("sidesOverride", 6)) + 2


static func blood_oath_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.ownHp * 2 < context.ownMaxHp:
		context.modifiers.sidesOverride = int(context.modifiers.get("sidesOverride", 6)) + 1
		context.addBattleLog.call("血誓指环回应伤势，本次骰子上限 +1。")


static func cracked_die_face_battle_start(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.grantBattleScroll.call("crackedDieFaceLock")


static func fate_coin_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.modifiers.extremeFaces = true


static func fate_crown_battle_start(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.grantBattleScroll.call("fateCrownDecree")


static func frayed_bracers_on_scroll_used(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.loseHp.call(1, "破损护腕的裂口渗出血来，%s损失 1 点生命。" % context.player.name)


static func lure_horn_battle_start(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.grantBattleScroll.call("lureHornTaunt")


static func reverse_hourglass_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	var attack: bool = context.dieKind == "attack"
	var spent_flag := HOURGLASS_ATTACK_SPENT if attack else HOURGLASS_DEFENSE_SPENT
	var spent := int(context.item.get("battleMemo", 0))
	if (spent & spent_flag) == 0:
		context.item.battleMemo = spent | spent_flag
		context.modifiers.extraDice += 1
		var die_name := "攻击" if attack else "防御"
		context.addBattleLog.call("逆刻沙漏倒转片刻，本场首次%s，%s骰数量 +1。" % [die_name, die_name])


static func scavengers_satchel_battle_start(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.grantBattleScroll.call("scavengersSatchelGuard")


static func war_drum_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	var attack: bool = context.dieKind == "attack"
	var expected := WAR_DRUM_ATTACK if attack else WAR_DRUM_DEFENSE
	if context.item.get("battleMemo") == expected:
		context.item.erase("battleMemo")
		context.modifiers.flatBonus += 3
		var die_name := "攻击" if attack else "防御"
		context.addBattleLog.call("战鼓耳坠擂响回拍，本次%s +3。" % die_name)


static func war_drum_after_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if 1 in context.roll.dice:
		var attack: bool = context.dieKind == "attack"
		context.item.battleMemo = WAR_DRUM_DEFENSE if attack else WAR_DRUM_ATTACK
		var next_die_name := "防御" if attack else "攻击"
		context.addBattleLog.call("战鼓耳坠收下低沉鼓点，下一次%s +3。" % next_die_name)
