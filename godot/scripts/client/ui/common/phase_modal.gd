extends PanelContainer

signal action_requested(action: Dictionary)
signal minimize_requested

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")

var emblem := Sprites.icon()
var kicker := Label.new()
var title := Label.new()
var minimize := Button.new()
var phase_key: Array = []
var column := VBoxContainer.new()
var header := HBoxContainer.new()
var divider := Control.new()
var body_scroll := ScrollContainer.new()
var body := VBoxContainer.new()


## A key identifies one action (including its arguments) across RoomView updates.
class ActionList extends GridContainer:
	signal chosen(action: Dictionary)
	var buttons: Dictionary[String, Button] = {}
	var locked := false
	## 自定义热区仍走相同的动作绑定、锁定和焦点处理。
	var button_factory := Callable()

	func set_action(key: String, label: String, action: Dictionary, unavailable := false, art: Texture2D = null,
			center_icon := false) -> void:
		if key not in buttons:
			var button: Button
			if button_factory.is_valid():
				button = button_factory.call()
			else:
				button = Palette.CenteredIconButton.new() if center_icon else Button.new()
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.add_theme_constant_override("h_separation", 8)
			button.pressed.connect(_submit.bind(button, action))
			add_child(button)
			buttons[key] = button
		buttons[key].text = label
		buttons[key].disabled = locked or unavailable
		# 换席或相同货位的卷轴变成暗牌时也要清掉旧图。
		buttons[key].icon = art
		buttons[key].alignment = HORIZONTAL_ALIGNMENT_LEFT if art != null and not center_icon else HORIZONTAL_ALIGNMENT_CENTER

	func keep_order(keys: Array) -> void:
		for key: String in buttons.keys():
			if key not in keys:
				var button := buttons[key]
				remove_child(button)
				button.queue_free()
				buttons.erase(key)
		for index in keys.size():
			var button := buttons[keys[index]]
			if button.get_index() != index:
				move_child(button, index)

	func _submit(button: Button, action: Dictionary) -> void:
		if button.is_visible_in_tree() and not button.disabled:
			chosen.emit(action)


func _init() -> void:
	var style := Palette.panel_style(Palette.BORDER_WARM)
	for edge in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(edge, 16)
	add_theme_stylebox_override("panel", style)
	column.add_theme_constant_override("separation", 7)
	add_child(column)
	column.add_child(header)
	header.add_theme_constant_override("separation", 8)
	header.add_child(emblem)
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kicker.add_theme_color_override("font_color", Palette.GOLD)
	header.add_child(kicker)
	minimize.text = "暂时隐藏"
	Palette.style_ghost_button(minimize)
	minimize.hide()
	minimize.pressed.connect(minimize_requested.emit)
	header.add_child(minimize)
	title.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Palette.apply_text_shadow(title, 2)
	column.add_child(title)
	divider.custom_minimum_size = Vector2(0, 8)
	divider.mouse_filter = MOUSE_FILTER_IGNORE
	divider.size_flags_horizontal = SIZE_EXPAND_FILL
	divider.draw.connect(func() -> void: Palette.draw_pixel_divider(divider, 0, 0, divider.size.x, true))
	column.add_child(divider)
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.follow_focus = true
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body_scroll)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 7)
	body_scroll.add_child(body)


func set_minimizable(allowed: bool) -> void:
	minimize.visible = allowed


## 仅在已经聚焦同组选项时跟随鼠标，禁用项只能预览，不能让回车提交前一个选项。
static func follow_hover(button: Button, group: Dictionary) -> bool:
	var focus := button.get_viewport().gui_get_focus_owner()
	if focus == null or focus == button or not group.values().has(focus):
		return false
	if button.disabled or button.get_focus_mode_with_override() == Control.FOCUS_NONE:
		focus.release_focus()
		return false
	button.grab_focus()
	return button.has_focus()


static func card_description(info: Dictionary) -> String:
	return info.get("description", "")


## 菱钻代替卡框上的字母后，悬停和键盘详情仍写出实际稀有度。
static func item_tooltip(info: Dictionary) -> String:
	var detail := Catalog.detail_text(info)
	if info.get("rarity", "").is_empty():
		return detail
	return "%s · %s\n%s" % [info.name, info.rarity, detail]


## 自动换行时保留完整的【关键词】，独立效果仍按卡面分行。
static func wrapped_description(info: Dictionary) -> String:
	var text := card_description(info)
	for key: String in info.get("keywords", []):
		var keyword := Catalog.keyword_info(key)
		for form: String in keyword.get("forms", [keyword.label]):
			var term := "【%s】" % form
			text = text.replace(term, "\u2060".join(term.split("")))
	return text


## 炉台和回收页共用紧凑排版。原效果独占首段，每条加工附注整体换行。
static func equipment_summary(kind: String, info: Dictionary) -> String:
	var base := Catalog.equipment_info(kind)
	var text := wrapped_description(base).replace("\n", "  ")
	var notes: PackedStringArray = info.description.trim_prefix(base.description).split("\n", false)
	if notes.is_empty():
		return text
	for i in notes.size():
		notes[i] = "\u2060".join(notes[i].split(""))
	return text + "\n" + "    ".join(notes)
