extends Control

## 三地商栈共用报价、焦点和收购入口。轮廓与光点按 480×270 店景坐标定义。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const ART_SCALE := 2
const FOOTER_HEIGHT := 82
const Card = preload("res://scripts/client/ui/shop/shop_card.gd")
const Display = preload("res://scripts/client/ui/shop/market_display.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const SLOT_SIZE := Vector2(192, 128)
const STORES := {
	"foothill": {
		"name": "林间杂货铺", "hint": "有东西要卖吗？", "prompt": "今天想卖点什么？",
		"places": [0.145, 0.38, 0.792, 0.237, 0.558, 0.85],
		"outline": [Vector2(197, 8), Vector2(258, 2), Vector2(284, 40), Vector2(284, 83),
			Vector2(324, 149), Vector2(154, 149), Vector2(170, 112), Vector2(140, 112),
			Vector2(140, 82), Vector2(182, 90), Vector2(210, 75), Vector2(197, 47)],
	},
	"mountainside": {
		"name": "云海商栈", "hint": "有旧货要卖吗？", "prompt": "背包太重了？我来收。",
		"places": [0.214, 0.46, 0.777, 0.27, 0.58, 0.855],
		"outline": [Vector2(199, 17), Vector2(221, 2), Vector2(257, 2), Vector2(273, 15),
			Vector2(265, 58), Vector2(308, 69), Vector2(319, 146), Vector2(275, 155),
			Vector2(157, 149), Vector2(156, 117), Vector2(169, 107), Vector2(166, 82),
			Vector2(175, 77), Vector2(171, 62), Vector2(188, 54), Vector2(199, 64), Vector2(209, 53)],
	},
	"summit": {
		"name": "星月遗迹", "hint": "有宝物想出手？", "prompt": "让我瞧瞧你的藏品。",
		"places": [0.208, 0.556, 0.824, 0.175, 0.46, 0.752],
		"outline": [Vector2(187, 69), Vector2(212, 22), Vector2(235, 5), Vector2(258, 10),
			Vector2(279, 46), Vector2(277, 79), Vector2(289, 93), Vector2(298, 63),
			Vector2(310, 55), Vector2(327, 80), Vector2(306, 101), Vector2(318, 147),
			Vector2(151, 148), Vector2(173, 109)],
	},
}


class Shopkeeper extends Button:
	# 将原画轮廓换算为人物包围框内的像素坐标。默认焦点与读屏定位落在店主胸前。
	const BOUNDS := Rect2(118, 0, 212, 156)
	var outline := PackedVector2Array()
	var hint := Label.new()

	func _has_point(point: Vector2) -> bool:
		if hint.get_rect().has_point(point):
			return true
		if size.x == 0 or outline.is_empty():
			return false
		return Geometry2D.is_point_in_polygon(point * BOUNDS.size.x / size.x + BOUNDS.position, outline)


var merchant := Shopkeeper.new()
var menu := Control.new()
var comparison := PanelContainer.new()
var _scene := Control.new()
var _purse := PanelContainer.new()
var _coins := VBoxContainer.new()
var _actions := HBoxContainer.new()
var _close := Button.new()
var _prompt := Label.new()
var _panel := PanelContainer.new()
var _hint := merchant.hint
var _stock: Modal.ActionList
var _homes: Array = []
var _places := {}
var _signs: Array[Control] = []
var _region := ""
var _elapsed := 0.0


func _init() -> void:
	name = "MarketCounter"
	hide()
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(_scene)
	_scene.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_scene.add_child(_purse)
	_purse.minimum_size_changed.connect(_fit_height.bind(_purse))
	_purse.add_child(_coins)
	_coins.add_theme_constant_override("separation", 2)
	_scene.add_child(comparison)
	comparison.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	comparison.minimum_size_changed.connect(_fit_height.bind(comparison))
	comparison.hide()
	_build_merchant()
	_build_menu()
	resized.connect(_arrange)


func _build_merchant() -> void:
	merchant.name = "Shopkeeper"
	merchant.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	merchant.self_modulate = Color.TRANSPARENT
	_scene.add_child(merchant)
	_hint.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.add_theme_color_override("font_color", Palette.PARCHMENT_INK)
	_hint.add_theme_stylebox_override("normal", Palette.parchment_panel(8))
	_hint.mouse_filter = MOUSE_FILTER_IGNORE
	merchant.add_child(_hint)
	_hint.size = Vector2(124, 36)
	merchant.draw.connect(_hint.queue_redraw)
	_hint.draw.connect(_draw_hint)
	merchant.pressed.connect(_open_menu)


func _draw_hint() -> void:
	# 键盘聚焦只点亮气泡尖角，鼠标悬停沿用手形光标。
	var edge := Palette.GOLD_BRIGHT if merchant.has_focus(true) else Palette.WOOD_INSET
	var paper := Color("ebd5a4")
	for i in 5:
		var p := Vector2(_hint.size.x - 2 + i * 2, 10 + i * 2)
		_hint.draw_rect(Rect2(p, Vector2(2, 18 - i * 4)), edge)
		if i < 4:
			_hint.draw_rect(Rect2(p + Vector2(0, 2), Vector2(2, 14 - i * 4)), paper)


func _build_menu() -> void:
	menu.name = "MerchantMenu"
	add_child(menu)
	menu.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	menu.hide()
	menu.gui_input.connect(_dismiss)
	menu.add_child(_panel)
	_panel.set_anchors_preset(PRESET_CENTER_TOP)
	_panel.offset_left = -450
	_panel.offset_right = -146
	_panel.offset_top = 88
	_panel.offset_bottom = 186
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	_panel.add_child(content)
	var header := HBoxContainer.new()
	content.add_child(header)
	_prompt.size_flags_horizontal = SIZE_EXPAND_FILL
	_prompt.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	header.add_child(_prompt)
	Palette.style_close_button(_close)
	_close.accessibility_name = "返回选购"
	header.add_child(_close)
	_close.pressed.connect(close_menu)
	_actions.add_theme_constant_override("separation", 8)
	content.add_child(_actions)


func _open_menu() -> void:
	if not merchant.is_visible_in_tree() or merchant.disabled:
		return
	menu.show()
	_hint.hide()
	_scene.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	for button: Button in _actions.get_children():
		if not button.disabled:
			button.grab_focus()
			return
	_close.grab_focus()


func _dismiss(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		menu.accept_event()
		close_menu()


func close_menu() -> bool:
	if not menu.is_visible_in_tree():
		return false
	reset_menu()
	if merchant.is_visible_in_tree() and not merchant.disabled:
		merchant.grab_focus()
	return true


func reset_menu() -> void:
	menu.hide()
	_hint.show()
	_scene.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED


func _borrow(control: Control, target: Control) -> void:
	_homes.append([control, control.get_parent(), control.get_index()])
	control.reparent(target, false)


func install_detail(paper: PanelContainer, lines: VBoxContainer) -> void:
	comparison.add_child(lines)
	_scene.add_child(paper)
	paper.draw.connect(_draw_paper.bind(paper))
	paper.minimum_size_changed.connect(_fit_height.bind(paper))


func _bind_store(counter) -> void:
	_region = counter.place
	_elapsed = 0
	var store: Dictionary = STORES[_region]
	merchant.outline = PackedVector2Array(store.outline)
	merchant.accessibility_name = "%s店主，出售卷轴或回收装备" % store.name
	_hint.text = store.hint
	_prompt.text = "%s　%s" % [store.name, store.prompt]
	var paper := Palette.parchment_panel(10)
	if _region == "summit":
		paper.modulate_color = Color(0.94, 0.98, 1.38)
	elif _region == "mountainside":
		paper.modulate_color = Color(0.99, 1.03, 1.2)
	counter._detail.add_theme_stylebox_override("panel", paper)
	for panel: PanelContainer in [_purse, comparison, _panel]:
		var margin := 14 if panel == _panel else 10
		var style := Palette.stone_panel(margin) if _region == "summit" else Palette.wood_panel(margin)
		if _region == "mountainside":
			style.modulate_color = Color(0.9, 1.04, 1.2)
		panel.add_theme_stylebox_override("panel", style)
	queue_redraw()


func mount(counter, modal) -> void:
	_bind_store(counter)
	modal.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	modal.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_stock = modal.options
	_borrow(_stock, _scene)
	_stock.button_factory = func() -> Button: return Display.OfferButton.new()
	_stock.mouse_filter = MOUSE_FILTER_IGNORE
	_stock.sort_children.connect(_arrange_stock)
	_borrow(counter._wallet, _coins)
	_borrow(counter.status, _coins)
	_borrow(modal.waiting, _coins)
	_borrow(counter.bag, _scene)
	_borrow(modal.leave_shop, _scene)
	for button: Button in [counter.bag, modal.leave_shop]:
		var sign := Display.Sign.new(_signs.size(), _region)
		button.self_modulate = Color.TRANSPARENT
		button.add_child(sign)
		button.draw.connect(sign.queue_redraw)
		_signs.append(sign)
	_borrow(modal.minimize, _scene)
	_borrow(counter.sell, _actions)
	_borrow(counter.recycle, _actions)
	for button: Button in _actions.get_children():
		button.size_flags_horizontal = SIZE_EXPAND_FILL
	show()
	_arrange()


func unmount(counter, modal) -> void:
	reset_menu()
	hide()
	comparison.hide()
	_stock.sort_children.disconnect(_arrange_stock)
	_stock.button_factory = Callable()
	_stock.mouse_filter = MOUSE_FILTER_PASS
	_stock = null
	_places.clear()
	_region = ""
	for sign in _signs:
		var button := sign.get_parent() as Button
		button.self_modulate = Color.WHITE
		button.draw.disconnect(sign.queue_redraw)
		button.remove_child(sign)
		sign.queue_free()
	_signs.clear()
	_homes.reverse()
	for record: Array in _homes:
		var node: Control = record[0]
		node.reparent(record[1], false)
		record[1].move_child(node, record[2])
	_homes.clear()
	for button: Button in [counter.sell, counter.recycle]:
		button.size_flags_horizontal = SIZE_FILL
	modal.add_theme_stylebox_override("panel", modal._decision_frame)
	modal._set_inset(modal._inset)


func present(mine: bool, pending: bool, region_name: String) -> void:
	accessibility_name = ("%s　%s" % [region_name, STORES[_region].name]).strip_edges()
	merchant.tooltip_text = accessibility_name
	merchant.visible = mine
	merchant.disabled = pending
	if not mine or pending:
		reset_menu()
	# 先满足各品类的常用位置，重复品类按空位补齐。已分配的报价不随广播次序移动。
	for key: String in _places.keys():
		if not _stock.buttons.has(key):
			_places.erase(key)
	for key: String in _stock.buttons:
		if key in _places:
			continue
		var goods: Card = _stock.buttons[key].get_node("Goods")
		var preferred := goods.display
		if not _places.values().has(preferred):
			_places[key] = preferred
	for key: String in _stock.buttons:
		if key not in _places:
			for index in STORES[_region].places.size():
				if not _places.values().has(index):
					_places[key] = index
					break
	_arrange()


## 换行标签初次测量时还没有可用宽度。宽度确定后，回收多余的行高。
func _fit_height(panel: Control) -> void:
	panel.size.y = panel.get_combined_minimum_size().y


func _draw_paper(panel: Control) -> void:
	Palette.draw_scroll_rods(panel, Rect2(Vector2.ZERO, panel.size))


func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size


func _arrange() -> void:
	if not visible or _stock == null or size.x < 960:
		return
	var counter := get_parent()
	var modal := counter.get_parent()
	var bottom := size.y - FOOTER_HEIGHT
	_place(_stock, Rect2(Vector2.ZERO, size))
	_place(_purse, Rect2(12, 12, 204, 0))
	_place(modal.minimize, Rect2(size.x - 180, 12, 74, 32))
	var bounds := Shopkeeper.BOUNDS
	_place(merchant, Rect2(bounds.position * ART_SCALE, bounds.size * ART_SCALE))
	_hint.position = Vector2((177 - bounds.position.x) * ART_SCALE - 108, 35 * ART_SCALE)
	_place(comparison, Rect2(size.x - 328, 52, 316, 0))
	_place(counter.bag, Rect2(6, bottom + 2, 156, 72))
	_place(modal.leave_shop, Rect2(size.x - 162, bottom + 2, 156, 72))
	_place(counter._detail, Rect2(166, bottom + 4, size.x - 332, 70))
	_arrange_stock()


## GridContainer 排好子控件后，仅在此处将六个原生按钮放回柜台落点。
func _arrange_stock() -> void:
	if _stock == null or size.x < 960:
		return
	var front := size.y - FOOTER_HEIGHT - 2
	var rear := front - SLOT_SIZE.y
	for key: String in _stock.buttons:
		if not _places.has(key):
			continue
		var index: int = _places[key]
		var x := floorf(size.x * STORES[_region].places[index])
		var y := floorf(rear if index < 3 else front)
		_place(_stock.buttons[key], Rect2(Vector2(x - SLOT_SIZE.x / 2, y - SLOT_SIZE.y), SLOT_SIZE))


## 复用柜台的 10 Hz 演出时钟。粒子只画在窗内或水晶周围，不影响热区和对局随机数。
func animate(elapsed: float) -> void:
	if _region in ["mountainside", "summit"]:
		_elapsed = elapsed
		queue_redraw()


func _draw() -> void:
	if _region not in ["mountainside", "summit"]:
		return
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * ART_SCALE)
	if _region == "mountainside":
		for i in 20:
			var t := fmod(_elapsed * (0.17 + 0.03 * (i % 4)) + i * 0.37, 1.0)
			var x := 319 + (i * 47) % 111 + roundi(4 * sin(i + t * 5))
			var y := 20 + floori(t * 91)
			draw_rect(Rect2(x, y, 2 if i % 4 == 0 else 1, 1), Color("f8ffff"))
	else:
		var stars := [Vector2(295, 74), Vector2(314, 56), Vector2(321, 72),
			Vector2(179, 29), Vector2(331, 39), Vector2(286, 11), Vector2(44, 88)]
		for i in stars.size():
			var light := cos(_elapsed * 2.9 + i * 2.32)
			if light < 0.25:
				continue
			var pos: Vector2 = stars[i]
			var ink := Color("aaf8ff") if i < 3 else Color("e1d3ff")
			draw_rect(Rect2(pos, Vector2.ONE), ink)
			if light > 0.86:
				draw_rect(Rect2(pos - Vector2.RIGHT, Vector2(3, 1)), ink)
				draw_rect(Rect2(pos - Vector2.DOWN, Vector2(1, 3)), ink)
	draw_set_transform(Vector2.ZERO)
