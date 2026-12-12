extends "res://scripts/ui/phase_modal.gd"

## 领奖和取舍共用透明背景、居中的物品区及固定操作区。一般决策仍用原面板。
const LootCards = preload("res://scripts/ui/pve_loot_cards.gd")

var details := Label.new()
var waiting := Label.new()
var options := ActionList.new()
var loot := LootCards.new()
var _reward_footer := VBoxContainer.new()
var _tools_inset := Control.new()
var _reward_layout := false
@onready var _decision_frame := get_theme_stylebox("panel")
@onready var _inset := Vector2(anchor_left, anchor_top)


func _ready() -> void:
	body.add_child(loot)
	loot.hide()
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_theme_constant_override("line_spacing", 6)
	body.add_child(details)
	waiting.add_theme_color_override("font_color", Palette.MUTED)
	waiting.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(waiting)
	body.add_child(options)
	column.add_child(_reward_footer)
	_reward_footer.hide()
	_tools_inset.custom_minimum_size.x = 92
	_tools_inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tools_inset.hide()
	header.add_child(_tools_inset)
	options.chosen.connect(action_requested.emit)
	kicker.draw.connect(_draw_accents)


func showing_rewards() -> bool:
	return visible and _reward_layout


func _unhandled_key_input(event: InputEvent) -> void:
	if not showing_rewards() or not is_visible_in_tree() or not body_scroll.get_v_scroll_bar().visible:
		return
	if event is InputEventKey and event.pressed and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		var delta := maxi(1, int(body_scroll.size.y) - 24)
		body_scroll.scroll_vertical += delta if event.keycode == KEY_PAGEDOWN else -delta
		get_viewport().set_input_as_handled()


func _set_phase_key(key: Array) -> void:
	if phase_key == key:
		return
	loot.clear()
	options.keep_order([])
	phase_key = key
	body_scroll.scroll_vertical = 0
	kicker.text = ""
	title.text = ""
	details.text = ""
	details.visible = not _reward_layout
	waiting.text = ""


func _set_reward_layout(active: bool) -> void:
	if active == _reward_layout:
		return
	_reward_layout = active
	divider.visible = not active
	emblem.visible = not active
	_tools_inset.visible = active
	_reward_footer.visible = active
	add_theme_stylebox_override("panel", StyleBoxEmpty.new() if active else _decision_frame)
	if active:
		# 最小画布下为两倍卡面和说明留出空间，大画布上保持标题和按钮靠近物品。
		set_anchor_and_offset(SIDE_LEFT, 0.065, 0)
		set_anchor_and_offset(SIDE_RIGHT, 0.935, 0)
		set_anchor_and_offset(SIDE_TOP, 0.36, -166)
		set_anchor_and_offset(SIDE_BOTTOM, 0.64, 166)
	else:
		_set_inset(_inset)
	header.alignment = BoxContainer.ALIGNMENT_END if active else BoxContainer.ALIGNMENT_BEGIN
	header.custom_minimum_size.y = 30 if active else 0
	var heading_parent: BoxContainer = column if active else header
	kicker.reparent(heading_parent, false)
	heading_parent.move_child(kicker, 1)
	var alignment := HORIZONTAL_ALIGNMENT_CENTER if active else HORIZONTAL_ALIGNMENT_LEFT
	kicker.horizontal_alignment = alignment
	kicker.add_theme_font_size_override("font_size", 48 if active else Palette.FONT_SIZE)
	if active:
		Palette.apply_text_shadow(kicker, 3)
		kicker.add_theme_color_override("font_shadow_color", Palette.WOOD)
	else:
		kicker.remove_theme_color_override("font_shadow_color")
		for setting in ["shadow_outline_size", "shadow_offset_x", "shadow_offset_y"]:
			kicker.remove_theme_constant_override(setting)
	title.horizontal_alignment = alignment
	title.add_theme_font_size_override("font_size", Palette.FONT_SIZE if active else Palette.FONT_SIZE_TITLE)
	var footer := _reward_footer if active else body
	waiting.reparent(footer, false)
	options.reparent(footer, false)
	waiting.horizontal_alignment = alignment
	waiting.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	waiting.custom_minimum_size.y = 40 if active else 0
	options.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if active else Control.SIZE_FILL
	body.alignment = BoxContainer.ALIGNMENT_CENTER if active else BoxContainer.ALIGNMENT_BEGIN
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL if active else Control.SIZE_FILL
	details.horizontal_alignment = alignment
	details.visible = not active
	if not active:
		loot.clear()


func _set_inset(inset: Vector2) -> void:
	set_anchor_and_offset(SIDE_LEFT, inset.x, 0)
	set_anchor_and_offset(SIDE_RIGHT, 1.0 - inset.x, 0)
	set_anchor_and_offset(SIDE_TOP, inset.y, 0)
	set_anchor_and_offset(SIDE_BOTTOM, 1.0 - inset.y, 0)


func _claim(action_type: String, label := "收下奖励", key := "acknowledge") -> void:
	var first := not options.buttons.has(key)
	options.set_action(key, label, {"type": action_type})
	var button := options.buttons[key]
	button.custom_minimum_size.x = maxf(154, Palette.FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, Palette.FONT_SIZE_TITLE).x + 40)
	if first:
		Palette.style_primary_button(button)


func _draw_accents() -> void:
	if not _reward_layout:
		return
	var center := (kicker.size * 0.5).round()
	var half := ceilf(Palette.FONT.get_string_size(kicker.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x * 0.5)
	for side: int in [-1, 1]:
		var p := center + Vector2(side * (half + 20), 0)
		for y in range(-2, 3):
			var width := 5 - 2 * absi(y)
			kicker.draw_rect(Rect2(p + Vector2(-width, y * 2), Vector2(width * 2, 2)), Palette.GOLD_BRIGHT)
		for i in 8:
			var x := p.x + side * (12 + 8 * i)
			kicker.draw_rect(Rect2(Vector2(x if side > 0 else x - 8, p.y), Vector2(8, 2)), Color(Palette.GOLD, 0.68 - 0.08 * i))
