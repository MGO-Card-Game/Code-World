class_name HandRail
extends Container

## 把手牌排成一排。张数少时轻微交叠、露出完整卡面；多了改用窄卡面叠紧；
## 超过 MAX_ON_ONE_PAGE 张按页翻。子节点只放卷轴和“暂无卷轴”提示，翻页按钮挂在父节点上。

const ScrollCardNode = preload("res://scripts/ui/scroll_card.gd")

const FULL_STEP := 58.0
const MAX_ON_ONE_PAGE := 10
const PAGE_SIZE := 8
const ARROW_WIDTH := 18.0
const PARKED_X := -4000.0

var page := 0
var previous := Button.new()
var next := Button.new()


func _ready() -> void:
	for arrow: Button in [previous, next]:
		arrow.hide()
		arrow.size = Vector2(ARROW_WIDTH, ScrollCardNode.CARD_SIZE.y)
		get_parent().add_child.call_deferred(arrow)
	previous.tooltip_text = "查看前面的卷轴"
	next.tooltip_text = "查看后面的卷轴"
	previous.pressed.connect(_turn.bind(-1))
	next.pressed.connect(_turn.bind(1))


func _turn(delta: int) -> void:
	page += delta
	queue_sort()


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
	var area := size.x - (ARROW_WIDTH + 4.0) * 2.0 if paged else size.x
	var slots := PAGE_SIZE if paged else count
	var narrow := paged or width + (count - 1) * FULL_STEP > area
	var step := (area - width) / maxf(1.0, slots - 1) if narrow else FULL_STEP
	var x := ARROW_WIDTH + 4.0 if paged else floorf((area - width - maxi(0, count - 1) * step) * 0.5)
	var y := size.y - ScrollCardNode.CARD_SIZE.y

	for index in cards.size():
		var card := cards[index]
		var on_page := index >= first and index < first + count
		card.set_narrow(narrow)
		card.focus_mode = Control.FOCUS_ALL if on_page else Control.FOCUS_NONE
		var left := roundf(x + (index - first) * step) if on_page else PARKED_X
		fit_child_in_rect(card, Rect2(Vector2(left, y), ScrollCardNode.CARD_SIZE))

	previous.visible = paged
	next.visible = paged
	if paged:
		previous.position = Vector2(0, y)
		next.position = Vector2(size.x - ARROW_WIDTH, y)
		previous.text = "◀\n%d" % first
		next.text = "▶\n%d" % (cards.size() - first - count)
		previous.disabled = first == 0
		next.disabled = first + count >= cards.size()
