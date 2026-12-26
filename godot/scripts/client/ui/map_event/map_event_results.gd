extends VBoxContainer

## 只呈现这一席收到的结算。短句描述场景，变化量取自事件，不用规则描述推算。
const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Values = preload("res://scripts/shared/data/description_values.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const LootCards = preload("res://scripts/client/ui/common/pve_loot_cards.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const SCENES := {
	"fallingRocks": "头顶传来一声脆响，碎石顺着山坡滚了下来。",
	"hotSpring": "石缝间升起热雾，一池暖泉藏在松林深处。",
	"roadsideRespite": "树下有块平整的青石，正好卸下行囊歇一歇。",
	"mire": "脚下一软，泥水没过了靴筒。",
	"doomPossession": "一缕黑雾缠上斗篷，怎么也甩不掉。",
	"impulseBuy": "摊主拍着包裹说，里面的宝贝绝对值这个价。",
	"guardianInscription": "拂去石碑上的苔藓，一道盾纹亮了起来。",
	"veteranGuidance": "老武者停下脚步，指点了几处发力的诀窍。",
	"harmony": "天平轻轻摇晃。剑与盾之间，力量可以相互转移。",
	"eliteHunter": "猎手蹲下身，指向泥地里一串巨大的足迹。",
	"commerceOutpost": "驼铃响起，商队还留着一个空位。",
	"weaponCollector": "收藏家掀开绒布，打量着旅人身上的装备。",
	"twinSlayer": "双子各执一面镜子，镜中浮现出卷轴的倒影。",
	"requisition": "行囊已经摊开，只等同行的旅人交出卷轴。",
	"casinoRoulette": "灯下的转盘缓缓停稳，庄家推来一摞筹码。",
}

var _rows: Array = []


func clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_rows = []
	hide()


## 优先读取通知上保留的公开结果。其他奖励只使用事件边界后的发放记录。
static func rewards(notice: Dictionary, state: Dictionary, viewer: String) -> Array:
	if notice.has("goldChange"):
		return [LootCards.coins(notice.goldChange, "事件奖励")]
	var entries := []
	var owner: String = notice.playerId
	var boundary := int(notice.get("revealAfterEventId", 0))
	if notice.has("exchanges"):
		for pair: Dictionary in notice.exchanges:
			var source := "用「%s」换得" % Catalog.scroll_name(pair.offered)
			var entry := LootCards.item("scroll", pair.received, source)
			entry.separateSource = true
			entries.append(entry)
		return entries
	if notice.kind == "requisition":
		for transfer: Dictionary in notice.get("publicTransfers", []):
			var from_viewer: bool = transfer.fromId == viewer
			var source := "来自你" if from_viewer else "来自" + str(state.players[transfer.fromId].name)
			var entry := LootCards.item("scroll", transfer.kind, source)
			entry.fromViewer = from_viewer
			entry.separateSource = true
			entries.append(entry)
		return entries
	for ev: Dictionary in state.get("lastEvents", []):
		if int(ev.id) <= boundary:
			continue
		if ev.get("playerId") == owner:
			match ev.type:
				"scrollGranted":
					entries.append(LootCards.item("scroll", ev.get("kind", ""), "事件奖励", "一张卷轴"))
				"equipmentGranted":
					entries.append(LootCards.item("equipment", ev.kind, "事件奖励"))
				"goldChanged":
					if ev.get("reason") == "event" and ev.to > ev.from:
						entries.append(LootCards.coins(ev, "事件奖励"))
	var resume: Dictionary = notice.get("resume", {})
	if resume.get("kind") == "equipmentChoice" and resume.choice.playerId == owner:
		entries.append(LootCards.item("equipment", resume.choice.offered.kind, "待选择"))
	return entries


static func narration(notice: Dictionary, mine: bool) -> PackedStringArray:
	var lines := PackedStringArray()
	for line: Dictionary in notice.lines:
		var text: String = line.text if mine else line.get("secret", {}).get("publicText", line.text)
		if text not in lines:
			lines.append(text)
	return lines


## 仅缓存这次通知边界之后的公开数值变化。重广播的 lastEvents 可能为空。
static func changes(notice: Dictionary, events: Array) -> Array:
	var result := []
	for ev: Dictionary in events:
		if ev.id <= notice.get("revealAfterEventId", 0) or ev.get("playerId") != notice.playerId:
			continue
		if ev.type == "baseStatChanged" or (ev.type in ["playerHpChanged", "goldChanged"] and ev.get("reason") == "event") \
				or (notice.kind == "impulseBuy" and ev.type == "equipmentGranted"):
			result.append(ev)
	return result


static func row(glyph: String, label: String, tint: Color, note := "", value := "") -> Dictionary:
	return {"glyph": glyph, "label": label, "tint": tint, "note": note, "value": value}


static func _equipment_row(kind: String, pending: bool) -> Dictionary:
	var info := Catalog.equipment_info(kind)
	var result := row(info.category, info.name, Palette.RARITY_LINE[info.rarity], "待取舍" if pending else "已装备")
	result.rarity = info.rarity
	return result


func _change_rows(records: Array, kind: String, playing_id: int) -> Array:
	var rows := []
	for ev: Dictionary in records:
		if playing_id and ev.id > playing_id:
			continue
		if ev.type == "equipmentGranted":
			rows.append(_equipment_row(ev.kind, false))
			continue
		var delta := int(ev.to) - int(ev.from)
		var hint := "%d → %d" % [ev.from, ev.to]
		var color := Palette.HEALING if delta > 0 else Palette.DANGER
		var value := Values.signed(delta)
		match ev.type:
			"playerHpChanged":
				if kind == "fallingRocks":
					hint += "    至少保留 %d 点生命" % Rules.load_rules().events.fallingRocks.effects[0].minimumHp
				rows.append(row("heart", "生命", color, hint, value))
			"goldChanged":
				rows.append(row("coin", "金币", color, hint, value))
			"baseStatChanged":
				var attack: bool = ev.stat == "attack"
				rows.append(row("sword" if attack else "shield", "基础攻击" if attack else "基础防御", color, hint + "    永久", value))
	return rows


func describe(notice: Dictionary, event: Dictionary, player: Dictionary, mine: bool, records: Array,
		playing_id: int, received_events: bool) -> String:
	var rows := _change_rows(records, notice.kind, playing_id)
	var lines := narration(notice, mine)
	var scene: String = SCENES.get(notice.kind, "")
	# 冲动消费满槽时只有待取舍的装备。零扣费或未掉血时也没有对应的数值事件。
	if notice.kind == "impulseBuy" and received_events and lines.size() == 3:
		if not playing_id:
			if not records.any(func(e: Dictionary) -> bool: return e.type == "goldChanged"):
				rows.push_front(row("coin", lines[0], Palette.MUTED))
			if not records.any(func(e: Dictionary) -> bool: return e.type == "playerHpChanged"):
				rows.insert(1, row("heart", lines[1], Palette.MUTED))
			var resume: Dictionary = notice.get("resume", {})
			if resume.get("kind") == "equipmentChoice":
				rows.append(_equipment_row(resume.choice.offered.kind, true))
		lines.clear()
	elif not records.is_empty() and notice.kind != "hotSpring":
		lines.clear()
	elif notice.kind in ["hotSpring", "roadsideRespite"] and records.is_empty() and player.hp == player.maxHp:
		rows.append(row("heart", "生命已满", Palette.HEALING, "%d / %d" % [player.hp, player.maxHp]))
		if received_events and notice.kind == "roadsideRespite":
			lines.clear()
	elif notice.kind == "fallingRocks" and player.hp == Rules.load_rules().events.fallingRocks.effects[0].minimumHp:
		rows.append(row("heart", "至少保留 %d 点生命" % player.hp, Palette.DANGER))
		# 缺少本次动作记录的回座快照仍须显示旁白，不能由剩余生命反推损失。
		if received_events:
			lines.clear()
	elif notice.kind == "mire" and player.get("skipNextMovement") != null:
		rows.append(row("shoes", "下个地图回合跳过移动骰", Palette.DANGER))
		lines.clear()
	elif notice.kind == "doomPossession":
		for penalty: Dictionary in player.get("timedStatPenalties", []):
			if penalty.kind == notice.kind:
				rows.append(row("skull", "攻击 −%d    防御 −%d" % [penalty.attack, penalty.defense],
					Palette.DANGER, "持续 %d 回合" % penalty.remainingTurns))
				lines.clear()
	elif notice.kind == "harmony" and notice.get("resume", {}).get("choice", {}).has("amount"):
		var amount: int = notice.resume.choice.amount
		rows.append(row("star", "可转换 %d 点基础属性" % amount, Palette.TEXT,
			"基础攻击 %d    基础防御 %d" % [player.baseAttack, player.baseDefense]))
		lines.clear()
	elif notice.kind == "casinoRoulette":
		lines = PackedStringArray([event.description])
	present(rows)
	if not scene.is_empty():
		lines.insert(0, scene)
	return "\n".join(lines) if not lines.is_empty() else event.description


func present(rows: Array) -> void:
	if rows == _rows:
		return
	clear()
	_rows = rows
	visible = not rows.is_empty()
	for row: Dictionary in rows:
		var inset := PanelContainer.new()
		var frame := Palette.flat_box(Palette.TOOLTIP_BG, Color(row.tint, 0.65), 0, 10)
		frame.border_width_left = 2
		frame.content_margin_top = 4 if rows.size() > 1 else 10
		frame.content_margin_bottom = frame.content_margin_top
		inset.add_theme_stylebox_override("panel", frame)
		add_child(inset)
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 10)
		inset.add_child(bar)
		var symbol := Sprites.equipment_icon(row.glyph) if row.glyph in Sprites.EQUIPMENT_FALLBACKS else Sprites.scaled(row.glyph, 24)
		bar.add_child(Sprites.icon(symbol))
		var label := _label(row.label, Palette.TEXT if row.value != "" else row.tint)
		bar.add_child(label)
		if row.note == "" and row.value == "":
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			continue
		if row.has("rarity"):
			bar.add_child(RarityMark.new(row.rarity))
		elif row.value != "":
			var delta := _label(row.value, row.tint)
			delta.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
			bar.add_child(delta)
		bar.add_spacer(false)
		bar.add_child(_label(row.note, Palette.MUTED))


func _label(text: String, tint: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", tint)
	return label
