extends RefCounted

## 走视口输入，保留悬停、按下与释放的顺序。
static func click_button(button: Button) -> void:
	click_at(button.get_viewport(), button.get_global_rect().get_center())


static func hover_at(viewport: Viewport, point: Vector2) -> void:
	var hover := InputEventMouseMotion.new()
	hover.position = point
	viewport.push_input(hover, true)


static func click_at(viewport: Viewport, point: Vector2) -> void:
	hover_at(viewport, point)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		viewport.push_input(event, true)


static func key(viewport: Viewport, code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		viewport.push_input(event, true)


static func shift(viewport: Viewport, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SHIFT
	event.pressed = pressed
	viewport.push_input(event, true)


static func settle(scene: Node, frames := 3) -> void:
	for frame in frames:
		await scene.get_tree().process_frame
