class_name HandRail
extends Container

## 把手牌排成一排。张数多时缩短步距，卡图和角标保持原位，牌名按露出的宽度换行。
## 超过 MAX_ON_ONE_PAGE 张按页翻。翻页按钮是内部节点，不参与手牌排序。

const ScrollCardNode = preload("res://scripts/ui/scroll_card.gd")

const FULL_STEP := ScrollCardNode.CARD_SIZE.x - 8.0
const MAX_ON_ONE_PAGE := 10
const PAGE_SIZE := 8
const ARROW_WIDTH := 18.0
const PARKED_X := -4000.0
const BATTLE_GAP := 6.0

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


func _arrange() -> void:
	var cards: Array[ScrollCardNode] = []
	for child in get_children():
		if child is ScrollCardNode:
			if child.visible:
				cards.append(child)
		elif child is Control:
			fit_child_in_rect(child, Rect2(Vector2.ZERO, size))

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
	var step := minf(FULL_STEP, (area - width) / maxf(1.0, slots - 1))
	var y := size.y - ScrollCardNode.CARD_SIZE.y
	if _battle_hand:
		if not paged and count <= 6 and width + maxi(0, count - 1) * (width + BATTLE_GAP) <= area:
			step = width + BATTLE_GAP
		y = floorf((size.y - ScrollCardNode.CARD_SIZE.y + ScrollCardNode.CHOSEN_LIFT) * 0.5)
	var x := floorf((size.x - width - maxi(slots - 1, 0) * step) * 0.5)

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
		fit_child_in_rect(previous, Rect2(0, y, arrow_width, ScrollCardNode.CARD_SIZE.y))
		fit_child_in_rect(next, Rect2(size.x - arrow_width, y, arrow_width, ScrollCardNode.CARD_SIZE.y))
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
