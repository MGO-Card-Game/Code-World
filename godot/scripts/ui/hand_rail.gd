class_name HandRail
extends Container

## 把手牌排成一排。张数多时缩短步距，卡图和角标保持原位，牌名按露出的宽度换行。
## 超过 MAX_ON_ONE_PAGE 张按页翻。翻页按钮是内部节点，不参与手牌排序。

const ScrollCardNode = preload("res://scripts/ui/scroll_card.gd")

const BATTLE_STACK_STEP := ScrollCardNode.CARD_SIZE.x - 8.0
const MAX_ON_ONE_PAGE := 10
const PAGE_SIZE := 8
const ARROW_WIDTH := 18.0
const PARKED_X := -4000.0
const CARD_GAP := 6.0

var page := 0
var previous := Button.new()
var next := Button.new()
var _battle_hand: bool


func _init(battle_hand := false) -> void:
	_battle_hand = battle_hand
	var headroom := ScrollCardNode.CHOSEN_LIFT + 2 * ScrollCardNode.OUTLINE_WIDTH if battle_hand else ScrollCardNode.LIFT + 1
	custom_minimum_size.y = ScrollCardNode.CARD_SIZE.y + headroom
	clip_contents = true


func _ready() -> void:
	for arrow: Button in [previous, next]:
		arrow.hide()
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


func show_newest_card(count: int) -> void:
	page = floori(float(count - 1) / PAGE_SIZE) if count > MAX_ON_ONE_PAGE else 0
	_arrange()


func _arrange() -> void:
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

	var paged := cards.size() > MAX_ON_ONE_PAGE
	var pages := ceili(cards.size() / float(PAGE_SIZE)) if paged else 1
	page = clampi(page, 0, pages - 1)
	var first := page * PAGE_SIZE if paged else 0
	var count := mini(PAGE_SIZE, cards.size() - first) if paged else cards.size()
	var width := ScrollCardNode.CARD_SIZE.x
	previous.text = "◀\n%d" % first
	next.text = "▶\n%d" % (cards.size() - first - count)
	var arrow_width := maxf(ARROW_WIDTH, maxf(previous.get_combined_minimum_size().x, next.get_combined_minimum_size().x))
	var inset := arrow_width + 4.0 if paged else 0.0
	if _battle_hand:
		inset += ScrollCardNode.OUTLINE_WIDTH
	var area := size.x - 2.0 * inset
	var slots := PAGE_SIZE if paged else count
	var step := minf(width + CARD_GAP, (area - width) / maxf(1.0, slots - 1))
	var y := size.y - ScrollCardNode.CARD_SIZE.y
	if _battle_hand:
		if paged or count > 6 or width + maxi(0, count - 1) * (width + CARD_GAP) > area:
			step = minf(BATTLE_STACK_STEP, step)
		y = floorf((size.y - ScrollCardNode.CARD_SIZE.y + ScrollCardNode.CHOSEN_LIFT) * 0.5)
	var span := width + maxi(slots - 1, 0) * step
	var x := floorf(clampf(center - span * 0.5, inset, maxf(inset, size.x - inset - span)))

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
		# 始终以一整页为准，末页不足八张时两个箭头仍在原位。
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
