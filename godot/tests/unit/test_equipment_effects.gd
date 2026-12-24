extends "res://tests/support/catalog_fixture.gd"

const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const Round = preload("res://scripts/shared/rules/battle_round.gd")
var data: Dictionary
var seen := {}


## 对含旧参数的装备执行真实回调，再将这些参数在副本里全部改值，逐条复测相同行为。
func run() -> void:
	var changed := r.duplicate(true)
	var hooks := []
	for id: String in changed.handlers:
		var params: Dictionary = changed.handlers[id].parameters
		if id.begins_with("equipment.") and params.keys().any(func(k): return k.begins_with("body.")):
			hooks.append(id)
			for k: String in params:
				params[k] = 999
	check.call(hooks.size() == 35, "旧参数回调清单变动时复核对应文案与行为")
	for rules: Dictionary in [r, changed]:
		data = rules
		seen.clear()
		_grants()
		_targets_and_hp()
		_opening_and_costs()
		_faces_and_memory()
		_damage()
		check.call(hooks.all(func(id): return seen.has(id)), "所有旧参数装备回调均已触发")


func _effect(id: String, timing: String, extra: Dictionary = {}, item: Dictionary = {}) -> Dictionary:
	var effect: Dictionary = data.equipment[id].effects[timing]
	var costs := []
	var context := {"item":item, "modifiers":Round.new_roll_modifiers(), "dieKind":"attack", "costs":costs,
		"addBattleLog":func(_s): pass, "player":{"name":"旅人"},
		"reduceDamage":func(n): costs.append(n), "loseHp":func(n, _s): costs.append(n)}
	context.merge(extra, true)
	if Handlers.dispatch_effect(effect, context, data).ok:
		seen[effect.handler] = true
	return context


func _before(id: String, role: String, item: Dictionary = {}, extra: Dictionary = {}) -> Dictionary:
	return _effect(id, "beforeRoll", extra.merged({"dieKind":role}), item).modifiers


func _grants() -> void:
	var total := 0
	for id: String in c.equipment:
		for block: Dictionary in c.equipment[id].descriptionBlocks:
			if not block.has("grant"):
				continue
			var granted := []
			_effect(id, "onBattleStart", {"grantBattleScroll":func(kind): granted.append(kind)})
			check.call(granted == [block.grant] and "开战时获得 1 张同名临时" in c.equipment[id].description,
				"开战实际赠牌与同名卷轴说明一致 " + id)
			total += 1
	check.call(total == 5, "同名牌生成行逐件核对")


func _targets_and_hp() -> void:
	for battle: Dictionary in [{"kind":"pvp"}, {"kind":"pve", "enemyId":"wolf"},
			{"kind":"pve", "enemyId":"wolf", "enemyAffix":"agile"}, {"kind":"pve", "enemyId":"golem"},
			{"kind":"boss", "enemyId":"dragon"}]:
		var applies: bool = battle.has("enemyAffix") or battle.get("enemyId") in ["golem", "dragon"]
		var context := {"battle":battle}
		check.call(_effect("coldIronSpear", "afterRoll", context).modifiers.bonusDamage == (3 if applies else 0)
			and _before("gamekeepersBoots", "defense", {}, context).get("sidesOverride", 6) == (7 if applies else 6)
			and not _before("gamekeepersBoots", "attack", {}, context).has("sidesOverride"),
			"寒铁长枪和护卫靴的实际目标 " + str(battle))
	for hp in [5, 6, 7, 9, 10, 11]:
		var context := {"ownHp":hp, "ownMaxHp":20, "opponentHp":hp, "opponentMaxHp":20}
		check.call(_before("monsterHunterBlade", "attack", {}, context).flatBonus == int(hp < 10)
			and _before("namelessKnightArmor", "defense", {}, context).get("sidesOverride", 6) == 6 + int(hp < 6)
			and _before("bloodOathRing", "attack", {}, context).dieSidesBonus == (2 if hp < 10 else 0),
			"猎魔短刃看目标，遗甲和指环看自己，严格低于生命门槛 " + str(hp))


func _opening_and_costs() -> void:
	for chance: float in [0.499, 0.5]:
		var random := func(): return chance
		for id: String in ["blankTalisman", "sunchaserBoots"]:
			var item := {}
			_effect(id, "onBattleStart", {"random":random}, item)
			for role: String in ["attack", "defense"]:
				var chosen := (role == "attack") == (chance < 0.5)
				var mods := _before(id, role, item)
				check.call(mods.flatBonus == (3 if chosen and id == "sunchaserBoots" else 0)
					and mods.get("sidesOverride", 6) == (8 if chosen and id == "blankTalisman" else 6),
					id + " 开战等概率二选一 " + role)
		for total: int in [5, 6]:
			var roll := {"random":random, "attackTotal":total, "defenseTotal":5}
			check.call(_effect("bloodthirstyBattleplate", "afterOpposedRoll", roll).modifiers.bonusDamage ==
				(0 if total == 5 else (1 if chance < 0.5 else 2)), "嗜血战甲在攻击总值更高时等概率增加伤害")
	for id: String in ["blackSunShard", "frayedBracers"]:
		check.call(_effect(id, "onScrollUsed").costs == [1], id + " 每张卷轴自损一点")
	var item := {}
	for role: String in ["attack", "defense"]:
		check.call(_before("reverseHourglass", role, item).extraDice == 1 and _before("reverseHourglass", role, item).extraDice == 0,
			"逆刻沙漏分开消耗首次攻防 " + role)
	for id: String in ["lynxBoots", "dawnHalberd", "whetstoneDagger"]:
		item = {}
		check.call(_before(id, "attack", item).minimumRoll == (4 if id == "dawnHalberd" else 2)
			and _before(id, "attack", item).minimumRoll == (2 if id == "whetstoneDagger" else 1), id + " 首击或常驻保底")
	item = {}
	check.call(_before("runnersBoots", "defense", item).sidesOverride == 7
		and not _before("runnersBoots", "defense", item).has("sidesOverride"), "逃亡者短靴仅首次防守加面")
	for n in [1, 2]:
		check.call(_before("stormstepBoots", "attack", {}, {"battle":{"round":n}}).extraDice == int(n == 1),
			"迅雷战靴仅第一轮进攻加骰")


func _faces_and_memory() -> void:
	var sword := _before("blackIronGreatsword", "attack")
	check.call(sword.rollSelection == "lowest" and sword.rollAttempts == 2, "黑铁巨剑掷两次取低")
	var rapier := {}
	for face in [1, 2, 3]:
		var roll := {"roll":{"dice":[face, 6], "sum":face + 6, "sides":6}}
		check.call(_effect("oldKnightSword", "afterRoll", roll).modifiers.bonusDamage == 1, "旧骑士长剑在任一攻击骰达到上限时追加伤害")
		check.call(_effect("twinRapier", "afterRoll", roll, rapier).modifiers.flatBonus == int(face != 1)
			and _effect("twinRapier", "afterRoll", roll, rapier).modifiers.flatBonus == 0, "双生刺剑比较相邻首颗攻击骰")
		for id: String in ["momentumHammer", "echoBlade", "starbreakerSword"]:
			var item := {}
			_effect(id, "afterRoll", roll, item)
			var role := "defense" if id == "echoBlade" else "attack"
			var field := "extraDice" if id == "starbreakerSword" else "flatBonus"
			var expected := {"momentumHammer":2 if face <= 2 else 0, "echoBlade":floori((face + 6) / 2.0), "starbreakerSword":1}
			check.call(_before(id, role, item)[field] == expected[id] and _before(id, role, item)[field] == 0,
				id + " 骰面触发后仅下一次生效")
	for role: String in ["attack", "defense"]:
		var item := {}
		var other := "defense" if role == "attack" else "attack"
		var roll := {"dieKind":role, "roll":{"dice":[5, 1]}}
		_effect("warDrumEarring", "afterRoll", roll, item)
		check.call(_before("warDrumEarring", other, item).flatBonus == 3 and _before("warDrumEarring", other, item).flatBonus == 0,
			"战鼓耳坠掷出 1 后下次反向加值 " + role)
		check.call(_effect("stoneheartArmor", "afterRoll", roll).modifiers.damageReduction == (3 if role == "defense" else 0),
			"岩心甲仅防御骰掷出 1 时减伤")


func _damage() -> void:
	for defense: int in [4, 5, 6]:
		var totals := {"attackTotal":5, "defenseTotal":defense}
		var mods: Dictionary = _effect("steadfastCloak", "afterDefensiveOpposedRoll", totals).modifiers
		check.call(mods.flatBonus == 0 and mods.damageReduction == (2 if defense < 5 else 0),
			"坚毅披风仅在防御总值较低时减免 2 点伤害，不改变总值")
	for id: String in ["ashenIronCuirass", "waningMoonCuirass"]:
		var item := {}
		check.call(_effect(id, "beforeDamage", {"incoming":0}, item).costs.is_empty()
			and _effect(id, "beforeDamage", {"incoming":5}, item).costs == ([1] if id == "ashenIronCuirass" else [3])
			and _effect(id, "beforeDamage", {"incoming":5}, item).costs.is_empty(), id + " 首次正伤害减免")
	for n in [3, 4]:
		var hit := {"incoming":5, "battle":{"round":n}}
		check.call(_effect("duskBellPlate", "beforeDamage", hit).costs == ([2] if n == 4 else []), "暮钟板甲从第四轮起减伤")
	for n in [0, 1]:
		var item := {}
		_effect("parryShield", "beforeDamage", {"incoming":n}, item)
		check.call(_before("parryShield", "attack", item).get("sidesOverride", 6) == (10 if n == 0 else 6)
			and not _before("parryShield", "attack", item).has("sidesOverride"), "招架盾仅零伤后一次加面")
		item = {}
		_effect("crackedBulwark", "beforeDamage", {"incoming":n}, item)
		for repeat in 2:
			check.call(_before("crackedBulwark", "defense", item).get("sidesOverride", 6) == 6 - n,
				"裂口重盾首次受伤后持续降面")
