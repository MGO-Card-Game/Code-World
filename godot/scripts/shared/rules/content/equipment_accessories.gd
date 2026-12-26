extends RefCounted

const TALISMAN_ATTACK := 1
const TALISMAN_DEFENSE := 2
const WAR_DRUM_ATTACK := 1
const WAR_DRUM_DEFENSE := 2
const HOURGLASS_ATTACK_SPENT := 1
const HOURGLASS_DEFENSE_SPENT := 2


static func black_sun_on_scroll_used(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.loseHp.call(1, "黑日碎片吞下余烬，%s失去 1 点生命。" % context.player.name)


static func blank_talisman_battle_start(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	var attack: bool = context.random.call() < 0.5
	context.item.battleMemo = TALISMAN_ATTACK if attack else TALISMAN_DEFENSE
	var die_name := "攻击" if attack else "防御"
	context.addBattleLog.call("空白护符浮现出%s的纹路，本场%s骰上限 +2。" % [die_name, die_name])


static func blank_talisman_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	var engraved := TALISMAN_ATTACK if context.dieKind == "attack" else TALISMAN_DEFENSE
	if context.item.get("battleMemo") == engraved:
		context.modifiers.sidesOverride = int(context.modifiers.get("sidesOverride", 6)) + 2


static func blood_oath_before_roll(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.ownHp * 2 < context.ownMaxHp:
		var bonus := int(parameters.bonus)
		context.modifiers.dieSidesBonus += bonus
		context.addBattleLog.call("血誓指环回应伤势，本次骰子上限 +%d。" % bonus)


static func cracked_die_face_battle_start(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.grantBattleScroll.call("crackedDieFaceLock")


static func fate_coin_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.modifiers.extremeFaces = true


static func fate_crown_battle_start(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.grantBattleScroll.call("fateCrownDecree")


static func frayed_bracers_on_scroll_used(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.loseHp.call(1, "破损护腕的裂口渗出血来，%s失去 1 点生命。" % context.player.name)


static func herb_pouch_battle_start(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.ownHp < context.ownMaxHp:
		context.heal.call(int(parameters.heal), "草药囊")


static func kings_ring_after_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind != "attack":
		return
	# 只记在本段攻击的修正里。同名双戒共用一次判定，下一段重新读取选中的骰点。
	var notes: Dictionary = context.modifiers.get_or_add("attackNotes", {})
	if notes.has(context.item.kind):
		return
	var threshold := ceili(context.roll.sides / 2.0)
	for face: int in context.roll.dice:
		if face <= threshold:
			context.modifiers.preventAttackDamage = true
			notes[context.item.kind] = "王者之戒出现低点，本次攻击不造成伤害"
			return
	context.modifiers.ignoreDefensePercent = 100
	notes[context.item.kind] = "王者之戒全部高点，无视防御总值"


static func lure_horn_battle_start(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	context.grantBattleScroll.call("lureHornTaunt")


static func resonance_bell_before_roll(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.battle["choice" + context.side.to_upper()].status == "chosen":
		var bonus := int(parameters.bonus)
		context.modifiers.flatBonus += bonus
		var die_name := "攻击" if context.dieKind == "attack" else "防御"
		context.addBattleLog.call("共鸣铃随卷轴响起，本次%s总值 +%d。" % [die_name, bonus])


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


static func stone_ring_before_damage(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.side != context.battle.attacker:
		context.capDamage.call(int(parameters.roundCap) - context.defenseDamageTaken)


static func twin_jade_after_roll(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.roll.dice.size() >= int(parameters.minimumDice):
		var bonus := int(parameters.bonus)
		context.modifiers.flatBonus += bonus
		var die_name := "攻击" if context.dieKind == "attack" else "防御"
		context.addBattleLog.call("双环玉佩相击，本次%s总值 +%d。" % [die_name, bonus])


static func wolf_fang_after_roll(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "attack" and context.roll.dice[0] % 2 == 1:
		var bonus := int(parameters.bonus)
		context.modifiers.flatBonus += bonus
		context.addBattleLog.call("首颗攻击骰为奇数，狼牙坠使本次攻击总值 +%d。" % bonus)


static func war_drum_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	var attack: bool = context.dieKind == "attack"
	var expected := WAR_DRUM_ATTACK if attack else WAR_DRUM_DEFENSE
	if context.item.get("battleMemo") == expected:
		context.item.erase("battleMemo")
		context.modifiers.flatBonus += 3
		var die_name := "攻击" if attack else "防御"
		context.addBattleLog.call("战鼓耳坠擂响回拍，本次%s总值 +3。" % die_name)


static func war_drum_after_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if 1 in context.roll.dice:
		var attack: bool = context.dieKind == "attack"
		context.item.battleMemo = WAR_DRUM_DEFENSE if attack else WAR_DRUM_ATTACK
		var next_die_name := "防御" if attack else "攻击"
		context.addBattleLog.call("战鼓耳坠收下低沉鼓点，下一次%s总值 +3。" % next_die_name)
