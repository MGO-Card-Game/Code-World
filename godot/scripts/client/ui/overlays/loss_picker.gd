extends VBoxContainer

## 代价和弃牌均先在本地单选。只有明确确认后才向房主发送原有动作。
signal confirmed(action: Dictionary)

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Choices = preload("res://scripts/client/ui/common/item_choices.gd")
const Preview = preload("res://scripts/client/ui/overlays/equipment_preview.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")

var gold := Button.new()
var life := Button.new()
var list := ScrollContainer.new()
var scrolls := Choices.new("卷轴", true)
var equipment := Choices.new("装备", true)
var description := Label.new()
var confirm := Button.new()
var _payments := HBoxContainer.new()
var _tabs := HBoxContainer.new()
var cards_tab := Button.new()
var gear_tab := Button.new()
var _gear_page := false
var _offers := {}
var _selected := ""
var _locked := false
var _discard := false
var _hovered: Button


func _init() -> void:
	hide()
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 7)
	add_child(_payments)
	for button: Button in [gold, life]:
		_payments.add_child(button)
		Palette.style_tab_button(button)
		button.custom_minimum_size.y = 46
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	gold.icon = Art.icon("purse")
	life.icon = Sprites.scaled("heart", 24)
	gold.pressed.connect(_select.bind("gold"))
	life.pressed.connect(_select.bind("hp"))
	add_child(_tabs)
	for tab: Button in [cards_tab, gear_tab]:
		_tabs.add_child(tab)
		Palette.style_tab_button(tab)
		tab.custom_minimum_size = Vector2(128, 26)
		tab.pressed.connect(_page.bind(tab == gear_tab))
	list.follow_focus = true
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_vertical = SIZE_EXPAND_FILL
	list.get_v_scroll_bar().value_changed.connect(_scrolled, CONNECT_DEFERRED)
	add_child(list)
	var groups := VBoxContainer.new()
	groups.size_flags_horizontal = SIZE_EXPAND_FILL
	groups.add_theme_constant_override("separation", 8)
	list.add_child(groups)
	for group: Choices in [scrolls, equipment]:
		groups.add_child(group)
		group.picked.connect(_select)
		group.preview.connect(_preview)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	description.custom_minimum_size.y = 58
	var note_box := Palette.parchment_panel(8)
	note_box.content_margin_top = 6
	note_box.content_margin_bottom = 6
	description.add_theme_stylebox_override("normal", note_box)
	description.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	add_child(description)
	Palette.style_primary_button(confirm, 12)
	confirm.custom_minimum_size = Vector2(224, 36)
	confirm.size_flags_horizontal = SIZE_SHRINK_CENTER
	confirm.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	add_child(confirm)
	confirm.pressed.connect(_confirm)


func clear() -> void:
	hide()
	_selected = ""
	_gear_page = false
	_hovered = null
	_offers.clear()
	for group: Choices in [scrolls, equipment]:
		group.set_cards([])
	list.scroll_vertical = 0
	description.text = ""
	confirm.text = ""
	confirm.disabled = true


func present(player: Dictionary, amounts: Dictionary, choice: Dictionary, locked: bool) -> void:
	show()
	_discard = choice.has("candidateIds")
	_locked = locked
	_offers.clear()
	var cards: Array = player.scrolls.filter(func(item: Dictionary) -> bool:
		return not item.get("hidden", false) and (not _discard or item.instanceId in choice.candidateIds))
	var gear: Array = [] if _discard else player.equipment
	scrolls.set_cards(cards)
	equipment.set_cards(gear)
	_tabs.visible = not _discard and not (cards.is_empty() and gear.is_empty())
	cards_tab.text = "卷轴  ·  %d" % cards.size()
	gear_tab.text = "装备  ·  %d" % gear.size()
	cards_tab.disabled = cards.is_empty()
	gear_tab.disabled = gear.is_empty()
	_page(not gear.is_empty() and (_gear_page or cards.is_empty()))
	for item: Dictionary in cards + gear:
		var is_gear := equipment._buttons.has(item.instanceId)
		var button: Button = (equipment if is_gear else scrolls)._buttons[item.instanceId]
		var action := {"type":"chooseScrollDiscard", "instanceId":item.instanceId} if _discard else {
			"type":"choosePvpPenalty", "choice":"resource", "instanceId":item.instanceId,
			"resourceType":"equipment" if is_gear else "scroll"}
		_offers[item.instanceId] = {"name": button.accessibility_name, "action": action,
			"description": button.accessibility_description, "delta": Preview.describe(player, item) if is_gear else ""}
	var cost := int(amounts.get("gold", 0))
	var hp := int(amounts.get("hp", 0))
	gold.visible = cost > 0
	life.visible = hp > 0
	_payments.visible = gold.visible or life.visible
	if gold.visible:
		var rate: int = Rules.load_rules().economy.pvpTransferPercent
		_payment(gold, "gold", "支付 %d 金币（%d%%）" % [cost, rate], "金币 %d → %d" % [player.gold, player.gold - cost])
	if life.visible:
		_payment(life, "hp", "转移 %d 点生命" % hp, "生命 %d → %d" % [player.hp, player.hp - hp])
	if not _offers.has(_selected):
		_selected = ""
	_sync()


func _page(gear: bool) -> void:
	if _gear_page != gear:
		list.scroll_vertical = 0
		_preview(null)
	_gear_page = gear
	cards_tab.set_pressed_no_signal(not gear)
	gear_tab.set_pressed_no_signal(gear)
	scrolls.visible = not gear and not cards_tab.disabled
	equipment.visible = gear


func _payment(button: Button, key: String, caption: String, delta: String) -> void:
	button.text = caption + "\n" + delta
	_offers[key] = {"name": caption, "description": delta, "delta": "",
		"action": {"type":"choosePvpPenalty", "choice":key}}


func _select(id: String) -> void:
	if _locked or not _offers.has(id) or not is_visible_in_tree():
		return
	_selected = "" if id == _selected else id
	_sync()


func _sync() -> void:
	gold.disabled = _locked
	life.disabled = _locked
	gold.set_pressed_no_signal(_selected == "gold")
	life.set_pressed_no_signal(_selected == "hp")
	scrolls.mark_only(_selected, _locked)
	equipment.mark_only(_selected, _locked)
	confirm.disabled = _locked or _selected.is_empty()
	confirm.text = "确认弃牌" if _discard else "确认交付"
	if not _selected.is_empty():
		confirm.text += "    ·    " + str(_offers[_selected].name)
	_preview(null)


func _scrolled(_value: float) -> void:
	if not is_visible_in_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and list.is_ancestor_of(focus) and not list.get_global_rect().intersects(focus.get_global_rect()):
		focus.release_focus()
	if is_instance_valid(_hovered) and not list.get_global_rect().intersects(_hovered.get_global_rect()):
		_preview(null)


func _preview(button: Button) -> void:
	_hovered = button
	var key := _selected
	if button != null:
		key = equipment._buttons.find_key(button) if equipment.is_ancestor_of(button) else scrolls._buttons.find_key(button)
	if not _offers.has(key):
		description.text = "选择一张卷轴，确认后弃掉。" if _discard else "任选一种代价。交付的卷轴全桌可见。选择装备可预览交出后的属性。"
		description.add_theme_color_override("font_color", Palette.PARCHMENT_MUTED)
		return
	var offer: Dictionary = _offers[key]
	description.add_theme_color_override("font_color", Palette.PARCHMENT_INK)
	description.text = "%s    ·    %s" % [offer.name, offer.description]
	if not offer.delta.is_empty():
		description.text += "\n交出后    " + str(offer.delta)


func _confirm() -> void:
	if confirm.is_visible_in_tree() and not confirm.disabled and _offers.has(_selected):
		confirmed.emit(_offers[_selected].action.duplicate())
