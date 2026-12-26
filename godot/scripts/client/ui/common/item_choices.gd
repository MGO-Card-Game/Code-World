extends VBoxContainer

## 交易可多选；缴械由外层统一管理单选。
const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")

signal picked(id: String)
signal selection_changed
signal preview(button: Button)

var selected_ids: Array[String] = []
var _buttons: Dictionary[String, Button] = {}
var _empty := Label.new()
var _grid := GridContainer.new()
var _scrolls: bool
var _single: bool


func _init(caption: String, single := false) -> void:
	_single = single
	_scrolls = caption == "卷轴"
	var heading := Label.new()
	heading.text = caption
	heading.visible = not single
	heading.add_theme_color_override("font_color", Palette.MUTED)
	add_child(heading)
	_empty.text = "没有可报价的" + caption
	add_child(_empty)
	_grid.columns = 3 if _single else 2
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	add_child(_grid)


func set_cards(cards: Array) -> void:
	var ids := {}
	for item: Dictionary in cards:
		if item.get("hidden", false):
			continue
		var id: String = item.instanceId
		if id not in _buttons:
			var button := _make_button(item)
			button.pressed.connect(_toggle.bind(id))
			_grid.add_child(button)
			_buttons[id] = button
		var button := _buttons[id]
		if button.get_index() != ids.size():
			_grid.move_child(button, ids.size())
		ids[id] = true
	for id: String in _buttons.keys():
		if id not in ids:
			var old := _buttons[id]
			_grid.remove_child(old)
			old.queue_free()
			_buttons.erase(id)
			selected_ids.erase(id)
	_empty.visible = ids.is_empty()
	_grid.visible = not ids.is_empty()


## 还价时载入上一版选择，同名物品仍按实例区分。
func set_selection(ids: Array) -> void:
	selected_ids.clear()
	for id: String in ids:
		if _buttons.has(id) and id not in selected_ids:
			selected_ids.append(id)
	for id: String in _buttons:
		_buttons[id].set_pressed_no_signal(id in selected_ids)


func selected_names() -> PackedStringArray:
	var names := PackedStringArray()
	for id: String in selected_ids:
		names.append(_buttons[id].accessibility_name)
	return names


func _make_button(item: Dictionary) -> Button:
	var kind: String = item.kind
	var info := Catalog.held_scroll_info(item) if _scrolls else Catalog.equipped_info(item)
	var tint: Color = Palette.RARITY_LINE[info.rarity]
	var button := Button.new()
	button.toggle_mode = true
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.clip_text = true
	button.custom_minimum_size.y = 48
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.text = "%s\n%s" % [info.name, info.categoryName]
	button.draw.connect(RarityMark.draw_top.bind(button, info.rarity, true))
	if info.get("forged", false):
		button.text += " · 已锻造"
	button.accessibility_name = info.name
	button.accessibility_description = "%s · %s" % [info.rarity, Modal.card_description(info)]
	button.tooltip_text = Modal.item_tooltip(info)
	button.icon = Sprites.scroll_thumbnail(kind) if _scrolls else Art.equipment_icon(kind)
	button.add_theme_constant_override("h_separation", 8)
	var base := Palette.WOOD_GROUND.lerp(tint, 0.10)
	button.add_theme_stylebox_override("normal", Palette.pixel_box(base, tint.darkened(0.3), 7))
	button.add_theme_stylebox_override("hover", Palette.pixel_box(base.lightened(0.10), tint, 7))
	var chosen := Palette.pixel_box(Palette.WOOD, Palette.GOLD_BRIGHT, 7)
	for mode: String in ["pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(mode, chosen)
		button.add_theme_color_override("font_" + mode + "_color", Palette.GOLD_BRIGHT)
	button.add_theme_color_override("font_color", tint)
	button.mouse_entered.connect(preview.emit.bind(button))
	button.focus_entered.connect(preview.emit.bind(button))
	button.mouse_exited.connect(preview.emit.bind(null))
	button.focus_exited.connect(preview.emit.bind(null))
	button.draw.connect(_draw_check.bind(button))
	return button


func _draw_check(button: Button) -> void:
	if not button.button_pressed:
		return
	var at := Vector2(button.size.x - 18, 4)
	button.draw_rect(Rect2(at - Vector2.ONE, Vector2(16, 14)), Palette.INK)
	button.draw_rect(Rect2(at, Vector2(14, 12)), Palette.GOLD_BRIGHT)
	for dot: Vector2 in [Vector2(2, 5), Vector2(4, 7), Vector2(6, 5), Vector2(8, 3), Vector2(10, 1)]:
		button.draw_rect(Rect2(at + dot, Vector2(2, 3)), Palette.INK)


func mark_only(id: String, locked: bool) -> void:
	for key: String in _buttons:
		_buttons[key].disabled = locked
		_buttons[key].set_pressed_no_signal(key == id)


func _toggle(id: String) -> void:
	if not _buttons.has(id) or _buttons[id].disabled or not _buttons[id].is_visible_in_tree():
		return
	if _single:
		picked.emit(id)
		return
	if id in selected_ids:
		selected_ids.erase(id)
	else:
		selected_ids.append(id)
	_buttons[id].set_pressed_no_signal(id in selected_ids)
	selection_changed.emit()
