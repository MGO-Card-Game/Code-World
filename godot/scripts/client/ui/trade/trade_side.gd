extends PanelContainer

## 每一栏对应一个真实持有者。编辑和核对都按交出方计算余额与属性。
signal selection_changed
signal preview(button: Button)

const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const RulesData = preload("res://scripts/shared/data/rules_data.gd")
const Trading = preload("res://scripts/shared/rules/trading.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Choices = preload("res://scripts/client/ui/common/item_choices.gd")

var column := VBoxContainer.new()
var portrait := Sprites.icon()
var player_name := Label.new()
var status := Label.new()
var quantities := Label.new()
var coins := Label.new()
var editor := VBoxContainer.new()
var gold := SpinBox.new()
var inventory := ScrollContainer.new()
var scrolls := Choices.new("卷轴")
var equipment := Choices.new("装备")
var receipt := ScrollContainer.new()
var items := VBoxContainer.new()
var changes := HBoxContainer.new()
var balance := Label.new()
var attack := Label.new()
var defense := Label.new()
var health := Label.new()
var selected_summary := ""
var _wallet := HBoxContainer.new()
var _available := Label.new()
var _quick_gold: Array[Button] = []
var _accent := Palette.BORDER_WARM
var _right: bool
var _offer := {}


func _init(right: bool) -> void:
	_right = right
	size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 8)
	column.add_child(heading)
	heading.add_child(portrait)
	var identity := VBoxContainer.new()
	identity.alignment = BoxContainer.ALIGNMENT_CENTER
	identity.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(identity)
	player_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	identity.add_child(player_name)
	var progress := HBoxContainer.new()
	progress.add_theme_constant_override("separation", 10)
	identity.add_child(progress)
	progress.add_child(status)
	quantities.add_theme_color_override("font_color", Palette.MUTED)
	progress.add_child(quantities)
	_wallet.add_child(Sprites.icon(Art.icon("purse")))
	coins.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	coins.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	_wallet.add_child(coins)
	heading.add_child(_wallet)
	_build_editor()
	receipt.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	receipt.follow_focus = true
	receipt.size_flags_vertical = SIZE_EXPAND_FILL
	items.size_flags_horizontal = SIZE_EXPAND_FILL
	items.add_theme_constant_override("separation", 6)
	receipt.add_child(items)
	column.add_child(receipt)
	changes.alignment = BoxContainer.ALIGNMENT_CENTER
	changes.add_theme_constant_override("separation", 6)
	var caption := Label.new()
	caption.text = "交易后"
	caption.add_theme_color_override("font_color", Palette.MUTED)
	changes.add_child(caption)
	for pair: Array in [["coin", balance], ["sword", attack], ["shield", defense]]:
		changes.add_child(Sprites.icon(Sprites.scaled(pair[0], 12)))
		changes.add_child(pair[1])
	column.add_child(changes)
	health.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(health)
	draw.connect(_draw_seat_trim)
	clear_offer()


func _draw_seat_trim() -> void:
	draw_rect(Rect2(6, 5, maxf(0.0, size.x - 12), 2), Color(_accent, 0.72))


func _build_editor() -> void:
	editor.size_flags_vertical = SIZE_EXPAND_FILL
	editor.add_theme_constant_override("separation", 6)
	column.add_child(editor)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(Sprites.icon(Sprites.scaled("coin", 24)))
	_available.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	row.add_child(_available)
	gold.min_value = 0
	gold.step = 1
	gold.rounded = true
	gold.update_on_text_changed = true
	gold.size_flags_horizontal = SIZE_EXPAND_FILL
	# 透明图标只隐藏箭头。还要撤掉步进区和间距，否则右键仍会把报价改为全部或零。
	gold.add_theme_constant_override("set_min_buttons_width_from_icons", 0)
	gold.add_theme_constant_override("buttons_width", 0)
	gold.add_theme_constant_override("field_and_buttons_separation", 0)
	var blank := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	gold.add_theme_icon_override("updown", blank)
	gold.value_changed.connect(func(_amount: float) -> void: selection_changed.emit())
	row.add_child(gold)
	for spec: Array in [["-10", -10], ["+10", 10], ["+50", 50], ["全部", -1]]:
		var btn := Button.new()
		btn.text = spec[0]
		btn.custom_minimum_size = Vector2(36, 26)
		btn.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		Palette.style_wood_button(btn, Palette.FONT_SIZE)
		for mode: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var box := btn.get_theme_stylebox(mode).duplicate() as StyleBoxTexture
			if box != null:
				box.content_margin_left = 4
				box.content_margin_right = 4
				box.content_margin_top = 2
				box.content_margin_bottom = 3
				btn.add_theme_stylebox_override(mode, box)
		var delta: int = spec[1]
		btn.pressed.connect(func() -> void:
			if not gold.editable:
				return
			gold.value = gold.max_value if delta == -1 else clampf(gold.value + delta, 0, gold.max_value))
		row.add_child(btn)
		_quick_gold.append(btn)
	editor.add_child(row)
	inventory.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inventory.follow_focus = true
	inventory.resized.connect(_queue_reveal)
	inventory.size_flags_vertical = SIZE_EXPAND_FILL
	editor.add_child(inventory)
	var groups := VBoxContainer.new()
	groups.size_flags_horizontal = SIZE_EXPAND_FILL
	groups.add_theme_constant_override("separation", 8)
	inventory.add_child(groups)
	for group: Choices in [scrolls, equipment]:
		groups.add_child(group)
		group.selection_changed.connect(selection_changed.emit)
		group.preview.connect(preview.emit)


func set_player(player: Dictionary, role: String, mine: bool) -> void:
	var color := Palette.player_color(player, Palette.ROSTER_PLAYER_FALLBACK)
	_accent = color
	add_theme_stylebox_override("panel", Palette.inset_panel(12))
	queue_redraw()
	portrait.texture = Sprites.map_portrait(color, _right)
	player_name.text = "%s  ·  %s 席" % [player.name, player.id.trim_prefix("player")]
	player_name.tooltip_text = player_name.text
	player_name.add_theme_color_override("font_color", color.lightened(0.3))
	status.text = role
	status.add_theme_color_override("font_color", Palette.GOLD_BRIGHT if mine else Palette.HEALING)
	gold.accessibility_name = role + "的金币"


func clear_offer() -> void:
	_offer = {}
	quantities.text = ""
	selected_summary = ""
	quantities.tooltip_text = ""
	coins.text = ""
	for row in items.get_children():
		items.remove_child(row)
		row.queue_free()
	receipt.scroll_vertical = 0
	receipt.hide()
	_wallet.hide()
	changes.hide()
	health.hide()
	editor.hide()
	gold.value = 0
	scrolls.set_cards([])
	equipment.set_cards([])
	inventory.scroll_vertical = 0


func edit(player: Dictionary, initial: Dictionary) -> void:
	editor.show()
	_available.text = "金币  ·  持有 %d" % player.gold
	gold.max_value = player.gold
	gold.value = initial.get("gold", 0)
	scrolls.set_cards(player.scrolls.filter(func(card): return not card.get("temporary", false)))
	equipment.set_cards(player.equipment)
	scrolls.set_selection(initial.get("scrollIds", []))
	equipment.set_selection(initial.get("equipmentIds", []))
	_queue_reveal()


## 档案可以直接选中末页卷轴。容器排版后把未显示完整的选中项移到中间，
## 装备预览改变列表高度时优先保留正在操作的物品。
func _queue_reveal() -> void:
	if is_inside_tree() and not get_tree().process_frame.is_connected(_reveal_selection):
		get_tree().process_frame.connect(_reveal_selection, CONNECT_ONE_SHOT | CONNECT_DEFERRED)


func _reveal_selection() -> void:
	if not editor.is_visible_in_tree():
		return
	var target := get_viewport().gui_get_focus_owner()
	if target == null or not inventory.is_ancestor_of(target):
		target = null
		for group: Choices in [scrolls, equipment]:
			if not group.selected_ids.is_empty():
				target = group._buttons[group.selected_ids[0]]
				break
	if target != null:
		var rect := inventory.get_global_rect()
		var row := target.get_global_rect()
		if not rect.encloses(row):
			inventory.scroll_vertical += roundi(row.get_center().y - rect.get_center().y)


func lock(value: bool) -> void:
	gold.editable = not value
	for btn: Button in _quick_gold:
		btn.disabled = value
	for group: Choices in [scrolls, equipment]:
		for button: Button in group._buttons.values():
			button.disabled = value


func selection() -> Dictionary:
	return {"gold":int(gold.value), "scrollIds":scrolls.selected_ids, "equipmentIds":equipment.selected_ids}


func update_totals(player: Dictionary, offer: Dictionary, incoming: Dictionary) -> void:
	quantities.text = "卷轴 × %d    装备 × %d" % [offer.scrolls.size(), offer.equipment.size()]
	if editor.visible:
		var parts := PackedStringArray()
		if offer.gold > 0:
			parts.append("%d 金币" % offer.gold)
		parts.append_array(scrolls.selected_names())
		parts.append_array(equipment.selected_names())
		selected_summary = "、".join(parts)
		quantities.tooltip_text = selected_summary
	changes.show()
	_preview_exchange(player, offer, incoming)


func show_offer(player: Dictionary, offer: Dictionary, incoming: Dictionary) -> void:
	if _offer != offer:
		clear_offer()
		_offer = offer
		receipt.show()
		_wallet.visible = offer.gold > 0
		coins.text = "%d 金币" % offer.gold
		for card: Dictionary in offer.scrolls:
			var info := Catalog.scroll_info(card.kind)
			_add_card(info, "卷轴", Sprites.scroll_art(card.kind, info.category))
		for item: Dictionary in offer.equipment:
			var info := Catalog.equipped_info(item)
			_add_card(info, info.categoryName, Art.equipment_icon(item.kind))
		if items.get_child_count() == 0:
			if offer.gold > 0:
				_add_row("%d 金币" % offer.gold, "不含卷轴或装备", Art.icon("purse"), Palette.GOLD)
			else:
				_add_row("无需支付", "这一方只接收赠送的资源。", Sprites.scaled("bag", 24), Palette.HEALING)
	update_totals(player, offer, incoming)


func _add_card(info: Dictionary, category: String, texture: Texture2D) -> void:
	_add_row("%s  ·  %s" % [info.name, category], Modal.card_description(info),
		texture, Palette.RARITY_LINE.get(info.rarity, Palette.MUTED), info.rarity)


func _add_row(caption: String, effect: String, texture: Texture2D, tint: Color, grade := "") -> void:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.WOOD_GROUND.lerp(tint, 0.10), tint.darkened(0.32), 8))
	frame.focus_mode = FOCUS_ALL
	frame.accessibility_name = caption if grade.is_empty() else "%s · %s" % [caption, grade]
	if not grade.is_empty():
		frame.tooltip_text = frame.accessibility_name
	frame.accessibility_description = effect
	frame.draw.connect(func() -> void:
		if frame.has_focus(true):
			frame.draw_rect(Rect2(Vector2.ONE, frame.size - Vector2.ONE * 2), Palette.GOLD_BRIGHT, false, 2))
	items.add_child(frame)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	frame.add_child(row)
	var icon := Sprites.icon(texture)
	icon.custom_minimum_size = Vector2(64, 64)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	icon.texture_filter = TEXTURE_FILTER_NEAREST
	if texture.get_width() == 32:
		icon.stretch_mode = TextureRect.STRETCH_SCALE
	row.add_child(icon)
	var labels := VBoxContainer.new()
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	labels.size_flags_horizontal = SIZE_EXPAND_FILL
	labels.add_theme_constant_override("separation", 6)
	row.add_child(labels)
	var title := Label.new()
	title.text = caption
	title.add_theme_color_override("font_color", tint)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 8)
	heading.add_child(title)
	if not grade.is_empty():
		heading.add_child(RarityMark.new(grade))
	labels.add_child(heading)
	var description := Label.new()
	description.text = effect
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	labels.add_child(description)


## 预览按装备实例移除，保留同名的另一件。属性计算与实战共用，包含赐福和限时惩罚。
func _preview_exchange(player: Dictionary, outgoing: Dictionary, incoming: Dictionary) -> void:
	var rules := RulesData.load_rules()
	var after := player
	if not outgoing.equipment.is_empty() or not incoming.equipment.is_empty():
		after = player.duplicate(true)
		var scratch := {"nextEventId": 1, "lastEvents": []}
		Trading.exchange_gear(scratch, after, outgoing.equipment, incoming.equipment, rules)
	health.visible = after.hp != player.hp or after.maxHp != player.maxHp
	if health.visible:
		health.text = "生命  %d/%d → %d/%d" % [player.hp, player.maxHp, after.hp, after.maxHp]
		health.add_theme_color_override("font_color", Palette.DANGER if after.maxHp < player.maxHp else Palette.HEALING)
	_delta(balance, "金币", player.gold, int(player.gold) - int(outgoing.gold) + int(incoming.gold))
	_delta(attack, "攻击", Selectors.combat_stat(player, "attack", rules), Selectors.combat_stat(after, "attack", rules))
	_delta(defense, "防御", Selectors.combat_stat(player, "defense", rules), Selectors.combat_stat(after, "defense", rules))


func _delta(label: Label, stat: String, before: int, after: int) -> void:
	label.text = "%d → %d" % [before, after]
	label.accessibility_name = stat + " " + label.text
	label.tooltip_text = label.accessibility_name
	label.add_theme_color_override("font_color", Palette.TEXT if before == after else (Palette.HEALING if after > before else Palette.DANGER))
