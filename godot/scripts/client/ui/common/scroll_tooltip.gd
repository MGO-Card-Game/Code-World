extends Control

## 一组手牌共用一对浮窗。浮窗挂在裁切区外，永远不参与卡牌命中与键盘导航。
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const DELAY := 0.15
const SWITCH_MS := 100
const GAP := 6
const PAD := 10
const TITLE_SIZE := 18
const HEADER := TITLE_SIZE + 17
const WIDTH := 240
const RULE_WIDTH := 214

var avoid: Array[Control] = []
var source: Button
var body := RichTextLabel.new()
var rules := RichTextLabel.new()
var primary := Rect2()
var secondary := Rect2()
var blocked := false:
	set(value):
		blocked = value
		if value and source != null:
			clear()

var _reward: bool
var compact_hand := false
var _data: Dictionary[Button, Dictionary] = {}
static var _numbers := RegEx.create_from_string(r"[+−]?\d+(?:%|D\d+)?")
var _delay := 0.0
var _last_close := -SWITCH_MS - 1
var _keyboard := false
var _shift := false
var _anchor := Rect2()
var _screen := Vector2.ZERO
var _frame := Palette.tooltip_panel(PAD)
var _rule_frame := Palette.inset_panel(PAD)


func _init(reward := false) -> void:
	_reward = reward
	mouse_filter = MOUSE_FILTER_IGNORE
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	z_index = 12
	hide()
	for label: RichTextLabel in [body, rules]:
		configure_text(label)
		add_child(label)


static func configure_text(label: RichTextLabel) -> void:
	label.bbcode_enabled = true
	label.scroll_active = false
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.focus_mode = FOCUS_NONE
	label.add_theme_font_override("normal_font", Palette.FONT)
	label.add_theme_font_size_override("normal_font_size", Palette.FONT_SIZE)
	label.add_theme_color_override("default_color", Palette.TEXT)
	label.add_theme_constant_override("line_separation", 1)
	label.add_theme_constant_override("paragraph_separation", 1)


func _ready() -> void:
	set_process(false)
	get_window().focus_exited.connect(_window_blur)


func _window_blur() -> void:
	_shift = false
	clear()


func bind(card: Button, info: Dictionary, note := "", warning := false) -> void:
	if not _data.has(card):
		card.mouse_entered.connect(_begin.bind(card, true))
		card.focus_entered.connect(_begin.bind(card, false))
		card.mouse_exited.connect(_leave.bind(card))
		card.focus_exited.connect(_leave.bind(card))
		card.visibility_changed.connect(_visibility.bind(card))
		card.tree_exiting.connect(_forget.bind(card))
	_data[card] = {"info":info, "note":note, "warning":warning}
	if source == card:
		if not _can_show(card):
			clear()
		elif _delay <= 0:
			_render()


func _forget(card: Button) -> void:
	_leave(card)
	_data.erase(card)


func _visibility(card: Button) -> void:
	if not card.is_visible_in_tree():
		_leave(card)


func _can_show(card: Button) -> bool:
	return not blocked and card.is_visible_in_tree() and card.get_focus_mode_with_override() != FOCUS_NONE \
		and (_reward or not card.disabled) and not _data[card].info.is_empty()


func _begin(card: Button, pointer: bool) -> void:
	if not _can_show(card):
		return
	if not pointer and not card.has_focus(true):
		return
	if pointer and _reward:
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null and focused != card and _data.has(focused) and not card.disabled:
			card.grab_focus()
	source = card
	_keyboard = not pointer
	_delay = DELAY if pointer and not visible and Time.get_ticks_msec() - _last_close > SWITCH_MS else 0.0
	set_process(true)
	if _delay == 0:
		_render()


func _leave(card: Button) -> void:
	if card == source:
		clear()


func clear() -> void:
	if visible:
		_last_close = Time.get_ticks_msec()
	hide()
	set_process(false)
	source = null
	primary = Rect2()
	secondary = Rect2()
	body.text = ""
	rules.text = ""


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_SHIFT and not event.echo:
		_shift = event.pressed
		if source != null and _delay <= 0 and _has_rules(_data[source].info):
			_render()


static func _has_rules(info: Dictionary) -> bool:
	return not info.get("keywords", []).is_empty() or not info.get("terms", []).is_empty()


func _process(delta: float) -> void:
	if not _can_show(source) or (_keyboard and not source.has_focus(true) and not source.is_hovered()):
		clear()
	elif _delay > 0:
		_delay -= delta
		if _delay <= 0:
			_render()
	elif _screen != get_viewport_rect().size or _anchor != source.get_global_rect():
		_render()


static func _color(value: String, tint: Color) -> String:
	return "[color=#%s]%s[/color]" % [tint.to_html(false), value]


static func effect_text(info: Dictionary) -> String:
	var copy := _numbers.sub(Modal.wrapped_description(info), _color("$0", Palette.GOLD_BRIGHT), true)
	for key: String in info.get("keywords", []):
		var keyword := Catalog.keyword_info(key)
		for form: String in keyword.get("forms", [keyword.label]):
			var token := "\u2060".join(("【%s】" % form).split(""))
			copy = copy.replace(token, _color(token, Palette.HEALING))
	return copy


func _render() -> void:
	var entry: Dictionary = _data[source]
	var info: Dictionary = entry.info
	_screen = get_viewport_rect().size
	_anchor = source.get_global_rect()
	var annotated := _has_rules(info)
	var expanded := _shift and annotated
	var copy := "" if _reward else effect_text(info)
	var lines := PackedStringArray()
	if expanded:
		# 三选一同时解释多条规则时，行内标题给最小画布的顶部按钮留出空间。
		var multiple: bool = info.get("keywords", []).size() + info.get("terms", []).size() > 1
		var separator := "  " if _reward and multiple else "\n"
		for key: String in info.get("keywords", []):
			lines.append(_rule(Catalog.keyword_info(key), separator))
		for key: String in info.get("terms", []):
			var term := Catalog.rule_term_info(key)
			lines.append(_rule(term, separator))
			copy = copy.replace(term.label, _color(term.label, Palette.HEALING))
	if not entry.note.is_empty():
		copy += "\n" + _color(entry.note, Palette.DANGER if entry.warning else Palette.GOLD_BRIGHT)
	if annotated and not expanded:
		var hint := _color("Shift", Palette.GOLD_BRIGHT) + " 按住展示更多"
		if _reward:
			lines.append(hint)
		else:
			copy += "\n" + hint

	body.visible = not _reward
	rules.visible = not lines.is_empty()
	if not rules.visible:
		rules.text = ""
	if _reward and not rules.visible:
		clear()
		return
	primary = Rect2()
	secondary = Rect2()
	if _reward:
		_place_reward("\n".join(lines), expanded)
	else:
		_place_hand(copy, "\n".join(lines))
	show()
	queue_redraw()


static func _rule(item: Dictionary, separator: String) -> String:
	return _color("◆ " + item.label, Palette.HEALING) + separator + item.rule


func _measure(label: RichTextLabel, text: String, width: int, top: int) -> Vector2:
	label.size = Vector2(width - 2 * PAD, 1)
	label.text = text
	label.size.y = label.get_content_height()
	return Vector2(width, top + label.size.y + PAD)


func _place_hand(copy: String, glossary: String) -> void:
	var center := _anchor.get_center().x
	var bottom := _anchor.position.y - 21
	var obstacles: Array[Rect2] = []
	for control: Control in avoid:
		if control.is_visible_in_tree():
			obstacles.append(control.get_global_rect().grow(GAP))
	# 双方血条中间只有约 380 px，窄屏战斗优先给两个框并排留出空间。
	var compact := compact_hand and _screen.x < 1120
	var width := 204 if compact else WIDTH
	var extent := _measure(body, copy, width, HEADER)
	primary = _fit(extent, center, bottom, obstacles, true)
	body.global_position = primary.position + Vector2(PAD, HEADER)
	if glossary.is_empty():
		return
	obstacles.append(primary.grow(GAP))
	var rule_width := 160 if compact else RULE_WIDTH
	extent = _measure(rules, glossary, rule_width, PAD)
	secondary = _fit(extent, primary.get_center().x, minf(bottom, primary.position.y + extent.y), obstacles, false)
	rules.global_position = secondary.position + Vector2(PAD, PAD)


## 主框的箭头始终指向原牌。优先左右贴边避开血条、地图操作区和主框，放不下再向上排。
func _fit(extent: Vector2, center: float, bottom: float, obstacles: Array[Rect2], anchored: bool) -> Rect2:
	var left: float = maxf(PAD, center - extent.x + 12) if anchored else PAD
	var right := minf(_screen.x - PAD - extent.x, center - 12) if anchored else _screen.x - PAD - extent.x
	var positions: Array[float] = [center - extent.x / 2]
	for box in obstacles:
		positions.append(box.end.x)
		positions.append(box.position.x - extent.x)
	obstacles.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.y > b.position.y)
	var best := Rect2()
	var score := INF
	for x: float in positions:
		var rect := Rect2(Vector2(clampf(x, left, right), bottom - extent.y).round(), extent)
		for box in obstacles:
			if rect.intersects(box):
				rect.position.y = floorf(box.position.y - extent.y)
		var cost := absf(rect.get_center().x - center) + 3 * (bottom - rect.end.y)
		if cost < score and rect.position.y >= PAD:
			best = rect
			score = cost
	if best.has_area():
		return best
	return Rect2(Vector2(clampf(center - extent.x / 2, left, right), PAD).round(), extent)


func _place_reward(glossary: String, expanded: bool) -> void:
	# 大画布在三张牌的外侧排版。最小画布改用标题两侧，保留所有卡面与确认区。
	var row := source.get_parent_control().get_global_rect()
	var right := _anchor.get_center().x >= _screen.x / 2
	var room := minf(row.position.x, _screen.x - row.end.x) - GAP - PAD
	var side := room >= RULE_WIDTH
	var width := RULE_WIDTH if side else 300
	if not expanded:
		width = 136
	rules.add_theme_constant_override("line_separation", -1 if expanded and not side else 1)
	secondary.size = _measure(rules, glossary, width, PAD)
	var x := row.end.x + GAP if right else row.position.x - GAP - width
	var y := row.get_center().y - secondary.size.y / 2
	if not side:
		var margin: float = PAD if expanded else row.position.x + (_anchor.size.x - width) / 2
		x = _screen.x - width - margin if right else margin
		y = row.position.y - secondary.size.y - GAP
	secondary.position = Vector2(x, maxf(PAD, y)).round()
	rules.global_position = secondary.position + Vector2(PAD, PAD)


func _draw() -> void:
	if rules.visible:
		var note := Rect2(secondary.position - global_position, secondary.size)
		draw_style_box(_rule_frame, note)
		if _reward:
			_draw_rule_pointer(note)
	if not body.visible:
		return
	var info: Dictionary = _data[source].info
	var box := Rect2(primary.position - global_position, primary.size)
	draw_style_box(_frame, box)
	var start := box.position + Vector2(PAD, TITLE_SIZE + 6)
	draw_string(Palette.FONT, start, info.name, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE, Palette.RARITY_LINE[info.rarity])
	draw_string(Palette.FONT, start, "%s · %s" % [info.rarity, info.categoryName], HORIZONTAL_ALIGNMENT_RIGHT,
		box.size.x - PAD * 2, Palette.FONT_SIZE, Palette.TEXT)
	draw_rect(Rect2(box.position + Vector2(PAD, HEADER - 6), Vector2(box.size.x - PAD * 2, 1)), Palette.BORDER_WARM)
	var tip := Vector2(_anchor.get_center().x - global_position.x, box.end.y - 2)
	for i in 6:
		draw_rect(Rect2(tip.x - 6 + i, tip.y + i, 12 - 2 * i, 1), Palette.BORDER_WARM)


## 只有与卡片相邻时才画指向标，避免中间牌的释义指向其他候选。
func _draw_rule_pointer(box: Rect2) -> void:
	var center := _anchor.get_center() - global_position
	if absf(box.get_center().x - center.x) <= box.size.x / 2:
		for i in 5:
			draw_rect(Rect2(center.x - 5 + i, box.end.y - 2 + i, 10 - 2 * i, 1), Palette.WOOD_LINE)
	elif box.end.y > center.y and absf(box.get_center().x - center.x) < (box.size.x + _anchor.size.x) / 2 + 12:
		var left := center.x < box.position.x
		for i in 5:
			var x := box.position.x + 1 - i if left else box.end.x - 2 + i
			draw_rect(Rect2(x, center.y - 5 + i, 1, 10 - 2 * i), Palette.WOOD_LINE)
