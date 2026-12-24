extends "res://tests/support/catalog_fixture.gd"

const Economy = preload("res://scripts/shared/rules/economy.gd")
const Text = Catalog.CardDescription
const Values = Text.Values
const COUNTS := {"scrolls":60, "equipment":88, "blessings":12, "eliteAffixes":8, "enemies":21, "mapEvents":25}

# 从 0 计块序号，保留同块数字的顺序与重复次数。逐项语义、实际处理器与用例见 Phase 3 文案清单。
const LITERALS := {
	"anywhereDoor#0":"1", "bodySwap#0":"1", "caltrop#0":"1,1", "disarm#0":"1,1",
	"dodge#0":"0", "duelContract#0":"1", "explosiveTrap#0":"1", "extortion#0":"1",
	"moonwalk#0":"1", "pitfallTrap#0":"1", "pitfallTrap#1":"1", "plunder#0":"1,1",
	"remoteDice#0":"1", "shortRangeTeleportCharm#0":"1", "thickArmor#0":"0",
	"townPortal#0":"1", "tripwire#0":"1",
	"ashenIronCuirass#1":"1", "blackSunShard#1":"1,1", "blankTalisman#0":"2,50",
	"bloodOathRing#0":"50", "bloodthirstyBattleplate#1":"1,2,50", "coldIronSpear#1":"3",
	"crackedBulwark#1":"1", "dawnHalberd#1":"4", "dragonFang#1":"50,1",
	"duskBellPlate#1":"4,2", "echoBlade#1":"50", "fateCoin#1":"1,50",
	"formationBreakerAxe#1":"1", "frayedBracers#1":"1,1", "gamekeepersBoots#1":"1",
	"lynxBoots#1":"2", "momentumHammer#1":"1,2,2", "luckySpear#0":"2",
	"monsterHunterBlade#1":"50,1", "namelessKnightArmor#1":"30,1", "oldKnightSword#1":"1",
	"parryShield#0":"0,4", "resonanceBell#0":"1", "reverseHourglass#0":"1",
	"runnersBoots#1":"1", "starbreakerSword#1":"1",
	"softArmor#1":"0", "stoneheartArmor#1":"1,3", "stormstepBoots#1":"1,1",
	"sunchaserBoots#1":"3,3,50", "twinRapier#1":"1", "undyingKingPlate#1":"50",
	"vanguardBoots#1":"1", "warDrumEarring#1":"1,3", "warDrumEarring#2":"1,3",
	"whetstoneDagger#1":"2", "wornIronArmor#1":"1", "scrollArsenal#0":"1",
	"scrollArsenal#1":"1", "unlimitedBlades#0":"1", "dragon/真·巨龙打击#2":"0",
	"ragingBear/激怒#0":"1", "uncannyFlesh/崩解#0":"0", "uncannyFlesh/膨胀#0":"2,3",
	"requisition#0":"1",
}
var _digits := RegEx.create_from_string("[0-9]+")
var _joined_damage := RegEx.create_from_string("(攻击|普攻)伤害")
var _bad_format := RegEx.create_from_string(r"-[0-9]|[0-9]d[0-9]|\b1D[0-9]|×\S|\S×|\d\s+%")
var _literals := {}


func run() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.CATALOG_PATH))
	var before := raw.duplicate(true)
	var rules_before := r.duplicate(true)
	var errors := PackedStringArray()
	var result := Text.expand(raw, r, errors)
	check.call(errors.is_empty() and result == c and raw == before and r == rules_before, "展开只生成目录副本，原始块与规则保持原样")
	var total := 0
	var descriptions := 0
	for table: String in COUNTS:
		check.call(raw[table].size() == COUNTS[table], "目录条目总数 " + table)
		for id: String in raw[table]:
			total += 1
			var item: Dictionary = raw[table][id]
			var info: Dictionary = result[table][id]
			var rule: Dictionary = r[Text.TABLES[table]][id]
			if table == "enemies":
				var abilities: Array = rule.get("abilities", [])
				check.call(item.abilities.size() == abilities.size(), "敌人技能数量 " + id)
				for i in abilities.size():
					_entry(id + "/" + item.abilities[i].name, item.abilities[i], info.abilities[i], abilities[i])
					descriptions += 1
			else:
				_entry(id, item, info, rule)
				descriptions += 1
	check.call(total == 214 and descriptions == 213, "全部目录 ID 与技能正文均已覆盖")
	check.call(raw.keywords.size() == 9 and raw.ruleTerms.size() == 26 and raw.statGrowth.size() == 3
		and raw.statGrowth == r.growth.stats, "关键词、规则术语和成长选项齐全")
	for removed: String in ["compareRolls", "ignoreDefense", "directDamage", "preRollDamage", "damageCap", "selfCost", "damage",
			"freeMovement", "normalMovement", "needsTarget", "fixedRoll", "highestFace"]:
		check.call(not c.keywords.has(removed), "已移除的关键词与通用术语不作标签 " + removed)
	var sample := {"descriptionBlocks":[{"effect":0, "text":"造成 {amount} 点真实伤害。"}], "keywords":["trueDamage"]}
	var effect := {"type":"trueDamage", "amount":7}
	sample.description = Text.compose(sample, {"effects":[effect]}, c, r)
	check.call(sample.description == "造成 7 点【真实伤害】。" and Catalog.detail_text(sample).contains(c.keywords.trueDamage.rule)
		and Catalog.CastSummary.compose(sample, [effect], {}, c) == "造成 7 点【真实伤害】", "预留真伤支持卡面、规则详情和出牌摘要")
	check.call(_literals == LITERALS, "无遗漏或过期的直写数值登记")
	_wording()
	_instances_and_casts()
	_substitutions()
	_invalid(raw)
	check.call(r == rules_before and c == result, "改值和反例都在独立副本执行")


func _entry(id: String, item: Dictionary, info: Dictionary, rule: Dictionary) -> void:
	var key: String = id + "/" + info.name
	check.call(item.name == rule.name and item.has("description") != item.has("descriptionBlocks"), "名称与正文来源唯一 " + key)
	check.call(info.get("keywords", []) == rule.get("keywords", []), "关键词及顺序与规则一致 " + key)
	var blocks: Array = item.get("descriptionBlocks", [{"text":item.get("description", "")}])
	for i in blocks.size():
		var digits := PackedStringArray()
		for hit: RegExMatch in _digits.search_all(blocks[i].get("text", "")):
			digits.append(hit.get_string())
		if not digits.is_empty():
			var path := "%s#%d" % [id, i]
			_literals[path] = ",".join(digits)
			check.call(LITERALS.get(path) == _literals[path], "块内直写数字有行为依据 " + path)
	var text: String = info.description
	check.call("比点" not in text and not _joined_damage.search(text), "触发条件和伤害数值分开表达 " + key)
	var ending: String = {"lakeGoddess":"？”", "scrollCollector":"。”"}.get(id, "。")
	check.call(text.ends_with(ending) and "。。" not in text and not _bad_format.search(text), "句末、骰子与数值格式 " + key)
	check.call(text.count("【") == rule.get("keywords", []).size() + int(id == "ultimateWall")
		and text.count("【") == text.count("】"), "只标注已声明的关键词与独立标题 " + key)
	check.call(not text.is_empty() and "{" not in text and "}" not in text and ".0" not in text, "正文展开 " + key)
	var detail := Catalog.detail_text(info)
	check.call("trueDamage" not in rule.get("keywords", []) and "真实伤害" not in text, "现有内容不使用真伤 " + key)
	for term: String in item.get("terms", []):
		var entry := Catalog.rule_term_info(term)
		check.call(text.contains(entry.label) and not text.contains("【%s】" % entry.label) and detail.count(entry.rule) == 1,
			"术语仅在详情解释一次，正文不加标签 " + key)
	check.call(detail.begins_with(text), "详情保留原正文 " + key)
	for tag: String in rule.get("keywords", []):
		var keyword := Catalog.keyword_info(tag)
		var marked := 0
		for word: String in keyword.get("forms", [keyword.label]):
			marked += text.count("【%s】" % word)
		check.call(marked == 1 and Text.mark_keywords(text, [tag], c.keywords) == text, "关键词只标记一次 " + key + "/" + tag)
		check.call(detail.count("【%s】%s" % [keyword.label, keyword.rule]) == 1, "详情只解释一次 " + key + "/" + tag)


func _wording() -> void:
	check.call(c.equipment.shieldbreakerMace.description == "攻击骰上限 +1。\n攻击时，若你的攻击总值低于对方的防御总值，本次伤害 +2。",
		"破盾钉锤明确标出触发视角和本次伤害加成")
	check.call(c.ruleTerms.baseAttack.label == "基础攻击" and c.ruleTerms.baseDefense.label == "基础防御"
		and c.statGrowth.attack.name == "基础攻击 +1" and c.statGrowth.defense.name == "基础防御 +1", "区分成长和当前属性")
	check.call(c.blessings.giantStrength.description == "攻击 +2。" and c.blessings.dragonScale.description == "防御 +2。"
		and c.equipment.sword.description == "攻击 +1。" and c.equipment.shield.description == "防御 +1。", "装备与赐福改变当前属性")
	check.call(c.scrolls.might.description == "本次攻击总值 +3。" and c.scrolls.guard.description == "本次防御总值 +3。"
		and c.equipment.scavengersSatchel.description.contains("本次防御总值 +2。"), "卷轴及其临时副本修正总值")
	check.call(c.enemies.uncannyFlesh.abilities[1].description == "第 2 次攻击时，攻击总值 +1。第 3 次攻击时，攻击总值 +2。", "膨胀显示总值增量")
	var expected := {
		"explosiveTrap":"【陷阱】踩中后失去 6 点生命，至少保留 1 点生命。",
		"paralysisTrap":"【陷阱】踩中后，下个地图回合跳过移动骰。重复中招不延长，仍可抽牌、出牌和交易。",
		"pitfallTrap":"【陷阱】踩中后失去 2 点生命，至少保留 1 点生命。\n下次移动骰总步数 −2，至少走 1 步。",
		"plague":"【陷阱】踩中后获得一张「虚弱」，持有时攻击 −1。",
		"steelHeartPotion":"防守时恢复 5 点生命。\n本轮防御骰上限 +2。",
		"strengthPotion":"攻击时恢复 5 点生命。\n本轮攻击骰上限 +2。",
		"bruteThrow":"需武器。按当前品质 N/R/SR/PR 造成 3/5/7/9 点伤害。\n保留武器。若战斗继续，再进行普通攻击。",
		"weakness":"每持有一张，攻击 −1。\n无法打出，可在 PvP 战败后交付。可卖 1 金币或找收藏家换 N 牌。",
	}
	for id: String in expected:
		check.call(c.scrolls[id].description == expected[id], "WO36 生效对象、时机、代价和句末 " + id)
	for id: String in ["coldIronSpear", "gamekeepersBoots"]:
		check.call("\n对【强敌】时，" in c.equipment[id].description and "eliteOnly" in c.equipment[id].keywords,
			"装备对强敌触发加成 " + id)
	for id: String in ["decapitationOrder", "headhuntOrder"]:
		check.call(c.scrolls[id].description.begins_with("仅可对【强敌】使用。"), "卷轴限对强敌使用 " + id)
	check.call(c.scrolls.frenzy.description == "本次每颗攻击骰【取高】。"
		and Catalog.cast_summary("frenzy", c.scrolls.frenzy, {}) == "每颗骰取高"
		and "优先取低" in c.keywords.takeHigh.rule, "狂暴卷轴只写取高，冲突规则见释义")
	for id: String in ["bloodOathRing", "monsterHunterBlade", "dragonFang"]:
		check.call("生命低于上限的 50%" in c.equipment[id].description, "严格半血 " + id)
	check.call("己方攻击选牌前" in c.equipment.dragonFang.description and "「巨龙打击」的临时副本" in c.equipment.dragonFang.description
		and "自身生命低于上限的 30%" in c.equipment.namelessKnightArmor.description, "发牌条件与遗甲的独立门槛")
	check.call(c.equipment.luckySpear.description == "普攻固定掷 2D4。异点取较高值，同点则点数之和 × 2。",
		"固定骰数量、异点和同点计算顺序")
	check.call(not c.ruleTerms.has("highestFace") and c.equipment.fateCoin.keywords.is_empty()
		and "每颗攻击骰和防御骰只掷出 1 或上限值，各 50%。随后依次应用保底和固定点数效果。" in c.equipment.fateCoin.description,
		"命运硬币使用骰子上限值，保留效果处理顺序")
	check.call(c.scrolls.anywhereDoor.description == "【传送】至本阶段任意 1 格。"
		and c.scrolls.leapForward.description == "沿环路前进 4 格，结算沿途和落点。"
		and c.scrolls.firstAidBandage.description == "恢复 3 点生命。", "地图用牌省略默认代价，区分传送与沿途结算")
	check.call(c.scrolls.moonwalk.description == "选 1 名玩家（含自己），使其沿环路后退 2 格，仅结算落点。"
		and c.scrolls.bodySwap.description.begins_with("【跳过移动】选 1 名同区域的其他玩家")
		and c.scrolls.duelContract.description.begins_with("【跳过移动】选 1 名可参战的其他玩家"), "卡面写明目标和移动例外")
	check.call(c.scrolls.battlefieldMedicine.description == "恢复 5 点生命。\n地图上使用时【跳过移动】。\n战斗中使用时跳过下次移动骰。",
		"战地药剂仅在地图说明中标记跳过移动")
	var fixed := "本次攻防首颗骰固定掷出 4 点（不超过骰子上限）。"
	check.call(c.scrolls.crackedDieFaceLock.description == "【临时】" + fixed
		and c.equipment.crackedDieFace.description.ends_with(fixed)
		and Catalog.cast_summary("crackedDieFaceLock", c.scrolls.crackedDieFaceLock, {}) == "首颗骰固定掷出 4 点\n不超过骰子上限",
		"裂纹骰面的赠牌、装备和亮牌均直接说明固定点数与上限")
	check.call(c.eliteAffixes.venomous.description == "攻击时，本次伤害 +1。"
		and c.eliteAffixes.cornered.description == "自身生命低于上限的 50% 时，攻击总值 +3。", "淬毒和濒死反扑")
	check.call(c.enemies.frostFang.abilities[0].description == "自身生命高于上限的 50% 时，攻击总值 +2。"
		and c.enemies.frostFang.abilities[1].description == "每次对玩家造成伤害时，玩家下次攻击总值 −2。", "霜锋与霜冻对象")
	var dragon: Array = c.enemies.dragon.abilities
	check.call(dragon[1].description == "生命低于 70 点时，攻击总值 +2，攻击骰改为 D8。\n防御总值 −2，防御骰恢复为 D6。"
		and dragon[2].description == "生命低于 40 点时，攻击总值再 +2。\n每次攻击掷骰前，造成 10 点伤害。\n先扣除目标当前防御，最低为 0，再结算受击装备。",
		"暴怒与真·巨龙打击按点数判断，技能独自注明防御抵扣")
	check.call(c.mapEvents.lakeGoddess.description.count("%s") == 1 and c.mapEvents.coinRain.description == "掷 D6，获得点数 × 50 金币。"
		and c.mapEvents.hotSpring.description == "掷 D10，恢复等量生命。", "保留武器名引用，事件骰统一省略单颗数量")
	check.call(c.blessings.steadyAdvance.description == "移动骰固定为 D4，无需投掷，可自选可达步数。"
		and "金币收益 +30%，向下取整。" in c.blessings.midasTouch.description, "移动骰规格与金币增幅")
	for id: String in ["fate", "mithrilDieSeal", "octahedralDieSeal"]:
		check.call(c.scrolls[id].description == "本次攻击骰或防御骰的基础面数改为 %d。" % r.scrolls[id].effects[0].sides
			and c.scrolls[id].name == r.scrolls[id].name, "保留正式名称及基础面数 " + id)


func _instances_and_casts() -> void:
	var base := Catalog.equipment_info("sword").duplicate(true)
	var item := {"kind":"sword", "enhanced":true, "inscription":"might", "lakeAttackBonus":1}
	var before := item.duplicate(true)
	var actual := Catalog.equipped_info(item)
	check.call(actual.forged and actual.description == base.description
		+ "\n强化 · 攻击 +1\n铭刻 · 开战时获得 1 张「力量卷轴」的临时副本\n湖中女神 · 武器攻击 +1"
		and item == before and Catalog.equipment_info("sword") == base, "加工和女神加成各占一行，不改原件")
	var lake := Catalog.equipped_info({"kind":"sword", "lakeAttackBonus":2})
	check.call(not lake.forged and lake.description == base.description + "\n湖中女神 · 武器攻击 +2", "女神单独加成不点亮锻造标记")
	var knife := Catalog.equipped_info({"kind":"sigilCarversKnife", "inscription":"might"})
	check.call(knife.description.ends_with("\n铭刻 · 开战时获得 2 张「力量卷轴」的临时副本"), "铭刻读取实际副本数")
	var traps := {
		"explosiveTrap":"踩中后失去 6 点生命，至少保留 1 点生命",
		"paralysisTrap":"踩中后，下个地图回合跳过移动骰\n重复中招不延长，仍可抽牌、出牌和交易",
		"pitfallTrap":"踩中后失去 2 点生命，至少保留 1 点生命\n下次移动骰总步数 −2，至少走 1 步",
		"plague":"踩中后获得一张「虚弱」，持有时攻击 −1",
	}
	for id: String in c.scrolls:
		var card := Catalog.held_scroll_info({"kind":id, "temporary":true})
		check.call(card.description.count("【临时】") == 1 and card.keywords.count("battleOnly") == 1
			and Catalog.detail_text(card).count(c.keywords.battleOnly.rule) == 1, "临时卷轴只加一次限定说明 " + id)
		var info: Dictionary = c.scrolls[id]
		if info.mapConfig == "placeTrap":
			var text := Catalog.cast_summary(id, info, {"trapEffect":Catalog.trap_effect(info)})
			check.call(text == traps[id], "陷阱短句完整且无额外空行 " + id)
	check.call(Catalog.cast_summary("steelHeartPotion", c.scrolls.steelHeartPotion, {}) == "防守时恢复 5 点生命\n本轮防御骰上限 +2"
		and Catalog.cast_summary("strengthPotion", c.scrolls.strengthPotion, {}) == "攻击时恢复 5 点生命\n本轮攻击骰上限 +2",
		"药剂摘要区分攻防时机与本轮加面")
	check.call(Catalog.cast_summary("moonwalk", c.scrolls.moonwalk, {}) == "自己或对手后退 2 格，触发落点"
		and Catalog.cast_summary("duelContract", c.scrolls.duelContract, {}).ends_with("败方最多后退 5 格，退到营地即停，仍须支付代价"),
		"指向卷轴保留自选边界和战败代价")


func _substitutions() -> void:
	var data := r.duplicate(true)
	data.enemies.uncannyFlesh.attack = 7
	check.call(Values.Encounter.enemy(data, "uncannyFlesh", "beforeRoll").secondBonus == "+2", "膨胀总值修正随实际攻击变化")
	data.scrolls.rewriteFate.effects[0].count = 2
	check.call(Values.render({"effect":1, "text":"+{value}，{firstDice}"}, data.scrolls.rewriteFate, data)
		== "+5，前 2 颗骰", "突破分别读取平加值和取上限值的骰数")
	data.limits.pvpRetreatSteps = 8
	check.call(Values.render({"effect":0, "text":"退 {pvpRetreatSteps} 格"}, data.scrolls.duelContract, data) == "退 8 格",
		"决斗退步上限取自实际限制")
	var player := {"blessings":[{"kind":"midasTouch"}]}
	check.call(Economy.gold_gain(player, 9.9, data) == 11 and Economy.gold_gain(player, 10.0, data) == 13,
		"点石成金先向下取整基础金币，再乘倍率并向下取整")
	data.blessings.midasTouch.effects[0].multiplier = 1.125
	check.call(Values.render({"effect":0, "text":"+{gainPercent}%"}, data.blessings.midasTouch, data) == "+12.5%",
		"倍率换算增幅，保留非整数百分比")
	data.blessings.steadyAdvance.effects[0].count = 2
	check.call(Values.render({"effect":0, "text":"{dice}"}, data.blessings.steadyAdvance, data) == "2D4", "多颗移动骰")
	data.events.coinRain.effects[0].amount.sides = 10
	check.call(Values.render({"effect":0, "text":"{dice} × {multiplier}"}, data.events.coinRain, data) == "D10 × 50", "事件单颗骰及倍率")
	data.scrolls.gameMeat.effects[0].amount = 9
	check.call(Values.render({"effect":0, "text":"{grantName} × {count}，每张 +{heal}"}, data.events.campfire, data) == "野味 × 2，每张 +9",
		"篝火引用实际赠牌及其恢复量")
	data.handlers[data.equipment.dragonFang.effects.onAttackRoundStart.handler].parameters.scroll = "might"
	check.call(Values.render({"hook":"onAttackRoundStart", "text":"「{grantName}」"}, data.equipment.dragonFang, data) == "「力量卷轴」",
		"攻击选牌前读取发放目标")
	data.equipment.oniBladeAwakened.rarity = "SR"
	check.call(Values.render({"text":"第{evolutionStep}次进化为{evolutionName}"}, data.equipment.oniBlade, data) == "第二次进化为里·鬼切",
		"进化读取实际目标与品质差")
	data.events.guardianInscription.effects[0].stat = "attack"
	check.call(Values.render({"effect":0, "text":"{statLabel} +{amount}"}, data.events.guardianInscription, data, c.ruleTerms)
		== "攻击 +1", "永久属性提升同步实际目标")
	data.affixes.agile.modifiers[0].value = 3
	check.call(Values.render({"modifier":0, "text":"{statLabel} +{value}"}, data.affixes.agile, data, c.ruleTerms) == "防御骰上限 +3", "词条常驻属性")
	data.handlers["affixes.cornered.effects.beforeRoll"].parameters["body.body[1].test.left.right"] = 4
	check.call(Values.render({"hook":"beforeRoll", "text":"{hpPercent}%"}, data.affixes.cornered, data) == "25%", "生命门槛读取回调除数")
	data.handlers["enemies.dragon.effects.beforeRoll"].parameters["body.body[0].test.right"] = 65
	var dragon := Values.Encounter.enemy(data, "dragon", "beforeRoll")
	check.call(dragon.rageHp == 65 and dragon.strikeHp == 40 and dragon.defenseSides == 6, "暴怒与龙击绝对门槛互不覆盖")
	data.enemies.dragon.modifiers[0].value = 3
	dragon = Values.Encounter.enemy(data, "dragon", "beforeRoll")
	check.call(dragon.initialSides == 9 and dragon.defenseSides == 7, "龙鳞与阶段覆盖的基础面数相加")
	data.handlers["enemies.uncannyFlesh.effects.afterAttack"].parameters["body.body[0].test.right"] = 4
	check.call(Values.Encounter.enemy(data, "uncannyFlesh", "afterAttack").collapseAt == 4, "崩解取攻击后回调的确切键")


func _invalid(raw: Dictionary) -> void:
	var rule: Dictionary = r.scrolls.might.duplicate(true)
	for block: Dictionary in [{"effect":-1}, {"effect":1}, {"effect":0.5}, {"effect":"0"}, {"effect":0, "hook":"beforeRoll"},
			{"effect":0, "modifier":0}, {"modifier":1}, {"hook":"beforeRoll"}]:
		check.call(Values.render(block.merged({"text":"{value}"}), rule, r).is_empty(), "拒绝无效或冲突的来源 " + str(block))
	for text: String in ["{value", "{value}}", "{missing}", "{type}", "{{value}}"]:
		check.call(Values.render({"effect":0, "text":text}, rule, r).is_empty(), "拒绝无法展开的占位符 " + text)
	for value: Variant in ["2", 2.5, true, null, {}, []]:
		rule.effects[0].value = value
		check.call(Values.render({"effect":0, "text":"{value}"}, rule, r).is_empty(), "拒绝错误的整数类型 " + str(value))
	var conflict: Dictionary = r.scrolls.plague.duplicate(true)
	conflict.effects[0].heldAttackPenalty = 7
	check.call(Values.render({"effect":0, "text":"{heldAttackPenalty}"}, conflict, r).is_empty(), "拒绝跨条目同名覆盖")
	conflict.effects[0] = {"type":"placeTrap", "grantScroll":"absent"}
	check.call(Values.render({"effect":0, "text":"{grantName}"}, conflict, r).is_empty(), "拒绝不存在的发牌目标")
	check.call(Values.render({"hook":"afterRoll", "text":"{body.body[2].expression.right}"}, r.equipment.coldIronSpear, r).is_empty(),
		"未读取的旧装备参数不能成为模板数值")
	check.call(Text.mark_keywords("【甲】\n【乙】", ["sample"], {"sample":{"label":"示例", "forms":["甲","乙"]}}).is_empty()
		and Text.mark_keywords("取高", ["takeHigh", "takeHigh"], c.keywords).is_empty()
		and Text.mark_keywords("无", ["absent"], c.keywords).is_empty(), "跨行、变体、重复或不存在的声明均不可重复标记")
	var changed := r.duplicate(true)
	changed.handlers["enemies.bioSlug.effects.beforeDamage"].parameters["body.body[0].test.right"] = 5
	check.call(Values.Encounter.enemy(changed, "bioSlug", "beforeDamage").is_empty(), "阈值与截断值分离时不能仍写成单一伤害上限")
	changed = r.duplicate(true)
	changed.scrolls.might.effects[0].erase("value")
	var errors := PackedStringArray()
	check.call(Text.expand(raw, changed, errors).is_empty() and errors == PackedStringArray(["scrolls.might"]),
		"缺字段时指出具体条目，不交付部分展开结果")
	var invalid := raw.duplicate(true)
	invalid.scrolls.lightStrike.terms = ["unknown"]
	errors.clear()
	check.call(Text.expand(invalid, r, errors).is_empty() and errors.has("scrolls.lightStrike.terms.unknown"), "术语缺失时定位到具体条目")
