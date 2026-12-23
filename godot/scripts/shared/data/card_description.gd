extends RefCounted

## 目录加载时生成一次卡面。各界面仍读取 description，规则和存档不依赖排版。
static func prepare(catalog: Dictionary, rules: Dictionary) -> void:
	for key: String in catalog.keywords:
		var keyword: Dictionary = catalog.keywords[key]
		if keyword.has("term"):
			catalog.keywords[key] = catalog.ruleTerms[keyword.term]
	# 先排卷轴，再在发牌装备上复用卷轴正文。
	for table: String in ["scrolls", "equipment"]:
		for id: String in catalog[table]:
			var info: Dictionary = catalog[table][id]
			if info.has("descriptionBlocks"):
				info.description = compose(info, rules[table][id], catalog, rules)
			if table == "scrolls" and rules.rarity.specialScrolls.has(info.rarity):
				var special: Dictionary = rules.rarity.specialScrolls[info.rarity]
				info.description = info.description.trim_suffix("。") + "。可卖 %d 金币或找收藏家换 %s 牌" % [
					rules.economy.scrollResale[info.rarity], special.exchangeRarity]


static func compose(info: Dictionary, rule: Dictionary, catalog: Dictionary, rules: Dictionary) -> String:
	var lines := PackedStringArray()
	for block: Dictionary in info.descriptionBlocks:
		if block.has("modifiers"):
			lines.append(_attributes(rule.modifiers, catalog.ruleTerms, block.get("labels", {})))
			continue
		if block.has("grant"):
			var card: Dictionary = catalog.scrolls[block.grant]
			var tag := "【%s】" % catalog.keywords.battleOnly.label
			lines.append("开战时获得 1 张本场限定的同名%s。打出时，%s" % [
				card.categoryName, card.description.trim_prefix(tag)])
			continue
		var line: String = block.text
		var values := rule
		if block.has("hook"):
			values = rules.handlers[rule.effects[block.hook].handler].parameters
		elif block.has("effect"):
			var effect: Dictionary = rule.effects[int(block.effect)]
			if effect.has("resolve"):
				values = rules.handlers[effect.resolve.handler].parameters
			elif effect.has("grantScroll"):
				# 直接引用所发卷轴的名称和持有数值，保留陷阱自身的数值字段。
				var granted: Dictionary = rules.scrolls[effect.grantScroll]
				line = line.replace("{grantName}", granted.name)
				values = effect.merged(granted)
			else:
				values = effect.get("apply", effect)
		for key: String in values:
			if values[key] is float or values[key] is int:
				line = line.replace("{%s}" % key, String.num(values[key]).trim_suffix(".0"))
		if block.has("title"):
			line = "【%s】%s" % [block.title, line]
		lines.append(line)
	return mark_keywords("\n".join(lines), info.keywords, catalog.keywords)


static func mark_keywords(text: String, ids: Array, keywords: Dictionary, legacy := false) -> String:
	var tags := PackedStringArray()
	for key: String in ids:
		var keyword: Dictionary = keywords[key]
		if keyword.get("tag", false) or (legacy and not text.contains(keyword.label)):
			tags.append("【%s】" % keyword.label)
			continue
		for word: String in keyword.get("forms", [keyword.label]):
			var marked := "【%s】" % word
			if text.contains(marked):
				break
			var start := text.find(word)
			if start >= 0:
				text = text.substr(0, start) + marked + text.substr(start + word.length())
				break
	return "".join(tags) + text


static func _attributes(modifiers: Array, terms: Dictionary, labels: Dictionary) -> String:
	var parts := PackedStringArray()
	var heal := 0
	for mod: Dictionary in modifiers:
		var key: String
		match mod.type:
			"statBonus": key = mod.stat
			"dieSides": key = mod.die + "DieLimit"
			"diceCount": key = mod.die + "DiceCount"
			"maxHp":
				key = "maxHp"
				heal += int(mod.value)
			_:
				push_error("未知的装备属性 " + str(mod.type))
				continue
		var amount := int(mod.value)
		parts.append("%s %s%d" % [labels.get(key, terms[key].label), "+" if amount >= 0 else "−", absi(amount)])
	var text := "、".join(parts) + "。"
	if heal > 0:
		text += "非交易获得并装备时恢复 %d 点生命。" % heal
	return text
