extends "res://tests/support/catalog_fixture.gd"

const Economy = preload("res://scripts/shared/rules/economy.gd")
const Text = Catalog.CardDescription
const Values = Text.Values
const COUNTS := {"scrolls":60, "equipment":88, "blessings":12, "eliteAffixes":8, "enemies":21, "mapEvents":25}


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
					_entry(id, item.abilities[i], info.abilities[i], abilities[i])
					descriptions += 1
			else:
				_entry(id, item, info, rule)
				descriptions += 1
	check.call(total == 214 and descriptions == 213, "全部目录 ID 与技能正文均已覆盖")
	check.call(raw.keywords.size() == 19 and raw.ruleTerms.size() == 24 and raw.statGrowth.size() == 3
		and raw.statGrowth == r.growth.stats, "关键词、规则术语和成长选项齐全")
	_substitutions()
	_invalid(raw)
	check.call(r == rules_before and c == result, "改值和反例都在独立副本执行")


func _entry(id: String, item: Dictionary, info: Dictionary, rule: Dictionary) -> void:
	var key: String = id + "/" + info.name
	check.call(item.name == rule.name and item.has("description") != item.has("descriptionBlocks"), "名称与正文来源唯一 " + key)
	check.call(info.get("keywords", []) == rule.get("keywords", []), "关键词及顺序与规则一致 " + key)
	var text: String = info.description
	check.call(not text.is_empty() and "{" not in text and "}" not in text and ".0" not in text, "正文展开 " + key)
	var detail := Catalog.detail_text(info)
	check.call(detail.begins_with(text), "详情保留原正文 " + key)
	for tag: String in rule.get("keywords", []):
		var keyword := Catalog.keyword_info(tag)
		check.call(detail.count("【%s】%s" % [keyword.label, keyword.rule]) == 1, "详情只解释一次 " + key + "/" + tag)


func _substitutions() -> void:
	var data := r.duplicate(true)
	data.scrolls.rewriteFate.effects[0].count = 2
	check.call(Values.render({"effect":1, "text":"+{value}，{firstDice}"}, data.scrolls.rewriteFate, data)
		== "+5，前 2 颗骰", "突破分别读取平加值和最高面骰数")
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
	check.call(Text.mark_keywords("【比点胜出】\n【比点落败】", ["compareRolls"], c.keywords).is_empty()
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
