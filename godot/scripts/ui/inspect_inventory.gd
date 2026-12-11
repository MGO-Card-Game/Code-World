extends VBoxContainer

signal selected(instance_id: String)

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const Scroll = preload("res://scripts/ui/scroll_card.gd")
const Catalog = preload("res://scripts/data/content_catalog.gd")
const Visual = preload("res://scripts/anim/visual_state.gd")

var gear_buttons: Dictionary[String, Button] = {}
var scroll_buttons: Dictionary[String, Scroll] = {}
var _empty_gear := Label.new()
var back_face := Scroll.new()
var hand_hint := Label.new()


func _ready() -> void:
	%Equipment.minimum_size_changed.connect(_fit_gear_rows)
	%Equipment.add_child(_empty_gear)
	_empty_gear.theme_type_variation = &"HintLabel"
	_empty_gear.text = "尚未装备物品"
	%Hand.add_child(back_face)
	back_face.show_card({}, false)
	back_face.disabled = true
	back_face.focus_mode = Control.FOCUS_NONE
	back_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	%Hand.add_child(hand_hint)
	hand_hint.theme_type_variation = &"SubtleLabel"


## 对手分支只计数。即使收到未裁剪的状态，也不会按卷轴种类取图、建按钮或填提示。
func show_items(player: Dictionary, mine: bool, pending: Array, selected_id: String) -> Dictionary:
	var selected_item := {}
	var equipped := []
	for item: Dictionary in player.equipment:
		var id: String = item.instanceId
		if not Visual.is_revealed(id, pending):
			continue
		var info := Catalog.equipment_info(item.kind)
		if not gear_buttons.has(id):
			var button := Button.new()
			button.toggle_mode = true
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			button.pressed.connect(selected.emit.bind(id))
			%Equipment.add_child(button)
			gear_buttons[id] = button
		var button := gear_buttons[id]
		if button.get_meta(&"kind", "") != item.kind:
			_style_gear(button, info)
			button.set_meta(&"kind", item.kind)
		button.set_pressed_no_signal(id == selected_id)
		if id == selected_id:
			selected_item = {"info": info, "scroll": false}
		equipped.append(id)
	_sync_order(%Equipment, gear_buttons, equipped)
	%EquipmentHeading.text = "装备 · %d 件" % equipped.size()
	_empty_gear.visible = equipped.is_empty()

	var count := 0
	var face_up := []
	for card: Dictionary in player.scrolls:
		var id: String = card.instanceId
		if not Visual.is_revealed(id, pending):
			continue
		count += 1
		if not mine or card.get("hidden", false):
			continue
		var info := Catalog.scroll_info(card.kind)
		if not scroll_buttons.has(id):
			var face := Scroll.new()
			face.toggle_mode = true
			face.lift_face = false
			face.pressed.connect(selected.emit.bind(id))
			%Hand.add_child(face)
			scroll_buttons[id] = face
		var face := scroll_buttons[id]
		if face.get_meta(&"kind", "") != card.kind:
			face.show_card(info, true, card.kind)
			face.tooltip_text = "%s · %s · %s" % [info.name, info.rarity, info.categoryName]
			face.accessibility_name = face.tooltip_text
			face.set_meta(&"kind", card.kind)
		face.set_chosen(id == selected_id)
		if id == selected_id:
			selected_item = {"info": info, "scroll": true}
		face_up.append(id)
	_sync_order(%Hand, scroll_buttons, face_up)
	%ScrollHeading.text = ("卷轴手牌 · %d 张" if mine else "卷轴手牌 · %d 张暗牌") % count
	back_face.visible = count > face_up.size()
	hand_hint.visible = back_face.visible or count == 0
	hand_hint.text = "牌背朝上 · 仅持有者可见" if back_face.visible else "暂无卷轴"
	return selected_item


func reset_scroll() -> void:
	%GearScroll.scroll_vertical = 0
	%HandScroll.scroll_horizontal = 0


func _fit_gear_rows() -> void:
	%GearScroll.custom_minimum_size.y = minf(%Equipment.get_combined_minimum_size().y, 88)


func clear_items() -> void:
	_sync_order(%Equipment, gear_buttons, [])
	_sync_order(%Hand, scroll_buttons, [])


static func _sync_order(row: Container, buttons: Dictionary, ids: Array) -> void:
	for id: String in buttons.keys():
		if id not in ids:
			var button: Button = buttons[id]
			row.remove_child(button)
			button.queue_free()
			buttons.erase(id)
	for index in ids.size():
		var button: Button = buttons[ids[index]]
		if button.get_index() != index:
			row.move_child(button, index)


static func _style_gear(button: Button, info: Dictionary) -> void:
	var edge: Color = Palette.RARITY_LINE[info.rarity]
	var fill: Color = Palette.PANEL.blend(Color(Palette.RARITY_GROUND[info.rarity], 0.35))
	button.add_theme_stylebox_override("normal", Palette.flat_box(fill, edge, 2, 5))
	button.add_theme_stylebox_override("hover", Palette.flat_box(fill.lightened(0.12), edge, 2, 5))
	var chosen := Palette.flat_box(fill.lightened(0.15), Palette.GOLD_BRIGHT, 2, 5)
	button.add_theme_stylebox_override("pressed", chosen)
	button.add_theme_stylebox_override("hover_pressed", chosen)
	button.add_theme_color_override("font_pressed_color", Palette.GOLD_BRIGHT)
	button.icon = Sprites.equipment_icon(info.category)
	button.text = "%s\n%s · %s" % [info.name, category_label(info), info.rarity]
	button.accessibility_name = "%s · %s · %s" % [info.name, category_label(info), info.rarity]


static func category_label(info: Dictionary) -> String:
	return "鞋履" if info.category == "shoes" else info.categoryName
