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
				check.call(item.rarity in c.rarities, "稀有度 " + id)
	_same_ids(r.pools.scrolls, c.scrolls.keys().filter(func(id): return c.scrolls[id].drawable), "常规卷轴")
	_same_ids(r.pools.equipment, r.equipment.keys(), "装备池")
	_same_ids(r.pools.blessings, c.blessings.keys().filter(func(id): return c.blessings[id].enabled), "赐福池")
	_same_ids(r.pools.affixes, r.affixes.keys(), "精英词条池")
	_same_ids(r.shop.categories, r.slots.keys(), "商栈槽位")
	_same_ids(r.pools.equipmentByCategory.keys(), r.slots.keys(), "分类装备池")
	check.call(c.equipmentCategories.slotLimits == r.slots and c.statGrowth == r.growth.stats, "槽位上限和成长数值")
	for key in r.slots:
		check.call(_integer(r.slots[key]) and r.slots[key] > 0, "槽位 " + key)
		_same_ids(r.pools.equipmentByCategory[key], r.equipment.keys().filter(func(id): return r.equipment[id].category == key), key)
	for id in r.equipment:
		check.call(r.equipment[id].category in r.slots, "装备槽位 " + id)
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
	check.call(c.rarities == r.rarity.order and r.rarity.defaultTier in r.rarity.tiers, "稀有度顺序和默认档位")
	for tier in r.rarity.sources.values(): check.call(tier in r.rarity.tiers, "掉落品质 " + tier)
	for weights in r.rarity.tiers.values() + r.initial.turnDraw.values() + [r.initial.openingHand.weights]:
		_same_ids(weights.keys(), c.rarities, "品质分布")
		_weights(weights.values(), str(weights))
	for prices in [r.shop.prices.scroll, r.shop.prices.equipment, r.economy.equipmentSalvage]:
		_same_ids(prices.keys(), c.rarities, "价格表")
		for price in prices.values(): check.call(_integer(price), "非负整数价格 " + str(price))
	var camp: Dictionary = r.economy.shop
	check.call(c.campShop.healingPrice == camp.healing.price and c.campShop.healingAmount == camp.healing.amount
		and c.campShop.scrollPrice == camp.scroll.price, "营地价格和疗效一致")
	for price in [camp.healing.price, camp.scroll.price, r.shop.prices.statGrowth.base, r.casino.prices.base]:
		check.call(_integer(price), "基础价格 " + str(price))
	for source in ["treasure", "casino"]:
		_weights(r[source].outcomes.map(func(row): return row[1]), source)
	_weights(r.blessings.values().map(func(item): return item.weight), "赐福")
	for chance in [r.map.tunnelChance, r.pools.affixChance]:
		check.call(chance >= 0 and chance <= 1, "概率范围 " + str(chance))


func _map() -> void:
	var ids: Array = r.map.regions.map(func(region): return region.id)
	for table in [r.initial.player.stageProgress, r.initial.turnDraw, r.pools.regions, r.map.labels]:
		_same_ids(ids, table.keys(), "地图区域")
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
	_same_ids(enemies.keys(), r.enemies.keys(), "区域敌人")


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
	check.call(Catalog.keyword_info("ignoreDefense").get("label") == "无视防御", "public keyword")
	check.call(Catalog.rule_term_info("maxHp").get("group") == "stat", "rule term")
	check.call(Catalog.equipment_info("bloodthirstyBattleplate").get("category") == "armor", "equipment")
	check.call(Catalog.blessing_info("giantStrength").get("enabled") == true, "blessing")
	check.call(Catalog.map_event_info("hotSpring").get("category") == "recovery", "map event")
	check.call(Catalog.affix_info("venomous").get("keywords") == ["ignoreDefense"], "elite affix")
	check.call(Catalog.scroll_name("absent") == "absent" and Catalog.enemy_name("absent") == "absent", "unknown names")
	check.call(Catalog.scroll_info("absent").is_empty() and not Catalog.is_interference_scroll("absent"), "unknown scroll")
