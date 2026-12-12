extends Control

## 只变换地形、道路、路点和棋子共用的坐标系。画面和鼠标命中使用同一个整数变换。
signal view_changed

const MAX_ZOOM := 3
const DRAG_THRESHOLD := 5

var zoom := 1
var following := false
var dragging := false
var movement_die: Control
var tile_actions: Control
var side_actions: Control
var enabled := true:
	set(value):
		enabled = value
		if not enabled:
			cancel_drag()

var _pressed := false
var _start := Vector2.ZERO
var _origin := Vector2.ZERO


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST


func _ready() -> void:
	get_window().focus_exited.connect(cancel_drag)


func _pan(offset: Vector2) -> void:
	position = offset.round().clamp(size * (1 - zoom), Vector2.ZERO)


func fit_viewport(viewport_size: Vector2) -> void:
	cancel_drag()
	var offset := position * viewport_size / size if size.x > 0 and size.y > 0 else Vector2.ZERO
	size = viewport_size
	_pan(offset)


func overview() -> void:
	cancel_drag()
	_set_view(1, Vector2.ZERO, false)


func zoom_at(level: int, anchor: Vector2) -> void:
	level = clampi(level, 1, MAX_ZOOM)
	if level == zoom:
		return
	var point := (anchor - position) / zoom
	_set_view(level, anchor - point * level, false)


func tracking_offset(tile: Vector2, pawn: Vector2) -> Vector2:
	var level := maxi(zoom, 2)
	var point := (tile + pawn) * 0.5
	var target := Vector2(size.x * 0.25, lerpf(size.y * 0.46, point.y, 0.75))
	var offset := (target - point * level).clamp(size * (1 - level), Vector2.ZERO)
	# 右边缘会限制平移。给直径 44 的站位和固定按钮留出间距，避免定位到骰子下方。
	var margin := 22 * level + 4
	if movement_die != null:
		var center := movement_die.get_rect()
		if tile_actions != null and tile_actions.visible:
			center = center.merge(tile_actions.get_rect())
		var safe := center.grow(margin)
		if safe.has_point(pawn * level + offset):
			offset.x = safe.end.x - pawn.x * level
	if side_actions != null:
		var actions := side_actions.get_rect().grow(margin)
		var anchor := pawn * level + offset
		if actions.has_point(anchor):
			var edge := actions.position.y if anchor.y < actions.get_center().y else actions.end.y
			offset.y = edge - pawn.y * level
	return offset


func follow(offset: Vector2) -> void:
	_set_view(maxi(zoom, 2), offset, true)


func _set_view(level: int, offset: Vector2, follow: bool) -> void:
	var changed := zoom != level or following != follow
	zoom = level
	following = follow
	scale = Vector2.ONE * zoom
	_pan(offset)
	if changed:
		view_changed.emit()


func cancel_drag() -> void:
	_pressed = false
	dragging = false


## 只订阅棋盘及路点自身的 gui_input。手牌、手记和弹层的滚轮不会抵达这里。
func handle_input(event: InputEvent, source: Control) -> void:
	if not enabled or event is not InputEventMouse:
		return
	var point: Vector2 = source.get_global_transform() * event.position - get_parent_control().global_position
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed and not _pressed:
				zoom_at(zoom + (1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1), point)
			source.accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_pressed = event.pressed
			if _pressed:
				dragging = false
				_start = point
				_origin = position
			elif dragging:
				# Button 的 pressed 也在本次松开派发，等它结束再允许查看守关门。
				_finish_drag.call_deferred()
	elif event is InputEventMouseMotion and _pressed:
		var delta := point - _start
		if not dragging and delta.length_squared() >= DRAG_THRESHOLD * DRAG_THRESHOLD:
			dragging = true
			if following:
				following = false
				view_changed.emit()
		if dragging:
			_pan(_origin + delta)


func _finish_drag() -> void:
	if not _pressed:
		dragging = false
