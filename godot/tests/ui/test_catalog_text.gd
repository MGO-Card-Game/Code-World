extends "res://tests/support/catalog_fixture.gd"

const Choices = preload("res://scripts/client/ui/common/item_choices.gd")
const Inventory = preload("res://scripts/client/ui/inspect/inspect_inventory.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const Scroll = preload("res://scripts/client/ui/common/scroll_card.gd")


func run() -> void:
	for table: String in ["scrolls", "equipment"]:
		var hand := table == "scrolls"
		var choices := Choices.new("卷轴" if hand else "装备")
		for id: String in c[table]:
			var item := {"kind":id, "instanceId":id}
			var info := Catalog.held_scroll_info(item) if hand else Catalog.equipped_info(item)
			var button := choices._make_button(item)
			check.call(button.accessibility_name == info.name
				and button.accessibility_description == "%s · %s" % [info.rarity, info.description]
				and button.tooltip_text == "%s · %s\n%s" % [info.name, info.rarity, Catalog.detail_text(info)],
				"选择按钮的读屏与悬停保留稀有度文字和完整说明 " + id)
			var wrapped := Modal.wrapped_description(info)
			check.call(wrapped.replace("\u2060", "") == info.description, "自动排版不改文字或段落 " + id)
			for key: String in info.keywords:
				var keyword: Dictionary = c.keywords[key]
				var words: Array = keyword.get("forms", [keyword.label])
				check.call(words.any(func(word): return "\u2060".join(("【%s】" % word).split("")) in wrapped),
					"已标注的关键词与变体整体换行 " + id + "/" + key)
			button.free()
		choices.set_cards([{"instanceId":"secret", "hidden":true}])
		check.call(choices._buttons.is_empty(), "不为隐藏内容创建选择按钮 " + table)
		choices.free()
	for table: String in ["blessings", "eliteAffixes", "enemies", "mapEvents"]:
		for id: String in c[table]:
			var info: Dictionary = c[table][id]
			for entry: Dictionary in info.get("abilities", [info]):
				check.call(Modal.card_description(entry) == entry.description
					and Modal.wrapped_description(entry).replace("\u2060", "") == entry.description,
					"界面不二次添加标签 " + id + "/" + entry.name)
	var blade := {"kind":"oniBladeAwakened", "inscription":"precision", "enhanceLevel":3, "lakeAttackBonus":1}
	var gear := Catalog.equipped_info(blade)
	var notes: PackedStringArray = gear.description.trim_prefix(c.equipment[blade.kind].description).split("\n", false)
	var summary := Modal.equipment_summary(blade.kind, gear)
	check.call(notes.size() == 3 and summary.replace("\u2060", "") ==
		c.equipment[blade.kind].description.replace("\n", "  ") + "\n" + "    ".join(notes),
		"紧凑排版分开基础效果和实例附注，保留原值与顺序")
	for note: String in notes:
		check.call(summary.contains("\u2060".join(note.split(""))), "强化、铭刻与女神加成分别整行换行 " + note)
	var slot := Inventory.Slot.new("weapon")
	var sword := {"kind":"sword", "instanceId":"sword", "inscription":"might", "lakeAttackBonus":1}
	slot.bind_item(sword, false)
	check.call(slot.accessibility_description == Catalog.detail_text(Catalog.equipped_info(sword)), "装备槽读屏含铭刻和女神附加行")
	slot.bind_item({}, false)
	check.call(slot.tooltip_text.is_empty() and slot.accessibility_description.is_empty(), "空槽清除上一件装备信息")
	slot.free()
	var card := Scroll.new()
	card.show_card(c.scrolls.weakness, false, "weakness")
	card.accessibility_description = c.scrolls.weakness.description
	card.tooltip_text = Catalog.detail_text(c.scrolls.weakness)
	card.show_card({}, false)
	check.call(card.accessibility_description.is_empty() and card.tooltip_text.is_empty()
		and "虚弱" not in card.accessibility_name, "复用为牌背时清除上张牌的名称和详情")
	card.free()
