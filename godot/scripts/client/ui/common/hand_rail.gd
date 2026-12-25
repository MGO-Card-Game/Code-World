class_name HandRail
extends Container

## 把手牌排成一排。张数多时缩短步距，卡图和角标保持原位，牌名按露出的宽度换行。
## 地图手牌按可用宽度决定何时翻页，战斗手牌沿用固定页长。

const ScrollCardNode = preload("res://scripts/client/ui/common/scroll_card.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")

const BATTLE_STACK_STEP := ScrollCardNode.CARD_SIZE.x - 8.0
const BATTLE_MAX_ON_ONE_PAGE := 10
const BATTLE_PAGE_SIZE := 8
const MAP_MIN_EXPOSED := 55.0
const ARROW_WIDTH := 18.0
const ARROW_GAP := 4.0
const PARKED_X := -4000.0
const CARD_GAP := 6.0

# 用牌的下标记住阅读位置，改变窗口宽度后仍能看到原来的牌。
var page: int:
	get:
		return floori(float(_anchor_index) / _page_size)
	set(value):
		_anchor_index = value * _page_size
var previous := Button.new()
var next := Button.new()
var _battle_hand: bool
var _anchor_index := 0
var _page_size := 1


func _init(battle_hand := false) -> void:
	_battle_hand = battle_hand
	var headroom := ScrollCardNode.CHOSEN_LIFT + 2 * ScrollCardNode.OUTLINE_WIDTH if battle_hand else ScrollCardNode.LIFT + 1
	custom_minimum_size.y = ScrollCardNode.CARD_SIZE.y + headroom
	clip_contents = true


func _ready() -> void:
	for arrow: Button in [previous, next]:
		arrow.hide()
		arrow.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for pair: Array in [["normal", &"btn_wood_normal"], ["hover", &"btn_wood_hover"], ["pressed", &"btn_wood_pressed"], ["disabled", &"btn_disabled"]]:
			var box := Palette.kit_box(pair[1], 6, 8, 6, 10, 4)
			box.content_margin_left = 7
			box.content_margin_right = 7
			arrow.add_theme_stylebox_override(pair[0], box)
		arrow.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
		arrow.add_theme_color_override("font_hover_color", Palette.TEXT)
		arrow.add_theme_color_override("font_pressed_color", Palette.GOLD_BRIGHT)
		arrow.add_theme_color_override("font_disabled_color", Palette.BUTTON_DISABLED_TEXT)
		add_child(arrow, false, Node.INTERNAL_MODE_BACK)
	previous.tooltip_text = "查看前面的卷轴"
	next.tooltip_text = "查看后面的卷轴"
	previous.pressed.connect(_turn.bind(-1))
	next.pressed.connect(_turn.bind(1))


func _turn(delta: int) -> void:
	if (delta < 0 and previous.disabled) or (delta > 0 and next.disabled):
		return
	page += delta
	_arrange()
	# 翻页后焦点回到新页第一张牌；末页禁用的箭头不能继续占着焦点。
	for child in get_children():
		if child is ScrollCardNode and child.visible and child.focus_mode == Control.FOCUS_ALL:
			child.grab_focus()
			break


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		_arrange()


func show_newest_card() -> void:
	_arrange(true)


func _map_capacity(area: float) -> int:
	# 最后一张必须完整显示，其余每张至少露出牌名和角标。
	return 1 + maxi(0, floori((area - ScrollCardNode.CARD_SIZE.x) / MAP_MIN_EXPOSED))


func _map_arrow_width(total: int) -> float:
	# 按总张数的位数预留两侧按钮，避免翻页时余牌数字变短导致每页张数变化。
	var sample := "◀\n▶\n" + "8".repeat(str(total).length())
	var font := next.get_theme_font("font")
	var font_size := next.get_theme_font_size("font_size")
	var text_width := font.get_multiline_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return maxf(ARROW_WIDTH, text_width + next.get_theme_stylebox("normal").get_minimum_size().x)


func _arrange(show_newest := false) -> void:
	# 棋盘手牌区左侧留给头像与展开信息，右侧留给回合按钮。
	# 牌少时与骰子对齐，空间不够时才向右借用余量。
	var center := size.x * 0.5 if _battle_hand else get_parent_control().size.x * 0.5 - position.x
	var cards: Array[ScrollCardNode] = []
	for child in get_children():
		if child is ScrollCardNode:
			if child.visible:
				cards.append(child)
		elif child is Control:
			fit_child_in_rect(child, Rect2(0, 0, center * 2, size.y))

	var capacity := BATTLE_MAX_ON_ONE_PAGE if _battle_hand else _map_capacity(size.x)
	var paged := cards.size() > capacity
	var arrow_width := 0.0
	var slots := cards.size()
	if paged:
		if _battle_hand:
			slots = BATTLE_PAGE_SIZE
		else:
			arrow_width = _map_arrow_width(cards.size())
			slots = _map_capacity(size.x - 2.0 * (arrow_width + ARROW_GAP))
	if _battle_hand and not paged:
		_anchor_index = 0
	elif show_newest:
		_anchor_index = cards.size() - 1
	elif not _battle_hand and slots != _page_size:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is ScrollCardNode and focus.get_parent() == self and focus.visible:
			_anchor_index = cards.find(focus)
	_page_size = maxi(1, slots)
	_anchor_index = clampi(_anchor_index, 0, maxi(0, cards.size() - 1))
	var first := page * _page_size
	var count := mini(slots, cards.size() - first)
	var width := ScrollCardNode.CARD_SIZE.x
	previous.text = "◀\n%d" % first
	next.text = "▶\n%d" % (cards.size() - first - count)
	if _battle_hand:
		arrow_width = maxf(ARROW_WIDTH, maxf(previous.get_combined_minimum_size().x, next.get_combined_minimum_size().x))
	var inset := arrow_width + ARROW_GAP if paged else 0.0
	if _battle_hand:
		inset += ScrollCardNode.OUTLINE_WIDTH
	var area := size.x - 2.0 * inset
	var step := minf(width + CARD_GAP, (area - width) / maxf(1.0, slots - 1))
	var y := size.y - ScrollCardNode.CARD_SIZE.y
	if _battle_hand:
		if paged or count > 6 or width + maxi(0, count - 1) * (width + CARD_GAP) > area:
			step = minf(BATTLE_STACK_STEP, step)
		y = floorf((size.y - ScrollCardNode.CARD_SIZE.y + ScrollCardNode.CHOSEN_LIFT) * 0.5)
	var span := width + maxi(slots - 1, 0) * step
	var x := floorf(clampf(center - span * 0.5, inset, maxf(inset, size.x - inset - span)))
	if not _battle_hand and count < slots:
		# 末页牌少时恢复间距，翻页键仍留在整页的两侧。
		step = minf(width + CARD_GAP, (area - width) / maxf(1.0, count - 1))

	for index in cards.size():
		var card := cards[index]
		var on_page := index >= first and index < first + count
		var left := roundf(x + (index - first) * step) if on_page else PARKED_X
		var covered := on_page and index < first + count - 1 and step < width
		card.set_exposed_width(roundf(x + (index - first + 1) * step) - left if covered else width)
		card.focus_mode = Control.FOCUS_ALL if on_page else Control.FOCUS_NONE
		card.focus_previous = NodePath("")
		card.focus_next = NodePath("")
		card.focus_neighbor_left = NodePath("")
		card.focus_neighbor_right = NodePath("")
		fit_child_in_rect(card, Rect2(Vector2(left, y), ScrollCardNode.CARD_SIZE))

	previous.visible = paged
	next.visible = paged
	if paged:
		# 始终以一整页为准，末页不足一页时两个箭头仍在原位。
		var left_edge := x - inset
		var right_edge := roundf(x + span + inset)
		fit_child_in_rect(previous, Rect2(left_edge, y, arrow_width, ScrollCardNode.CARD_SIZE.y))
		fit_child_in_rect(next, Rect2(right_edge - arrow_width, y, arrow_width, ScrollCardNode.CARD_SIZE.y))
		previous.disabled = first == 0
		next.disabled = first + count >= cards.size()
		# 内部翻页按钮也纳入 Tab 和左右方向键的导航路径。
		var left := cards[first]
		var right := cards[first + count - 1]
		left.focus_previous = left.get_path_to(previous) if not previous.disabled else NodePath("")
		left.focus_neighbor_left = left.focus_previous
		right.focus_next = right.get_path_to(next) if not next.disabled else NodePath("")
		right.focus_neighbor_right = right.focus_next
		previous.focus_next = previous.get_path_to(left)
		next.focus_previous = next.get_path_to(right)
