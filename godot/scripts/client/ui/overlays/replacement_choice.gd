extends HBoxContainer

## 满槽时左侧只展示新品，所有换下操作都跟随右侧的持有物。放弃留在滚动区外。
signal chosen(action: Dictionary)

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Loot = preload("res://scripts/client/ui/common/pve_loot_cards.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Preview = preload("res://scripts/client/ui/overlays/equipment_preview.gd")
const WIDTH := 808

var offer := PanelContainer.new()
var owned := VBoxContainer.new()
var footer := HBoxContainer.new()
var hint := Label.new()
var buttons: Dictionary[String, Button] = {}
var _default_hint := ""


func _init() -> void:
	hide()
	custom_minimum_size = Vector2(WIDTH, 264)
	size_flags_horizontal = SIZE_SHRINK_CENTER
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 32)
	offer.add_theme_stylebox_override("panel", Palette.pixel_box(
		Palette.PANEL.lerp(Palette.WOOD, 0.56), Palette.BORDER_WARM, 16))
	offer.draw.connect(_draw_corners)
	add_child(offer)
	owned.size_flags_horizontal = SIZE_EXPAND_FILL
	owned.add_theme_constant_override("separation", 6)
	add_child(owned)
	footer.hide()
	footer.size_flags_horizontal = SIZE_SHRINK_CENTER
	footer.custom_minimum_size = Vector2(WIDTH, 52)
	footer.add_theme_constant_override("separation", 16)
	footer.draw.connect(func() -> void:
		footer.draw_rect(Rect2(Vector2.ZERO, footer.size), Color(Palette.INK, 0.58))
		footer.draw_rect(Rect2(0, 0, footer.size.x, 2), Color(Palette.MUTED, 0.3)))
	hint.size_flags_horizontal = SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_constant_override("line_spacing", 4)
	Palette.apply_text_shadow(hint, 1)
	footer.add_child(hint)


func clear() -> void:
	if not visible:
		return
	hide()
	footer.hide()
	buttons.clear()
	_default_hint = ""
	for parent: Control in [offer, owned, footer]:
		for child in parent.get_children():
			if child != hint:
				parent.remove_child(child)
				child.queue_free()


func present(player: Dictionary, choice: Dictionary, items: Array, blessing: bool, mine: bool, locked: bool) -> void:
	# 外层按新品实例和观看席清理。重复广播只刷新锁定状态，保留焦点和滚动位置。
	if not visible:
		show()
		footer.visible = mine
		_build(player, choice, items, blessing, mine)
	set_locked(locked)


func set_locked(locked: bool) -> void:
	for button: Button in buttons.values():
		button.disabled = locked


func _build(player: Dictionary, choice: Dictionary, items: Array, blessing: bool, mine: bool) -> void:
	var offered: Dictionary = choice.offered
	var info := _info(offered, blessing)
	var single := items.size() == 1
	var badge := "新赐福" if blessing else "新装备"
	var verb := "获得" if blessing else "装备"
	var target := "一项赐福" if blessing else "一件" + str(info.categoryName)
	_default_hint = "换下%s，即可%s「%s」。" % [target, verb, info.name]
	_show_offer(offered, info, blessing, single, badge)
	_show_owned_heading(blessing)
	var same_kind: bool = items.size() == 2 and items[0].kind == items[1].kind
	for i in items.size():
		var item: Dictionary = items[i]
		var old := _info(item, blessing)
		if i > 0:
			owned.add_child(_line())
		var row: BoxContainer = VBoxContainer.new() if single else HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.size_flags_vertical = SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 14)
		owned.add_child(row)
		_fill(row, item, old, blessing, false, single)
		if not mine:
			continue
		var result := Preview.compare(player, item, offered, blessing)
		var label := "换下" + (str(old.name) if single else "")
		var name_in_slot: String = old.name
		if same_kind:
			label += "第%d件" % (i + 1)
			name_in_slot += " · %d" % (i + 1)
		var preview := "换下「%s」  →  %s「%s」" % [name_in_slot, verb, info.name]
		if not result.delta.is_empty():
			preview += "\n" + result.delta
		var action := {"type": "chooseEquipment", "replaceInstanceId": item.instanceId}
		if blessing:
			action = {"type": "chooseBlessing", "replace": true, "replaceInstanceId": item.instanceId}
		var button := _button(row, item.instanceId, label, action, preview, result.gold)
		button.custom_minimum_size.x = 190 if single else (84 if blessing else 148)
		button.accessibility_name = "换下%s" % name_in_slot
		button.add_theme_stylebox_override("normal", Palette.pixel_box(Palette.WOOD, Palette.BORDER_WARM, 7, Palette.BUTTON_SHADE))
		button.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
		if single:
			_default_hint = preview
	if mine:
		_show_decline(player, choice, blessing, badge, info.name)
		_preview()


func _show_offer(offered: Dictionary, info: Dictionary, blessing: bool, single: bool, badge: String) -> void:
	offer.custom_minimum_size.x = 368 if single else 304
	var face := VBoxContainer.new()
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.add_theme_constant_override("separation", 14)
	offer.add_child(face)
	var ribbon := CenterContainer.new()
	ribbon.size_flags_horizontal = SIZE_SHRINK_CENTER
	ribbon.custom_minimum_size = Vector2(120, 24)
	ribbon.draw.connect(_draw_ribbon.bind(ribbon))
	ribbon.add_child(_label(badge, Palette.INK))
	face.add_child(ribbon)
	_fill(face, offered, info, blessing, true, true)


func _show_owned_heading(blessing: bool) -> void:
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	heading.add_child(_line())
	heading.add_child(_label("已有赐福" if blessing else "已装备", Palette.MUTED))
	heading.add_child(_line())
	owned.add_child(heading)


func _show_decline(player: Dictionary, choice: Dictionary, blessing: bool, badge: String, item_name: String) -> void:
	var decline := {"type": "chooseBlessing", "replace": false} if blessing else {"type": "chooseEquipment"}
	var keep := "保留现有%s，放弃「%s」。" % ["赐福" if blessing else "装备", item_name]
	var caption := "放弃" + badge
	var gold := 0
	if not blessing:
		if choice.get("salvageOnDecline", true):
			gold = Preview.compare(player, {}, choice.offered, false).gold
		else:
			caption += "    不返金"
			keep += "本次消费不返还金币。"
	var skip := _button(footer, "decline", caption, decline, keep, gold)
	skip.custom_minimum_size.x = 168
	Palette.style_ghost_button(skip)


func _button(parent: Control, key: String, caption: String, action: Dictionary, preview: String, gold: int) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 40
	button.size_flags_horizontal = SIZE_SHRINK_CENTER
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.accessibility_description = preview
	if gold > 0:
		button.text += "  +%d 金币" % gold
		button.accessibility_description += "    回收 +%d 金币" % gold
	button.pressed.connect(func() -> void:
		if button.is_visible_in_tree() and not button.disabled:
			chosen.emit(action))
	button.mouse_entered.connect(Modal.follow_hover.bind(button, buttons))
	button.mouse_entered.connect(_preview.bind(button))
	button.focus_entered.connect(_preview.bind(button))
	button.mouse_exited.connect(_preview)
	button.focus_exited.connect(_preview)
	parent.add_child(button)
	buttons[key] = button
	return button


func _preview(current: Button = null) -> void:
	if current == null:
		for button: Button in buttons.values():
			if button.has_focus() or button.is_hovered():
				current = button
				break
	hint.text = _default_hint if current == null else current.accessibility_description


static func _info(item: Dictionary, blessing: bool) -> Dictionary:
	return Catalog.blessing_info(item.kind) if blessing else Catalog.equipped_info(item)


func _fill(parent: BoxContainer, item: Dictionary, info: Dictionary, blessing: bool, fresh: bool, centered: bool) -> void:
	var color: Color = Palette.RARITY_LINE.get(info.get("rarity", ""), Palette.GOLD_BRIGHT)
	var icon := Sprites.icon(Sprites.reward_icon(item.kind) if blessing else Art.equipment_icon(item.kind))
	icon.name = "Icon"
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var side := 96 if fresh else (48 if blessing else 64)
	icon.custom_minimum_size = Vector2(side, side)
	icon.size_flags_horizontal = SIZE_SHRINK_CENTER
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	if fresh:
		var light := Loot.Light.new()
		light.tint = Palette.GOLD_BRIGHT
		light.show_behind_parent = true
		light.mouse_filter = MOUSE_FILTER_IGNORE
		icon.add_child(light)
		light.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = SIZE_EXPAND_FILL
	copy.size_flags_vertical = SIZE_SHRINK_CENTER
	copy.add_theme_constant_override("separation", 5)
	parent.add_child(copy)
	var heading := HBoxContainer.new()
	heading.alignment = BoxContainer.ALIGNMENT_CENTER if centered else BoxContainer.ALIGNMENT_BEGIN
	heading.add_theme_constant_override("separation", 8)
	copy.add_child(heading)
	var caption := _label(info.name, color)
	caption.name = "CardName"
	caption.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	heading.add_child(caption)
	if not blessing:
		var grade := _label(info.rarity, color)
		grade.size_flags_vertical = SIZE_SHRINK_CENTER
		grade.add_theme_stylebox_override("normal", Palette.flat_box(Palette.INK, color, 1, 3))
		heading.add_child(grade)
	var effect := Modal.wrapped_description(info) if blessing or fresh else Modal.equipment_summary(item.kind, info)
	var note := _label(effect, Palette.TEXT)
	note.name = "Note"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	note.add_theme_constant_override("line_spacing", 3)
	copy.add_child(note)
	parent.accessibility_name = info.name
	parent.accessibility_description = Modal.card_description(info)
	parent.tooltip_text = Catalog.detail_text(info)
	copy.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED


func _label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", color)
	if color == Palette.INK:
		label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	else:
		Palette.apply_text_shadow(label, 1)
	return label


func _line() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(Palette.MUTED, 0.3)
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	line.size_flags_vertical = SIZE_SHRINK_CENTER
	line.custom_minimum_size.y = 2
	line.mouse_filter = MOUSE_FILTER_IGNORE
	return line


func _draw_corners() -> void:
	for x in [0, int(offer.size.x) - 3]:
		for y in [0, int(offer.size.y) - 3]:
			offer.draw_rect(Rect2(x if x == 0 else x - 15, y, 18, 3), Palette.GOLD_BRIGHT)
			offer.draw_rect(Rect2(x, y if y == 0 else y - 15, 3, 18), Palette.GOLD_BRIGHT)


func _draw_ribbon(ribbon: Control) -> void:
	for y in 6:
		var inset := mini(y, 5 - y) * 4
		ribbon.draw_rect(Rect2(inset, y * 4, 120 - inset * 2, 4), Palette.GOLD if y == 5 else Palette.GOLD_BRIGHT)
	for x in [25, 91]:
		ribbon.draw_rect(Rect2(x, 10, 4, 4), Palette.WOOD)
