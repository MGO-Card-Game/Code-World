extends "res://tests/support/catalog_fixture.gd"

const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const TABLES := {"scrolls":"scrolls", "equipment":"equipment", "enemies":"enemies",
	"blessings":"blessings", "eliteAffixes":"affixes", "mapEvents":"events"}
const ENEMY_STATS := ["attack", "defense", "maxHp", "attackDice", "defenseDice", "attackSides", "defenseSides"]


func run() -> void:
	for key in TABLES:
		var table: Dictionary = r[TABLES[key]]
		_same_ids(c[key].keys(), table.keys(), key)
		for id in table:
			var info: Dictionary = c[key].get(id, {})
			var item: Dictionary = table[id]
			for field in ["name", "category", "rarity", "tier", "timings"]:
				if item.has(field):
					check.call(info.get(field) == item[field], "%s.%s.%s 与目录一致" % [key, id, field])
			if item.has("rarity"):
				var special: bool = key == "scrolls" and not info.drawable and item.rarity in r.rarity.specialScrolls
				check.call(item.rarity in r.rarity.order or special, "特殊稀有度仅限非随机卷轴 " + id)
	_same_ids(r.pools.scrolls, c.scrolls.keys().filter(func(id): return c.scrolls[id].drawable), "常规卷轴")
	_utility_scrolls()
	_cast_summaries()
	var drawable: Array = r.equipment.keys().filter(func(id): return r.equipment[id].get("drawable", true))
	_same_ids(r.pools.equipment, drawable, "装备池")
	_same_ids(drawable, c.equipment.keys().filter(func(id): return c.equipment[id].get("drawable", true)), "目录可抽取装备")
	_same_ids(r.pools.blessings, c.blessings.keys().filter(func(id): return c.blessings[id].enabled), "赐福池")
	for id: String in ["unlimitedBlades", "scrollArsenal"]:
		check.call(id in r.pools.blessings and r.blessings[id].enabled and r.blessings[id].weight == 1,
			"新增赐福等权进入常规池 " + id)
	var dice: Dictionary = r.blessings.scrollArsenal.effects[0]
	check.call(_integer(dice.threshold) and _integer(dice.step) and dice.step > 0, "积卷成锋的门槛与加骰间隔有效")
	var strike: String = r.handlers[r.equipment.dragonFang.effects.onAttackRoundStart.handler].parameters.scroll
	check.call(strike in r.pools.scrolls and r.scrolls[strike].rarity == "SR" and "beforeAttackRoll" in r.scrolls[strike].timings
		and c.equipment.dragonFang.description.contains(c.scrolls[strike].name), "巨龙之牙发放现有常规 SR 卷轴，与卡面一致")
	_same_ids(r.pools.affixes, r.affixes.keys(), "漫游怪和精英怪共用词条池")
	_same_ids(r.pools.affixes.filter(func(id): return r.affixes[id].rarity == "SR"), ["cornered", "cunning"], "SR 词条平分档位权重")
	var cunning: Dictionary = c.eliteAffixes.cunning
	check.call(cunning.name == "狡黠的" and cunning.rarity == "SR" and cunning.keywords.is_empty()
		and cunning.description == "免除首次受到的伤害。" and r.affixes.cunning.modifiers.is_empty()
		and r.affixes.cunning.effects.beforeDamage.handler == "affixes.cunning.effects.beforeDamage",
		"狡黠的只提供一次免伤，无附加属性与关键词")
	_same_ids(r.shop.categories, r.slots.keys(), "商栈槽位")
	_same_ids(r.pools.equipmentByCategory.keys(), r.slots.keys(), "分类装备池")
	check.call(c.equipmentCategories.slotLimits == r.slots and c.statGrowth == r.growth.stats, "槽位上限和成长数值")
	for key in r.slots:
		check.call(_integer(r.slots[key]) and r.slots[key] > 0, "槽位 " + key)
		_same_ids(r.pools.equipmentByCategory[key], drawable.filter(func(id): return r.equipment[id].category == key), key)
	for id in r.equipment:
		check.call(r.equipment[id].category in r.slots, "装备槽位 " + id)
		if r.equipment[id].has("evolvesTo"):
			var evolved: Dictionary = r.equipment.get(r.equipment[id].evolvesTo, {})
			check.call(evolved.get("evolvedFrom") == id and not evolved.get("drawable", true)
				and evolved.category == r.equipment[id].category and c.rarities.find(evolved.rarity) > c.rarities.find(r.equipment[id].rarity),
				id + " 进化目标同槽、升档、仅由进化获得")
	for id in r.enemies:
		for field in ENEMY_STATS:
			var value = r.enemies[id].get(field)
			check.call(_integer(value) and value == c.enemies[id].get(field), "敌人属性 " + id + "." + field)
	for field in ["baseAttack", "baseDefense", "hp", "maxHp", "gold"]:
		check.call(_integer(r.initial.player.get(field)), "开局属性 " + field)
	_handlers()
	_prices_and_weights()
	_map()
	_test_catalog()
	_card_descriptions()


func _utility_scrolls() -> void:
	var grades := {"N":0, "R":0, "SR":0, "PR":0}
	for id: String in r.pools.scrolls:
		grades[r.scrolls[id].rarity] += 1
	check.call(r.scrolls.size() == 66 and grades == {"N":15,"R":23,"SR":17,"PR":4}, "66 种卷轴，59 种可抽取")
	check.call("longinusSpear" in r.pools.equipmentByCategory.weapon
		and not r.scrolls.has("longinusSpear") and c.equipment.longinusSpear.description == "攻击 +4。", "朗基努斯之枪是常规纯数值武器")
	check.call(r.equipment.size() == 90 and r.pools.equipment.size() == 89
		and "kingsRing" in r.pools.equipmentByCategory.accessory and r.equipment.kingsRing.rarity == "SR"
		and r.equipment.kingsRing.modifiers.is_empty() and c.equipment.kingsRing.name == "王者之戒"
		and c.equipment.kingsRing.description.contains("向上取整"), "王者之戒是常规 SR 饰品，无常驻加成")
	for id in ["bomb", "catGrace", "sunderArmor", "sacrificialSlash", "prophecy", "punchWind"]:
		var rarity := "R" if id in ["bomb","catGrace"] else "SR"
		check.call(id in r.pools.scrolls and r.scrolls[id].drawable and c.scrolls[id].rarity == rarity,
			"新卷轴按指定品质进入常规池 " + id)
	var adjusted := r.duplicate(true)
	adjusted.handlers["scrolls.emptySlotBonus"].parameters.bonus = 3
	for id in ["bomb","catGrace"]:
		check.call(Catalog.CardDescription.compose(c.scrolls[id], r.scrolls[id], c, adjusted).contains("+3。"),
			"空槽加值读取实际处理器参数 " + id)
	var traps := []
	for kind: String in r.scrolls:
		var rule: Dictionary = r.scrolls[kind]
		var info: Dictionary = c.scrolls[kind]
		var places: bool = rule.effects.any(func(e): return e.type == "placeTrap")
		check.call(places == (info.mapConfig == "placeTrap"), "放置选格与规则一致 " + kind)
		if not places:
			continue
		traps.append(kind)
		var effect: Dictionary = rule.effects[0]
		check.call(rule.effects.size() == 1 and rule.timings == ["map"] and info.drawable
			and info.group == "trap" and "trap" in info.keywords and not info.replacesMovement,
			"陷阱只放置一次，保留移动骰 " + kind)
		check.call(effect.size() > 1 and effect.keys().all(func(k): return k in [
			"type","hpLoss","movementPenalty","skipMovement","grantScroll"]), "陷阱仅使用已支持的效果 " + kind)
		for key: String in ["hpLoss", "movementPenalty"]:
			if effect.has(key):
				check.call(_integer(effect[key]) and effect[key] > 0, "有效陷阱数值 " + kind + key)
		if effect.has("grantScroll"):
			check.call(r.scrolls.has(effect.grantScroll), "陷阱发放的卷轴存在 " + kind)
		if effect.has("skipMovement"):
			check.call(is_same(effect.skipMovement, true), "跳过移动骰标记有效 " + kind)
	_same_ids(traps, ["pitfallTrap","plague","explosiveTrap","paralysisTrap"], "放置类卷轴")
	check.call(r.scrolls.weakness.rarity == "鬼牌" and r.scrolls.weakness.timings.is_empty()
		and not c.scrolls.weakness.drawable and r.scrolls.weakness.heldAttackPenalty == 1
		and r.economy.scrollResale["鬼牌"] == 1 and r.rarity.specialScrolls["鬼牌"].exchangeRarity == "N"
		and c.scrolls.weakness.description.contains("卖 1 金币或找收藏家换 N 牌"), "虚弱为鬼牌，回收与置换按稀有度结算")
	var damage: Dictionary = r.scrolls.bruteThrow.effects[0]
	check.call(damage.type == "weaponThrow" and r.rarity.order.all(func(grade): return _integer(damage.get(grade))),
		"蛮力投掷按每档武器当前品质取值")
	for kind in traps + ["steelHeartPotion","strengthPotion","bruteThrow","weakness"]:
		check.call(kind not in r.forge.inscriptions.weapon and kind not in r.forge.inscriptions.armor
			and c.scrolls[kind].description.ends_with("。"), "新增卷轴不进铭刻，卡面以句号结尾 " + kind)


func _card_descriptions() -> void:
	_same_ids(c.keywordOrder, c.keywords.keys(), "关键词顺序")
	for id: String in c.keywords:
		var keyword: Dictionary = c.keywords[id]
		check.call(not keyword.label.is_empty() and not keyword.rule.is_empty(), "关键词定义 " + id)
	for table: String in ["equipment", "scrolls"]:
		for id: String in c[table]:
			var info: Dictionary = c[table][id]
			var rule: Dictionary = r[table][id]
			var text: String = info.description
			check.call(not text.is_empty() and not text.contains("{") and not text.contains("}") and not text.contains(".0"), "卡面数值完整 " + id)
			_same_ids(info.keywords, rule.get("keywords", []), "关键词与规则一致 " + id)
			for key: String in info.keywords:
				var keyword: Dictionary = c.keywords.get(key, {})
				check.call(not keyword.is_empty(), "关键词引用 " + id + "." + key)
				if keyword.is_empty(): continue
				var marked := 0
				for word: String in keyword.get("forms", [keyword.label]):
					marked += text.count("【%s】" % word)
				check.call(marked == 1 and Catalog.detail_text(info).contains(keyword.rule), "只标记一次且可查定义 " + id + "." + key)
			if table == "equipment":
				var blocks: Array = info.get("descriptionBlocks", [])
				var attributes: Array = blocks.filter(func(b): return b.has("modifiers"))
				check.call(attributes.size() == (0 if rule.modifiers.is_empty() else 1), "装备常驻属性 " + id)
				for block: Dictionary in blocks:
					if block.has("grant"):
						var granted: Dictionary = c.scrolls[block.grant]
						check.call(granted.name == info.name and "battleOnly" in granted.keywords and not granted.drawable,
							"同名装备引用临时卷轴 " + id)
			else:
				check.call((info.replacesMovement or info.forfeitsMovement) == ("replacesMovement" in info.keywords)
					and info.needsTarget == rule.effects.any(func(e): return e.type == "targetPlayer")
					and info.forfeitsMovement == rule.effects.any(func(e): return e.type == "forfeitMovement"),
					"移动代价和选人要求与实际效果一致 " + id)
	check.call(c.equipment.luckySpear.rarity == "R" and c.equipment.luckySpear.category == "weapon"
		and c.equipment.luckySpear.description.contains("2D4") and c.equipment.luckySpear.description.contains("之和 × 2"),
		"幸运之枪显示固定攻击骰和对子倍率")
	check.call(c.equipment.softArmor.rarity == "R" and c.equipment.softArmor.category == "armor"
		and c.equipment.softArmor.description.begins_with("先攻骰上限 −2、防御 +1、防御骰上限 +2。")
		and c.equipment.softArmor.description.contains("攻击时，本次伤害 −1")
		and c.equipment.towerShield.description == "防御骰上限 +2、先攻骰上限 −1。", "柔软铠甲独立于塔楼重盾")
	check.call(c.equipment.sigilCarversKnife.rarity == "R" and c.equipment.sigilCarversKnife.description.begins_with("攻击 −1。")
		and c.equipment.sigilCarversKnife.description.contains("不可强化") and c.equipment.sigilCarversKnife.description.contains("2 张"),
		"符匠刻刀卡面列出攻击代价、强化限制和副本数")
	check.call(c.equipment.wickerVest.rarity == "N" and c.equipment.wickerVest.description.begins_with("防御骰上限 +5。")
		and c.equipment.wickerVest.description.contains("最终受到的伤害 +2") and not c.equipment.wickerVest.description.contains("偶数"),
		"藤编背心保留 N，显示最终承伤代价")
	check.call(c.equipment.galeBlade.description == "攻击骰上限 +2、移动骰数量 +1。"
		and c.equipment.heavyBulwark.description == "防御骰上限 +3、移动骰上限 −1。", "疾风之刃与沉重钢盾的骰面和骰数")
	check.call(c.equipment.steadfastCloak.description.begins_with("防御骰上限 +1。\n")
		and "damage" in c.equipment.steadfastCloak.terms, "坚毅披风保留防御骰上限和伤害术语")
	var comparisons := {
		"steadfastCloak":"防守时，若你的防御总值低于对方的攻击总值，本次受到的伤害 −2。",
		"shadowlessSword":"攻击时，若你的攻击总值高于对方的防御总值，本次伤害 +5。",
		"bloodthirstyBattleplate":"攻击时，若你的攻击总值高于对方的防御总值，本次伤害 +1 或 +2，各 50%。",
		"shieldbreakerMace":"攻击时，若你的攻击总值低于对方的防御总值，本次伤害 +2。",
		"riposteKiteShield":"防守时，若你的防御总值高于对方的攻击总值，下次攻击总值 +2。不可叠加。",
	}
	for id: String in comparisons:
		var gear: Dictionary = c.equipment[id]
		check.call(gear.keywords.is_empty() and gear.description.ends_with(comparisons[id])
			and "attackTotal" in gear.terms and "defenseTotal" in gear.terms, "装备写明比较的双方及总值 " + id)
	check.call(c.equipment.twinRapier.description.contains("首颗") and c.equipment.twinRapier.description.contains("首次攻击不触发")
		and c.equipment.stormstepBoots.description.contains("第 1 轮由你先攻"), "首颗骰和先攻")
	check.call(c.equipment.oniBlade.rarity == "N" and c.equipment.oniBlade.description.contains("第三次进化为里·鬼切")
		and not c.equipment.oniBlade.description.contains("精英") and not c.keywords.has("damageFloor")
		and c.equipment.oniBladeAwakened.rarity == "PR" and c.equipment.oniBladeAwakened.description.contains("无视对方 60% 的防御总值，剩余部分向下取整"),
		"鬼切与里·鬼切分开登记，移除精英胜场和旧伤害下限")
	check.call(c.equipment.oathkeeperCloak.description == "防御骰上限 +1。\n对方基础攻击高于自身基础防御时，本次防御总值 +3。",
		"缄誓披风显示常驻骰面与条件防御加成")
	var wall: Dictionary = c.equipment.ultimateWall
	check.call(wall.description == "防御骰上限 +2。\n【攻守转换】按当前所在阶段提高防御。山脚 +1，山腰 +2，峰顶 +3。"
		and not c.keywords.has("ultimateWall"), "终极壁垒的固定属性和各阶段防御分行显示")
	_same_ids(r.handlers[r.equipment.ultimateWall.effects.modifiers.handler].parameters.keys(),
		r.map.regions.map(func(region): return region.id), "终极壁垒防御加成覆盖全部地图阶段")
	check.call(c.equipment.blackSunShard.description == "攻击骰数量 +1。\n每使用 1 张卷轴，失去 1 点生命。",
		"黑日碎片显示额外攻击骰和每张卷轴的生命代价")
	check.call(c.equipment.headwindBoots.rarity == "R" and c.equipment.headwindBoots.description
		== "移动骰数量 +1。\n生命不高于上限的 50% 时，攻击 +2。", "逆风长靴按新属性与生命条件分行显示")
	check.call(c.equipment.houndstepBoots.rarity == "SR" and c.equipment.houndstepBoots.description
		== "每颗移动骰必定取上限值。\n同一回合内，移动卷轴与移动骰只能选用一种。", "猎踪靴明确每颗移动骰取上限值和同回合限制")
	check.call(c.scrolls.lureHornTaunt.description.contains("攻击总值 −2")
		and not c.equipment.warDrumEarring.description.contains("骰点总值"), "总值修正不改变骰点总值")
	var changed: Dictionary = r.scrolls.might.duplicate(true)
	changed.effects[0].value = 7
	check.call(Catalog.CardDescription.compose(c.scrolls.might, changed, c, r) == "本次攻击总值 +7。", "卷轴取实际效果值")
	var adjusted := r.duplicate(true)
	adjusted.scrolls.weakness.heldAttackPenalty = 3
	check.call(Catalog.CardDescription.compose(c.scrolls.plague, r.scrolls.plague, c, adjusted).contains("「虚弱」，持有时攻击 −3"),
		"瘟疫引用所发鬼牌的实际持有数值")
	changed = r.equipment.sword.duplicate(true)
	changed.modifiers[0].value = -2
	check.call(Catalog.CardDescription.compose(c.equipment.sword, changed, c, r) == "攻击 −2。", "属性按实际符号变化")
	var hooks := {r.equipment.shadowlessSword.effects.afterOpposedRoll.handler: {"parameters": {"bonusDamage": 8}}}
	check.call(Catalog.CardDescription.compose(c.equipment.shadowlessSword, r.equipment.shadowlessSword, c,
		r.merged({"handlers":hooks}, true)).contains("本次伤害 +8"),
		"处理器数值随规则自动同步")


func _cast_summaries() -> void:
	var before: Dictionary = c.scrolls.duplicate(true)
	var rules_before: Dictionary = r.scrolls.duplicate(true)
	for kind: String in c.scrolls:
		var info: Dictionary = c.scrolls[kind]
		var effects: Array = r.scrolls[kind].effects
		var map_text := Catalog.CastSummary.compose(info, effects, {"battle":false}, c)
		var battle_text := Catalog.CastSummary.compose(info, effects, {"battle":true}, c)
		check.call(not map_text.is_empty() and not battle_text.is_empty()
			and (map_text != battle_text) == info.forfeitsMovement, "出牌摘要仅按场景切换移动代价 " + kind)
	var med: Dictionary = c.scrolls.battlefieldMedicine
	check.call(Catalog.cast_summary("battlefieldMedicine", med, {}) == "恢复 5 点生命，跳过本回合的移动骰"
		and Catalog.cast_summary("battlefieldMedicine", med, {"battle":true}) == "恢复 5 点生命，跳过下次移动骰", "急救代价逐字保留")
	check.call(Catalog.cast_summary("anywhereDoor", c.scrolls.anywhereDoor, {"landing":"营地"}) == "传送至营地"
		and Catalog.cast_summary("leapForward", c.scrolls.leapForward, {"landing":"营地"}) == "前往营地", "传送和沿途移动显示各自落点")
	var weapon := [{"kind":"oniBlade", "enhanceLevel":2}]
	var context := {"battle":true}
	check.call(Catalog.cast_summary("bruteThrow", c.scrolls.bruteThrow, context, weapon) == "鬼切 · SR\n7 点伤害，保留武器\n战斗继续才攻击"
		and Catalog.cast_summary("bruteThrow", c.scrolls.bruteThrow, context) == "需装备武器"
		and context == {"battle":true} and weapon == [{"kind":"oniBlade", "enhanceLevel":2}], "投掷读取当下品质，不缓存上一位的武器")
	check.call(Catalog.cast_summary("frostNail", c.scrolls.frostNail, {}) == "本次攻击总值 +2。对方下次攻击骰上限 −2",
		"有句号的多行效果回退保持展开输出")
	check.call(Catalog.CastSummary.compose({"description":"本次甲效果\n乙效果。"}, [], {}, {}) == "本次甲效果\n乙效果",
		"新效果回退保留缺少标点的行间边界")
	check.call(c.scrolls == before and r.scrolls == rules_before, "摘要不改变卡面与规则")


func _integer(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and floor(value) == value


func _references(value: Variant, ids: Dictionary) -> void:
	if value is Dictionary:
		if value.has("handler"): ids[value.handler] = true
		if value.get("type") == "grantScroll" and value.has("kind"):
			check.call(value.kind in r.scrolls, "发放的卷轴 " + value.kind)
		for item in value.values(): _references(item, ids)
	elif value is Array:
		for item in value: _references(item, ids)


func _handlers() -> void:
	var ids := {}
	for key in TABLES.values(): _references(r[key], ids)
	_same_ids(ids.keys(), r.handlers.keys(), "处理器引用")
	_same_ids(Handlers.registry._callbacks.keys(), r.handlers.keys(), "处理器注册")
	for id in r.handlers:
		check.call(Handlers.registry.lookup(id, r).ok and r.handlers[id].get("parameters") is Dictionary, "处理器绑定 " + id)


func _weights(values: Array, label: String) -> void:
	var total := 0.0
	for weight in values:
		if not (weight is float or weight is int) or not is_finite(weight) or weight < 0:
			check.call(false, label + " 权重非法")
			return
		total += weight
	check.call(total > 0, label + " 权重不能全为零")


func _prices_and_weights() -> void:
	check.call(c.rarities == r.rarity.order + r.rarity.specialScrolls.keys()
		and r.rarity.defaultTier in r.rarity.tiers, "常规稀有度顺序、额外卷轴稀有度和默认档位")
	for grade: String in r.rarity.specialScrolls:
		check.call(grade not in r.rarity.order and r.rarity.specialScrolls[grade].exchangeRarity in r.rarity.order,
			"特殊稀有度只能换回常规卷轴 " + grade)
	for tier in r.rarity.sources.values(): check.call(tier in r.rarity.tiers, "掉落品质 " + tier)
	for weights in r.rarity.tiers.values() + r.initial.turnDraw.values() + [r.initial.openingHand.weights]:
		_same_ids(weights.keys(), r.rarity.order, "品质分布")
		_weights(weights.values(), str(weights))
	check.call(_integer(r.limits.scrollHand) and r.limits.scrollHand >= r.initial.openingHand.count, "常驻手牌上限足够容纳起手牌")
	_same_ids(r.economy.scrollResale.keys(), c.rarities, "回收价涵盖全部卷轴稀有度")
	for prices in [r.shop.prices.scroll, r.shop.prices.equipment, r.economy.equipmentSalvage]:
		_same_ids(prices.keys(), r.rarity.order, "常规价格表")
	for prices in [r.shop.prices.scroll, r.shop.prices.equipment, r.economy.equipmentSalvage, r.economy.scrollResale]:
		for price in prices.values(): check.call(_integer(price), "非负整数价格 " + str(price))
	var salvage: Variant = r.economy.equipmentResale.get("autoSalvagePercent")
	check.call(_integer(salvage) and salvage <= 100, "自动回收比例为 0 到 100 的整数")
	var camp: Dictionary = r.economy.shop
	check.call(c.campShop.healingPrice == camp.healing.price and c.campShop.healingAmount == camp.healing.amount
		and c.campShop.scrollPrice == camp.scroll.price, "营地价格和疗效一致")
	for price in [camp.healing.price, camp.scroll.price, r.shop.prices.statGrowth.base, r.casino.prices.base]:
		check.call(_integer(price), "基础价格 " + str(price))
	for source in ["treasure", "casino"]:
		_weights(r[source].outcomes.map(func(row): return row[1]), source)
	var treasure := {"gold":35, "scroll":21, "equipment":21, "combo":21, "jackpot":2}
	_same_ids(r.treasure.outcomes.map(func(row): return row[0]), treasure.keys(), "宝箱只含五种非空奖励")
	var total := 0.0
	for row: Array in r.treasure.outcomes:
		check.call(row[1] == treasure.get(row[0]), "宝箱权重 " + row[0])
		total += row[1]
	check.call(total == 100 and r.economy.treasureGold == 50 and r.economy.treasureJackpotGold == 300,
		"宝箱总权重 100，普通金币与 2% 大奖金额独立")
	_weights(r.blessings.values().map(func(item): return item.weight), "赐福")
	for chance in [r.map.tunnelChance, r.pools.affixChance, r.pools.eliteAffixChance, r.economy.ordinaryEquipmentChance]:
		check.call(chance >= 0 and chance <= 1, "概率范围 " + str(chance))
	check.call(r.economy.ordinaryEquipmentChance == 0.5 and r.economy.affixedEliteScrollFloor == "SR",
		"普通战独立判定 50% 装备，词条精英至少一张 SR")
	for grade in r.rarity.order:
		var eligible: Array = r.pools.scrolls.filter(func(kind): return r.scrolls[kind].rarity == grade)
		check.call(eligible.size() >= 3, "卷轴三选一缺少三个不同的 %s 候选" % grade)


func _map() -> void:
	var ids: Array = r.map.regions.map(func(region): return region.id)
	for table in [r.initial.player.stageProgress, r.initial.turnDraw, r.pools.regions, r.map.labels, r.economy.stageRewards]:
		_same_ids(ids, table.keys(), "地图区域")
	for id: String in ids:
		var stage: Dictionary = r.economy.stageRewards[id]
		var tiers := ["ordinary", "affixed", "elite", "affixedElite"]
		if id != ids.back():
			tiers.append("boss")
		_same_ids(stage.scrollChoices.keys(), tiers, id + " 战斗选牌档")
		for tier: String in stage.scrollChoices:
			var odds: Dictionary = stage.scrollChoices[tier]
			var label := "%s %s 三选一" % [id, tier]
			_same_ids(odds.keys(), r.rarity.order, label)
			_weights(odds.values(), label)
			check.call(odds.values().reduce(func(a, b): return a + b, 0) == 100, label + " 合计 100")
			if tier == "boss":
				check.call(odds.N == 0 and odds.R == 0, label + " 全部 SR 或 PR")
		for key in ["pveGold", "affixBonusGold", "eliteBonusGold", "bossGold"]:
			check.call(_integer(stage.get(key)), id + " 奖励金币 " + key)
		for key in ["ordinaryEquipment", "affixEquipment", "eliteEquipment", "battleScroll", "shop"]:
			var weights: Dictionary = r.rarity.tiers.get(stage.get(key), {})
			check.call(weights.values().reduce(func(a, b): return a + b, 0) == 100, id + " 品质权重合计 100 " + key)
	var minimum: int = r.map.expansionBattles
	var maximum := minimum
	var types := []
	for quota in r.map.quotas:
		check.call(_integer(quota.min) and _integer(quota.max) and quota.min <= quota.max and quota.type not in types,
			"地图配额 " + quota.type)
		types.append(quota.type)
		minimum += int(quota.min)
		maximum += int(quota.max)
	var size: int = r.map.regionSize
	check.call(_integer(r.map.regionSize) and _integer(r.map.expansionBattles) and size - 2 >= minimum and size - 2 <= maximum
		and types.has("event") and types.has("treasure") and types.has("shop"), "扣除营地和关门后格数满足配额")
	var enemies := {}
	var events := {}
	for i in ids.size():
		var id: String = ids[i]
		var region: Dictionary = r.map.regions[i]
		check.call(region.startIndex == i * size and region.endIndex == (i + 1) * size - 1
			and region.gateIndex == region.startIndex and region.entryIndex == region.startIndex + 1, "区域边界 " + id)
		check.call(r.enemies.get(region.bossEnemyId, {}).get("tier") == "boss", "首领 " + id)
		enemies[region.bossEnemyId] = true
		for kind in types:
			check.call(not r.map.labels[id].get(kind, []).is_empty(), id + " 格子文案 " + kind)
		for kind in ["roaming", "elite", "events"]:
			var pool: Array = r.pools.regions[id][kind]
			_weights(pool.map(func(row): return row[1]), id + "." + kind)
			var seen := {}
			for row in pool:
				var key: String = row[0]
				check.call(not seen.has(key), id + " 重复条目 " + key)
				seen[key] = true
				if kind == "events":
					check.call(r.events.get(key, {}).get("regions", {}).get(id) == row[1], id + " 事件权重 " + key)
					events[key] = true
				else:
					check.call(r.enemies.get(key, {}).get("tier") == kind, id + " 敌人 " + key)
					enemies[key] = true
	_same_ids(events.keys(), r.events.keys(), "区域事件")
	var lake: Dictionary = r.events.lakeGoddess
	check.call(lake.gold == 80 and lake.weaponAttack == 1 and lake.maxHp == 3 and lake.heal == 5 and lake.regions.size() == ids.size(),
		"湖中女神三个地区均可触发，金币、武器攻击和生命成长与工单一致")
	for region: String in ids:
		var pool: Array = r.pools.regions[region].events
		check.call(lake.regions.get(region) == 0.25 and pool.has(["lakeGoddess", 0.25])
			and pool.any(func(row): return row[0] != "lakeGoddess" and row[1] > 0), "无武器时有可补抽的事件 " + region)
	for option in ["gold", "silver", "honest"]:
		check.call(not lake.outcomes.get(option, "").is_empty(), "女神回答旁白 " + option)
	var collector: Dictionary = r.events.scrollCollector
	check.call(collector.exchangeLimit == 3 and collector.regions == {"foothill":0.25, "mountainside":0.25, "summit":0.25},
		"卷轴收藏家三地均可遇到，每次最多换三张")
	for rarity: String in r.rarity.order:
		check.call(r.pools.scrolls.any(func(kind): return r.scrolls[kind].rarity == rarity),
			"常规池中有可供置换的 " + rarity + " 卷轴")
	for id: String in ["banditRaid", "shrineWager"]:
		var event: Dictionary = r.events[id]
		check.call(event.regions.keys().size() == 2 and event.regions.has("foothill") and event.regions.has("mountainside")
			and event.checks.size() == 2 and event.checks[event.defaultOption].get("price", 0) == 0,
			id + " 只在山脚和山腰投放，断线默认路线免费")
		for choice: Dictionary in event.checks.values():
			check.call(choice.die in ["attack", "defense", "normal"] and _integer(choice.difficulty)
				and choice.difficulty > 0 and _integer(choice.get("price", 0)) and not choice.name.is_empty()
				and not choice.success.text.is_empty() and not choice.failure.text.is_empty(), id + " 检定与成败文案完整")
	var ambush: Dictionary = r.treasure.ambush
	check.call(ambush.enemyId == "mimic" and not enemies.has(ambush.enemyId) and r.enemies.mimic.tier == "special"
		and is_equal_approx(ambush.chance, 0.08) and ambush.gold == 150 and ambush.scrollRarity == "SR"
		and ambush.equipment == "luckyCloak", "宝箱怪是区域池外的特殊遭遇，奖励独立配置")
	_same_ids(enemies.keys() + [ambush.enemyId], r.enemies.keys(), "区域敌人和宝箱伏击")


func _test_catalog() -> void:
	var data := Catalog.load_catalog(true)
	check.call(data.get("schemaVersion") == 1, "catalog loads schema 1")
	var interference := 0
	for id in data.get("scrolls", {}):
		if Catalog.is_interference_scroll(id):
			interference += 1
	var bosses := 0
	for id in data.get("enemies", {}):
		if Catalog.enemy_info(id).get("tier") == "boss":
			bosses += 1
	check.call(interference == 8 and bosses == 3, "8 interference scrolls and 3 bosses")
	check.call(Catalog.keyword_info("trueDamage").get("label") == "真实伤害" and Catalog.rule_term_info("damage").label == "伤害", "伤害为术语，真实伤害为独立关键词")
	check.call(Catalog.rule_term_info("maxHp").get("group") == "stat", "rule term")
	check.call(Catalog.equipment_info("bloodthirstyBattleplate").get("category") == "armor", "equipment")
	check.call(Catalog.blessing_info("giantStrength").get("enabled") == true, "blessing")
	check.call(Catalog.map_event_info("hotSpring").get("category") == "recovery", "map event")
	check.call(Catalog.affix_info("venomous").get("keywords").is_empty() and Catalog.affix_info("venomous").terms == ["damage"], "elite affix")
	check.call(Catalog.scroll_name("absent") == "absent" and Catalog.enemy_name("absent") == "absent", "unknown names")
	check.call(Catalog.scroll_info("absent").is_empty() and not Catalog.is_interference_scroll("absent"), "unknown scroll")
