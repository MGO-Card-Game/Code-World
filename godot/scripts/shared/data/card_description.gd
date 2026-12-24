extends RefCounted

const Values = preload("res://scripts/shared/data/description_values.gd")
const TABLES := {"scrolls":"scrolls", "equipment":"equipment", "blessings":"blessings",
	"eliteAffixes":"affixes", "enemies":"enemies", "mapEvents":"events"}


## 一次生成完整展示副本。先展开卷轴，再由装备引用。错误定位到表与 ID，绝不改写规则或原始块。
static func expand(raw: Dictionary, rules: Dictionary, errors: PackedStringArray) -> Dictionary:
	var catalog := raw.duplicate(true)
	for key: String in catalog.keywords:
		var keyword: Dictionary = catalog.keywords[key]
		if keyword.has("term"):
			if not catalog.ruleTerms.has(keyword.term):
				errors.append("keywords." + key)
				return {}
			catalog.keywords[key] = catalog.ruleTerms[keyword.term]
	for table: String in TABLES:
		var entries: Dictionary = rules[TABLES[table]]
		for id: String in catalog[table]:
			var info: Dictionary = catalog[table][id]
			var path := table + "." + id
			if not entries.has(id):
				errors.append(path)
				continue
			var rule: Dictionary = entries[id]
			if table == "enemies":
				for ability: Dictionary in info.abilities:
					_expand_entry(ability, rule, catalog, rules, errors, path + "." + ability.name)
			else:
				_expand_entry(info, rule, catalog, rules, errors, path)
			if table == "scrolls" and rules.rarity.specialScrolls.has(info.rarity) and info.has("description"):
				var special: Dictionary = rules.rarity.specialScrolls[info.rarity]
				var price: Variant = rules.economy.scrollResale.get(info.rarity)
				if not Values.Encounter.integer(price) or special.get("exchangeRarity") not in rules.rarity.order:
					errors.append(path + ".rarity")
					continue
				var ending := "。" if info.description.ends_with("。") else ""
				info.description = info.description.trim_suffix("。") + "。可卖 %d 金币或找收藏家换 %s 牌" % [
					price, special.exchangeRarity] + ending
	return catalog if errors.is_empty() else {}


static func _expand_entry(info: Dictionary, rule: Dictionary, catalog: Dictionary, rules: Dictionary,
		errors: PackedStringArray, path: String) -> void:
	for key: String in info.get("terms", []):
		if not catalog.ruleTerms.has(key):
			errors.append(path + ".terms." + key)
	if info.has("descriptionBlocks"):
		info.description = compose(info, rule, catalog, rules)
	if not info.get("description") is String or info.description.is_empty() \
			or "{" in info.description or "}" in info.description:
		errors.append(path)


static func compose(info: Dictionary, rule: Dictionary, catalog: Dictionary, rules: Dictionary) -> String:
	var lines := PackedStringArray()
	if not info.get("descriptionBlocks") is Array:
		return ""
	for block: Variant in info.descriptionBlocks:
		if not block is Dictionary:
			return ""
		var line: String
		if block.has("modifiers"):
			if block.get("modifiers") != true or block.has("text") or block.has("grant"):
				return ""
			line = _attributes(rule.get("modifiers", []), catalog.ruleTerms, block.get("labels", {}))
		elif block.has("grant"):
			var card: Dictionary = catalog.scrolls.get(block.grant, {})
			if block.size() != 1 or not card.has("description") or "battleOnly" not in card.get("keywords", []):
				return ""
			var tag := "【%s】" % catalog.keywords.battleOnly.label
			line = "开战时获得 1 张同名临时%s。打出时，%s" % [
				card.categoryName, card.description.trim_prefix(tag)]
		else:
			line = Values.render(block, rule, rules, catalog.ruleTerms)
		if line.is_empty():
			return ""
		if block.has("title"):
			line = "【%s】%s" % [block.title, line]
		lines.append(line)
	return mark_keywords("\n".join(lines), info.get("keywords", []), catalog.keywords)


static func mark_keywords(text: String, ids: Array, keywords: Dictionary) -> String:
	var tags := PackedStringArray()
	var seen := {}
	for key: String in ids:
		if seen.has(key) or not keywords.has(key):
			return ""
		seen[key] = true
		var keyword: Dictionary = keywords[key]
		var forms: Array = keyword.get("forms", [keyword.label])
		var marked := 0
		for word: String in forms:
			marked += text.count("【%s】" % word)
		if marked > 1:
			return ""
		if marked == 1:
			continue
		# 跨场景牌可在对应的句子里写出标签，避免把地图代价标到整张牌上。
		if keyword.get("tag", false) and not text.contains(keyword.label):
			tags.append("【%s】" % keyword.label)
			continue
		for word: String in forms:
			var start := text.find(word)
			if start >= 0:
				text = text.substr(0, start) + "【%s】" % word + text.substr(start + word.length())
				marked += 1
				break
		if marked == 0:
			return ""
	return "".join(tags) + text


static func _attributes(modifiers: Array, terms: Dictionary, labels: Dictionary) -> String:
	if modifiers.is_empty():
		return ""
	var parts := PackedStringArray()
	var heal := 0
	for mod: Variant in modifiers:
		if not mod is Dictionary or not Values.Encounter.integer(mod.get("value")):
			return ""
		var key := Values.modifier_key(mod)
		if key == "maxHp":
			heal += int(mod.value)
		if not terms.has(key):
			return ""
		var amount := int(mod.value)
		parts.append("%s %s" % [labels.get(key, terms[key].label), Values.signed(amount)])
	var text := "、".join(parts) + "。"
	if heal > 0:
		text += "非交易获得并装备时恢复 %d 点生命。" % heal
	return text
