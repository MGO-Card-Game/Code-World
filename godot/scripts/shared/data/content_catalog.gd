class_name ContentCatalog
extends RefCounted

const CATALOG_PATH := "res://data/content_catalog.json"
const CastSummary = preload("res://scripts/shared/data/scroll_cast_summary.gd")
const CardDescription = preload("res://scripts/shared/data/card_description.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Progress = preload("res://scripts/shared/data/equipment_progress.gd")

static var _data: Dictionary = {}
static var _loaded := false


static func load_catalog(force_reload: bool = false) -> Dictionary:
	if force_reload or not _loaded:
		_loaded = true
		_data = {}
		var file := FileAccess.open(CATALOG_PATH, FileAccess.READ)
		if file == null:
			push_error("无法读取内容目录 %s：%s" % [CATALOG_PATH, error_string(FileAccess.get_open_error())])
		else:
			var json := JSON.new()
			if json.parse(file.get_as_text()) == OK and json.data is Dictionary and json.data.get("schemaVersion") == 1:
				var errors := PackedStringArray()
				_data = CardDescription.expand(json.data, Rules.load_rules(), errors)
				if not errors.is_empty():
					push_error("内容目录描述无效 " + "、".join(errors))
			else:
				push_error("内容目录格式无效：%s" % CATALOG_PATH)
	return _data


static func _info(table: String, kind: String) -> Dictionary:
	return load_catalog().get(table, {}).get(kind, {})


static func scroll_info(kind: String) -> Dictionary:
	return _info("scrolls", kind)


## 同一卷轴可能同时有常驻和临时两张。只为本场生成的实例加标签。
static func held_scroll_info(card: Dictionary) -> Dictionary:
	var info := scroll_info(card.kind)
	if not card.get("temporary", false) or "battleOnly" in info.keywords:
		return info
	var tag := "【%s】" % keyword_info("battleOnly").label
	return info.merged({"description": tag + info.description, "keywords": ["battleOnly"] + info.keywords}, true)


## 按出牌者当下的装备计算投掷伤害和空槽加值，不在目录中缓存人物状态。
static func cast_summary(kind: String, info: Dictionary, context: Dictionary, equipment: Array = []) -> String:
	var data := Rules.load_rules()
	var effects: Array = data.scrolls.get(kind, {}).get("effects", [])
	if effects.size() == 1 and effects[0].type == "weaponThrow":
		var hit := Progress.weapon_throw({"equipment":equipment}, effects[0], data)
		context = context.merged({"weapon":hit}, true)
	elif effects.size() == 1 and effects[0].get("resolve", {}).get("handler") == "scrolls.emptySlotBonus":
		var slots := Progress.empty_slots({"equipment":equipment}, data)
		var bonus: int = data.handlers[effects[0].resolve.handler].parameters.bonus
		context = context.merged({"emptySlots":slots, "slotBonus":bonus * slots}, true)
	return CastSummary.compose(info, effects, context, load_catalog())


static func scroll_name(kind: String) -> String:
	return scroll_info(kind).get("name", kind)


## 结算通知只带展示名。仅供当前席位已揭晓的卷轴匹配插图。
static func scroll_kind_by_name(display_name: String) -> String:
	var scrolls: Dictionary = load_catalog().scrolls
	for kind: String in scrolls:
		if scrolls[kind].name == display_name:
			return kind
	return ""


static func is_interference_scroll(kind: String) -> bool:
	return scroll_info(kind).get("group", "") == "interference"


static func is_movement_scroll(kind: String) -> bool:
	return scroll_info(kind).get("group", "") == "movement"


static func enemy_info(kind: String, phase := 1) -> Dictionary:
	var info := _info("enemies", kind)
	if not info.has("revival"):
		return info
	var form := info.merged(info.revival, true) if phase == 2 else info.duplicate()
	form.abilities = info.abilities.filter(func(skill): return skill.get("phase", 1) == phase)
	return form


static func enemy_name(kind: String) -> String:
	return enemy_info(kind).get("name", kind)


static func affix_info(kind: String) -> Dictionary:
	return _info("eliteAffixes", kind)


static func equipment_info(kind: String) -> Dictionary:
	return _info("equipment", kind)


static func enhancement_text(category: String, level := 1) -> String:
	var modifier: Dictionary = Rules.load_rules().forge.enhancements.get(category, {})
	if modifier.is_empty():
		return ""
	var stat: String = {"weapon": "攻击", "armor": "防御", "shoes": "移动骰上限"}[category]
	return "%s +%d" % [stat, int(modifier.value) * level]


## 详情只扩展当前实例。湖中女神的加成独立于强化和铭刻，不点亮锻造标记。
static func equipped_info(item: Dictionary) -> Dictionary:
	var base := equipment_info(item.kind)
	if base.is_empty():
		return {}
	var rules := Rules.load_rules()
	var level := Progress.level(item, rules)
	var extra := PackedStringArray()
	if level > 0:
		var prefix := "强化 %d 次" % level if item.has("enhanceLevel") or level > 1 else "强化"
		extra.append(prefix + " · " + enhancement_text(base.category, level))
	if item.has("inscription"):
		extra.append("铭刻 · 开战时获得 %d 张「%s」的临时副本" % [
			Progress.inscription_copies(item, rules), scroll_name(item.inscription)])
	var forged := not extra.is_empty()
	if base.category == "weapon" and item.get("lakeAttackBonus", 0) > 0:
		extra.append("湖中女神 · 武器攻击 +%d" % item.lakeAttackBonus)
	if extra.is_empty():
		return base
	return base.merged({"forged": forged, "rarity": Progress.rarity(item, rules),
		"description": base.description + "\n" + "\n".join(extra)}, true)


static func blessing_info(kind: String) -> Dictionary:
	return _info("blessings", kind)


static func stat_growth_info(option: String) -> Dictionary:
	return _info("statGrowth", option)


static func camp_shop_info() -> Dictionary:
	return load_catalog().campShop


static func map_event_info(kind: String) -> Dictionary:
	return _info("mapEvents", kind)


static func keyword_info(kind: String) -> Dictionary:
	return _info("keywords", kind)


static func trap_effect(info: Dictionary) -> String:
	return info.description.trim_prefix("【%s】" % keyword_info("trap").label)


static func scroll_exchange_hint() -> String:
	var special: Dictionary = Rules.load_rules().rarity.specialScrolls
	var parts := PackedStringArray(["同稀有度随机换，可能同名"])
	for grade: String in special:
		parts.append("%s换 %s 牌" % [grade, special[grade].exchangeRarity])
	return "。".join(parts)


static func detail_text(info: Dictionary) -> String:
	var lines := PackedStringArray([info.description])
	if info.has("detailNote"):
		lines.append(info.detailNote)
	for key: String in info.get("keywords", []):
		var keyword := keyword_info(key)
		lines.append("【%s】%s" % [keyword.label, keyword.rule])
	for key: String in info.get("terms", []):
		var term := rule_term_info(key)
		lines.append("%s · %s" % [term.label, term.rule])
	return "\n".join(lines)


static func rule_term_info(kind: String) -> Dictionary:
	return _info("ruleTerms", kind)
