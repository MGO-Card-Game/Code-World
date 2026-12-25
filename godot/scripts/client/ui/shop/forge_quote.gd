extends RefCounted

## 只在操作席选中装备时生成。工费、可用材料和进化结果全部来自规则的只读报价。
const Forge = preload("res://scripts/shared/rules/forge.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")

const DEFAULT_SPEECH := "每次到店只开一炉，想好再下锤。"

var cards: Array[Dictionary] = []
var index: int
var category: String
var can_enhance: bool
var can_inscribe: bool
var preview := ""
var preview_rarity := ""
var detail := ""
var speech := DEFAULT_SPEECH
var caption := ""
var cost := 0
var action := {}


func _init(player: Dictionary, item: Dictionary, engraving: bool, selected_index: int, rules: Dictionary) -> void:
	var info: Dictionary = rules.equipment[item.kind]
	category = info.category
	can_enhance = info.get("canEnhance", true)
	can_inscribe = category in rules.forge.inscriptions
	index = selected_index
	for card: Dictionary in player.scrolls:
		var price := Forge.inscription_price(item, card, rules)
		if price > 0:
			cards.append({"instanceId":card.instanceId, "kind":card.kind, "price":price})
	if engraving:
		_inscription(player, item, rules)
	else:
		_enhancement(item, rules)


func _inscription(player: Dictionary, item: Dictionary, rules: Dictionary) -> void:
	if cards.is_empty():
		preview = "没有可用的%s卷轴" % ("攻击" if category == "weapon" else "防守")
		detail = "需要一张 N 或 R 级常规卷轴。已铭刻的同名卷轴不能重复使用。"
		return
	index = clampi(index, 0, cards.size() - 1)
	var card := cards[index]
	var info := Catalog.scroll_info(card.kind)
	var old: String = Catalog.scroll_name(item.inscription) if item.has("inscription") else "空槽"
	var cost_text := "消耗 1 张，原铭刻消失" if item.has("inscription") else "消耗 1 张"
	preview = "%s → %s    %s，每场开战时获得 %d 张临时副本。" % [
		old, info.name, cost_text, Forge.Progress.inscription_copies(item, rules)]
	detail = info.description
	var rarity := Forge.Progress.rarity(item, rules)
	cost = card.price
	var base: int = rules.forge.inscriptionBasePrices[info.rarity]
	speech = "%s 级卷轴 %d 金币，" % [info.rarity, base]
	speech += "%s 级装备加收 %d 金币。" % [rarity, cost - base] if cost > base else "%s 级装备不加价。" % rarity
	for worn: Dictionary in player.equipment:
		var blocked: Array = rules.equipment[worn.kind].get("effects", {}).get("blockedScrollTimings", [])
		if rules.scrolls[card.kind].timings[0] in blocked:
			speech = "穿着%s时，这张卷轴用不了。" % Catalog.equipment_info(worn.kind).name
			break
	action = {"type":"forgeEquipment", "equipmentId":item.instanceId, "operation":"inscribe", "scrollId":card.instanceId}
	caption = "确认覆盖" if item.has("inscription") else "确认铭刻"


func _enhancement(item: Dictionary, rules: Dictionary) -> void:
	var offer := Forge.enhancement_offer(item, rules)
	var info: Dictionary = rules.equipment[item.kind]
	preview = Catalog.enhancement_text(category)
	if offer.is_empty():
		if not info.get("canEnhance", true):
			preview = "%s · 不可强化" % info.name
			detail = "此武器只能铭刻。可选择一张 N 或 R 级攻击卷轴。"
		elif info.has("evolvedFrom"):
			preview = "%s · 已满级" % info.name
			detail = "已完成进化，仍可铭刻 N 或 R 级卷轴。"
		else:
			detail = "此装备已强化，无法重复强化。"
		return
	action = {"type":"forgeEquipment", "equipmentId":item.instanceId, "operation":"enhance"}
	var evolves: bool = offer.item.kind != item.kind
	if info.has("evolvesTo"):
		var next: Dictionary = rules.equipment[offer.item.kind]
		var bonus := Catalog.enhancement_text(category, offer.item.enhanceLevel)
		preview = "%s → %s   %s" % [offer.fromRarity, offer.toRarity, next.name]
		preview_rarity = offer.toRarity
		if evolves:
			speech = "最后一锤，唤醒刀中之鬼。"
			detail = "进化后累计%s。%s保留铭刻。" % [bonus, Catalog.equipment_info(offer.item.kind).description]
		else:
			detail = "第 %d 次强化后累计%s。第三次强化时进化为里·鬼切。" % [offer.item.enhanceLevel, bonus]
	else:
		detail = "此装备只可强化一次。强化随装备保留，与铭刻共存。"
	caption = "确认进化" if evolves else "确认强化"
	cost = offer.cost
