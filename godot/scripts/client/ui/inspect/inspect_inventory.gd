extends VBoxContainer

signal selected(instance_id: String)

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const ShopArt = preload("res://scripts/client/ui/art/shop_art.gd")
const Scroll = preload("res://scripts/client/ui/common/scroll_card.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const MapUse = preload("res://scripts/client/ui/board/map_scroll_use.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const PAGE_SIZE := 6
const SLOTS := ["weapon", "armor", "shoes", "accessory", "accessory"]
const CATEGORIES := {"weapon":"武器", "armor":"防具", "shoes":"鞋履", "accessory":"饰品"}

var gear_buttons: Dictionary[String, Button] = {}
var scroll_buttons: Dictionary[String, Scroll] = {}
var back_face := Scroll.new()
var hand_hint := Label.new()
var page := 0
var _order: Array[String] = []


## 固定槽位始终占同一格。按钮负责键盘、焦点和读屏，图标与商栈共用。
class Slot extends Button:
	var instance_id := ""
	var category: String
	var art: Texture2D
	var info := {}

	func _init(kind: String) -> void:
		category = kind
		toggle_mode = true
		size_flags_horizontal = SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(0, 68)
		for style in ["disabled", "hover", "pressed", "hover_pressed", "normal"]:
			add_theme_stylebox_override(style, StyleBoxEmpty.new())

	func bind_item(item: Dictionary, chosen: bool) -> void:
		instance_id = item.get("instanceId", "")
		disabled = instance_id.is_empty()
		focus_mode = FOCUS_NONE if disabled else FOCUS_ALL
		mouse_default_cursor_shape = CURSOR_ARROW if disabled else CURSOR_POINTING_HAND
		set_pressed_no_signal(chosen and not disabled)
		info = {} if disabled else Catalog.equipped_info(item)
		art = null if disabled else ShopArt.icon(item.kind)
		if art == null:
			art = Sprites.equipment_icon(category)
		accessibility_name = CATEGORIES[category] + " · " + ("空槽" if disabled else info.name + " · " + info.rarity)
		tooltip_text = "" if disabled else Catalog.detail_text(info)
		queue_redraw()

	func _draw() -> void:
		var edge: Color = Palette.RARITY_LINE.get(info.get("rarity", ""), Palette.MUTED)
		var ground: Color = Palette.RARITY_GROUND.get(info.get("rarity", ""), Palette.FIELD_BG)
		var fill := Palette.PANEL.lerp(ground, 0.16)
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, fill.lightened(0.10) if not disabled and is_hovered() else fill)
		draw_texture(art, ((size - art.get_size()) * 0.5 - Vector2(0, 4)).floor(), Color(1, 1, 1, 0.23) if disabled else Color.WHITE)
		draw_string(Palette.FONT, Vector2(5, 15), CATEGORIES[category], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Palette.MUTED)
		if disabled:
			draw_rect(rect.grow(-1), Palette.PANEL_RAISED, false, 2)
		else:
			draw_string(Palette.FONT, Vector2(0, 15), info.rarity, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 5, 12, edge)
			draw_rect(Rect2(0, size.y - 2, size.x, 2), edge)
			if info.get("forged", false):
				draw_texture(Sprites.FORGED, Vector2(size.x - 18, 33))
		draw_string(Palette.FONT, Vector2(0, size.y - 7), info.get("name", "未装备"), HORIZONTAL_ALIGNMENT_CENTER,
			size.x, 12, Palette.MUTED if disabled else Palette.TEXT)
		if button_pressed or has_focus():
			draw_rect(rect.grow(-1), Palette.GOLD_BRIGHT, false, 2)


func _ready() -> void:
	for category: String in SLOTS:
		var slot := Slot.new(category)
		slot.pressed.connect(func() -> void: selected.emit(slot.instance_id))
		%Equipment.add_child(slot)
	%Hand.add_child(back_face)
	back_face.show_card({}, false)
	back_face.disabled = true
	back_face.focus_mode = Control.FOCUS_NONE
	back_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	%Hand.add_child(hand_hint)
	hand_hint.theme_type_variation = &"SubtleLabel"
	%Prev.pressed.connect(_turn.bind(-1))
	%Next.pressed.connect(_turn.bind(1))
	for arrow: Button in [%Prev, %Next]:
		Palette.style_map_button(arrow, Palette.GOLD_BRIGHT)
		arrow.accessibility_name = "上一页卷轴" if arrow == %Prev else "下一页卷轴"
	%Available.add_theme_color_override("font_color", Palette.HEALING)
	%Available.text = "━  地图可用"


func _show_gear(player: Dictionary, pending: Array, selected_id: String) -> Dictionary:
	var equipped := {}
	var selection := {}
	gear_buttons.clear()
	for item: Dictionary in player.equipment:
		if not Visual.is_revealed(item.instanceId, pending):
			continue
		var category: String = Catalog.equipment_info(item.kind).category
		var index := SLOTS.find(category)
		if category == "accessory" and equipped.has(index):
			index += 1
		equipped[index] = item
	for i in SLOTS.size():
		var slot: Slot = %Equipment.get_child(i)
		var item: Dictionary = equipped.get(i, {})
		var id: String = item.get("instanceId", "")
		slot.bind_item(item, id == selected_id)
		if not id.is_empty():
			gear_buttons[id] = slot
			if id == selected_id:
				selection = {"info": slot.info, "scroll": false}
	%EquipmentHeading.text = "装备     %d / %d" % [gear_buttons.size(), SLOTS.size()]
	return selection


## 对手分支只计数，绝不读取隐藏牌的种类、可用性或说明。
func show_items(state: Dictionary, player_id: String, viewer: String, pending: Array, selected_id: String, playing: bool) -> Dictionary:
	var player: Dictionary = state.players[player_id]
	var mine := player_id == viewer
	var selection := _show_gear(player, pending, selected_id)
	var count := 0
	var temporary := 0
	_order.clear()
	for card: Dictionary in player.scrolls:
		var id: String = card.instanceId
		if not Visual.is_revealed(id, pending):
			continue
		count += 1
		if not mine or card.get("hidden", false):
			continue
		temporary += int(card.get("temporary", false))
		var info := Catalog.scroll_info(card.kind)
		if not scroll_buttons.has(id):
			var face := Scroll.new()
			face.toggle_mode = true
			face.lift_face = false
			face.pressed.connect(selected.emit.bind(id))
			var marker := ColorRect.new()
			marker.name = "Usable"
			marker.color = Palette.HEALING
			marker.mouse_filter = MOUSE_FILTER_IGNORE
			marker.position = Vector2(1, Scroll.CARD_SIZE.y + 4)
			marker.size = Vector2(Scroll.CARD_SIZE.x - 2, 2)
			face.add_child(marker)
			%Hand.add_child(face)
			scroll_buttons[id] = face
		var button := scroll_buttons[id]
		var reason := MapUse.disabled_reason(state, viewer, id, info, playing)
		var usable := reason.is_empty()
		var marker := button.get_node("Usable") as ColorRect
		if button.get_meta(&"kind", "") != card.kind:
			button.show_card(info, true, card.kind)
			button.set_meta(&"kind", card.kind)
		marker.visible = usable
		button.face.modulate = Color.WHITE if usable or id == selected_id else Palette.CARD_UNUSABLE_TINT
		button.tooltip_text = "%s · %s · %s · %s" % [info.name, info.rarity, info.categoryName, "地图可用" if usable else reason]
		button.accessibility_name = button.tooltip_text
		button.tooltip_text += "\n" + Catalog.detail_text(info)
		button.set_chosen(id == selected_id)
		if id == selected_id:
			selection = {"info": info, "scroll": true}
			page = _order.size() / PAGE_SIZE
		_order.append(id)
	_sync_order()
	var limit := int(Rules.load_rules().limits.scrollHand)
	%ScrollHeading.text = "卷轴手牌    %d / %d" % [count - temporary, limit] if mine else "卷轴手牌    %d 张暗牌" % count
	if temporary > 0:
		%ScrollHeading.text += "  ·  临时 %d" % temporary
	if mine and count - temporary >= limit - 2:
		%ScrollHeading.add_theme_color_override("font_color", Palette.hand_color(count - temporary, limit))
	else:
		%ScrollHeading.remove_theme_color_override("font_color")
	back_face.visible = count > _order.size()
	hand_hint.visible = back_face.visible or count == 0
	hand_hint.text = "牌背朝上 · 仅持有者可见" if back_face.visible else "暂无卷轴"
	%Available.visible = mine and not _order.is_empty() and state.get("activePlayerId") == viewer \
		and state.phase.kind in ["awaitingRoll", "turnComplete"] and not playing
	_render_page()
	return selection


func _sync_order() -> void:
	for id: String in scroll_buttons.keys():
		if id not in _order:
			var button := scroll_buttons[id]
			%Hand.remove_child(button)
			button.queue_free()
			scroll_buttons.erase(id)
	for i in _order.size():
		var button := scroll_buttons[_order[i]]
		if button.get_index() != i:
			%Hand.move_child(button, i)


func _render_page() -> void:
	var pages := maxi(1, ceili(float(_order.size()) / PAGE_SIZE))
	page = clampi(page, 0, pages - 1)
	for i in _order.size():
		scroll_buttons[_order[i]].visible = i / PAGE_SIZE == page
	for node: Control in [%Prev, %Pages, %Next]:
		node.visible = pages > 1
	%Prev.disabled = page == 0
	%Next.disabled = page == pages - 1
	%Pages.text = "%d / %d" % [page + 1, pages]


func _turn(step: int) -> void:
	var old := page
	page += step
	_render_page()
	if page == old:
		return
	# 切页后不保留看不见的确认目标。
	for id in _order:
		if scroll_buttons[id].button_pressed:
			selected.emit(id)
			break
	if %Prev.has_focus() or %Next.has_focus():
		scroll_buttons[_order[page * PAGE_SIZE]].grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not %Pages.visible or not event is InputEventKey or not event.pressed:
		return
	if event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		_turn(1 if event.keycode == KEY_PAGEDOWN else -1)
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and %Cards.get_global_rect().has_point(get_global_mouse_position()):
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_turn(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			accept_event()


func clear_items() -> void:
	page = 0
	_order.clear()
	_sync_order()
	gear_buttons.clear()
	for slot: Slot in %Equipment.get_children():
		slot.bind_item({}, false)


static func category_label(info: Dictionary) -> String:
	return CATEGORIES.get(info.get("category", ""), info.categoryName)
