extends "res://scripts/client/ui/common/phase_modal.gd"

## 商栈、旅商与铁匠铺共用。仅在本地选择，确认时按实例提交，实际价格由房主结算。
signal closed

const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Preview = preload("res://scripts/client/ui/overlays/equipment_preview.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const CATEGORIES := ["weapon", "armor", "shoes", "accessory", "accessory"]
const LABELS := ["武器", "防具", "鞋具", "饰品一", "饰品二"]

var slots := HBoxContainer.new()
var wallet := Label.new()
var description := Label.new()
var delta := Label.new()
var warning := Label.new()
var back := Button.new()
var confirm := Button.new()
var _rules := Rules.load_rules()
var _player := {}
var _prices := {}
var _selected := ""
var _locked := false


class Slot extends Button:
	const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
	var item := {}
	var info := {}
	var label: String
	var amount := 0

	func _init(caption: String) -> void:
		label = caption
		toggle_mode = true
		custom_minimum_size.y = 140
		size_flags_horizontal = SIZE_EXPAND_FILL
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		Palette.style_tab_button(self)

	func clear_item() -> void:
		item = {}
		info = {}
		amount = 0
		accessibility_name = label + " · 未装备"
		tooltip_text = ""
		accessibility_description = ""
		queue_redraw()

	func display(gear: Dictionary, player: Dictionary, prices: Dictionary, rules: Dictionary) -> void:
		if gear.is_empty():
			clear_item()
			return
		item = gear
		info = Catalog.equipped_info(item)
		amount = Economy.gold_gain(player, prices[info.rarity], rules)
		accessibility_name = "%s · %s · %s · 回收 %d 金币" % [label, info.name, info.rarity, amount]
		tooltip_text = Modal.item_tooltip(info)
		accessibility_description = tooltip_text
		queue_redraw()

	func _draw() -> void:
		var center := floorf(size.x / 2)
		var rect := Rect2(Vector2.ZERO, size)
		if item.is_empty():
			draw_style_box(Palette.socket_box(0), rect)
			draw_string(Palette.FONT, Vector2(10, 20), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Palette.MUTED)
			var ghost := Sprites.equipment_icon(CATEGORIES[get_index()])
			draw_texture(ghost, Vector2(center, 62) - ghost.get_size() / 2, Color(Color.WHITE, 0.30))
			draw_string(Palette.FONT, Vector2(0, 108), "未装备", HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Palette.MUTED)
			return
		var color: Color = Palette.RARITY_LINE[info.rarity]
		var ground: Color = Palette.RARITY_GROUND.get(info.rarity, Palette.WOOD_INSET)
		var fill := Palette.WOOD_INSET.lerp(ground, 0.24 if not button_pressed else 0.38)
		draw_rect(rect.grow(-2), fill)
		draw_rect(Rect2(4, 4, size.x - 8, 2), Color(color, 0.32))
		draw_string(Palette.FONT, Vector2(10, 20), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Palette.MUTED)
		draw_texture_rect(Art.equipment_icon(item.kind), Rect2(center - 32, 26, 64, 64), false)
		if info.get("forged", false):
			draw_texture(Sprites.FORGED, Vector2(size.x - 24, 74))
		draw_string(Palette.FONT, Vector2(0, 103), info.name, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, color)
		draw_string(Palette.FONT, Vector2(0, 124), "+%d 金币" % amount, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Palette.GOLD_BRIGHT)
		if button_pressed or has_focus(true):
			draw_rect(rect.grow(-1), Palette.GOLD_BRIGHT, false, 2)
		RarityMark.draw_top(self, info.rarity)


func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	emblem.texture = Sprites.scaled("coin", 24)
	kicker.add_theme_font_size_override("font_size", 24)
	header.add_child(wallet)
	wallet.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Palette.MUTED)
	column.add_child(slots)
	column.move_child(slots, body_scroll.get_index())
	slots.add_theme_constant_override("separation", 8)
	for label: String in LABELS:
		var slot := Slot.new(label)
		slots.add_child(slot)
		slot.pressed.connect(_select.bind(slot))
	var frame := PanelContainer.new()
	var note_box := Palette.parchment_panel(10)
	note_box.content_margin_top = 8
	note_box.content_margin_bottom = 8
	frame.add_theme_stylebox_override("panel", note_box)
	body.add_child(frame)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 7)
	frame.add_child(details)
	for label: Label in [description, delta, warning]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		details.add_child(label)
	description.add_theme_color_override("font_color", Palette.PARCHMENT_INK)
	delta.add_theme_color_override("font_color", Color("1d6336"))
	warning.add_theme_color_override("font_color", Palette.PARCHMENT_CRIMSON)
	var footer := HBoxContainer.new()
	column.add_child(footer)
	back.text = "返回柜台"
	Palette.style_wood_button(back, Palette.FONT_SIZE)
	Palette.style_primary_button(confirm, 12, true)
	for button: Button in [back, confirm]:
		button.custom_minimum_size = Vector2(216 if button == confirm else 132, 38)
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		footer.add_child(button)
	footer.add_spacer(false)
	footer.move_child(confirm, -1)
	back.pressed.connect(cancel_sale)
	confirm.pressed.connect(_submit)


func open_sale() -> void:
	clear()
	phase_key = ["equipmentSale"]


func clear() -> void:
	hide()
	phase_key = []
	_selected = ""
	_player = {}
	_prices = {}
	confirm.accessibility_description = ""
	confirm.text = ""
	description.text = ""
	description.accessibility_name = ""
	wallet.text = ""
	delta.text = ""
	warning.text = ""
	for slot: Slot in slots.get_children():
		slot.clear_item()


func set_game_state(state: Dictionary, viewer: String, pending: bool, available: bool) -> void:
	if phase_key.is_empty():
		return
	if not available or not state.has("equipmentResale") or state.get("landingPlayerId", state.activePlayerId) != viewer:
		clear()
		return
	var player: Dictionary = state.players[viewer]
	var prices: Dictionary = state.equipmentResale
	var key := ["equipmentSale", viewer, state.turn, state.phase.kind, player.position, player.equipment, prices]
	if phase_key.size() > 1 and key != phase_key:
		clear()
		return
	var forge: bool = state.phase.kind == "forge"
	_player = player
	_prices = prices
	_locked = pending
	if phase_key.size() == 1:
		phase_key = key
		var place := "旅商" if state.get("canUseCampShop", false) else "商栈"
		kicker.text = "铁匠铺 · 回收装备" if forge else place + " · 回收装备"
		title.text = "回收基价提高 %d%%，不占用加工次数。" % _rules.economy.equipmentResale.forgePremiumPercent if forge else "本次到店的回收报价保持不变。"
		var used := {}
		for slot: Slot in slots.get_children():
			var gear := {}
			for item: Dictionary in player.equipment:
				if item.instanceId not in used and _rules.equipment[item.kind].category == CATEGORIES[slot.get_index()]:
					gear = item
					used[item.instanceId] = true
					break
			slot.display(gear, player, prices, _rules)
	show()
	_refresh()


func _select(slot: Slot) -> void:
	if not _locked and not slot.item.is_empty():
		_selected = slot.item.instanceId
		_refresh()


func _refresh() -> void:
	back.disabled = _locked
	confirm.disabled = _locked or _selected.is_empty()
	confirm.text = "确认回收"
	confirm.accessibility_description = "请先选择一件装备"
	description.accessibility_name = ""
	wallet.text = "持有 %d 金币" % _player.gold
	description.text = "选择一件已穿戴的装备，查看卸下后的属性变化。"
	var quotes := PackedStringArray()
	for tier: String in _rules.rarity.order:
		quotes.append("%s  %d" % [tier, Economy.gold_gain(_player, _prices[tier], _rules)])
	delta.text = "每件实收（金币）    " + "     ".join(quotes)
	warning.text = "确认后装备将被移除，无法撤销。"
	for slot: Slot in slots.get_children():
		slot.disabled = _locked or slot.item.is_empty()
		var selected: bool = not slot.item.is_empty() and slot.item.instanceId == _selected
		slot.set_pressed_no_signal(selected)
		if not selected:
			continue
		var base: int = _prices[slot.info.rarity]
		var extra := "（含点石成金 +%d）" % (slot.amount - base) if slot.amount > base else ""
		wallet.text = "%d → %d 金币%s" % [_player.gold, _player.gold + slot.amount, extra]
		description.text = "「%s」    %s" % [slot.info.name, equipment_summary(slot.item.kind, slot.info)]
		description.accessibility_name = "「%s」%s" % [slot.info.name, slot.info.description]
		delta.text = "卸下后    " + Preview.describe(_player, slot.item, {}, true)
		var losses := PackedStringArray()
		if Catalog.Progress.level(slot.item, _rules) > 0:
			losses.append("强化")
		if slot.item.has("inscription"):
			losses.append("铭刻「%s」" % Catalog.scroll_name(slot.item.inscription))
		if slot.item.get("lakeAttackBonus", 0) > 0:
			losses.append("湖中女神加成")
		if not losses.is_empty():
			warning.text = "回收后%s一并消失，无法撤销。" % "、".join(losses)
			if slot.info.get("forged", false):
				warning.text += "不退还工费或卷轴。"
		confirm.text = "确认回收「%s」    +%d 金币" % [slot.info.name, slot.amount]
		confirm.accessibility_description = "%s。%s" % [delta.text, warning.text]


func cancel_sale() -> bool:
	if not is_visible_in_tree():
		return false
	if not _locked:
		clear()
		closed.emit()
	return true


func _submit() -> void:
	if is_visible_in_tree() and not confirm.disabled and not _selected.is_empty():
		action_requested.emit({"type":"sellEquipment", "equipmentId":_selected, "accept":true})
