extends RefCounted

const SMALL_WINDOW := Vector2i(960, 540)


## 引擎统一缩放整个视口并映射输入。小于 1× 时整数模式会裁掉右下角，暂时允许缩小。
static func apply_scaling(window: Window, integer_scale: bool) -> void:
	var size := window.size
	var use_integer := integer_scale and size.x >= SMALL_WINDOW.x and size.y >= SMALL_WINDOW.y
	var stretch := Window.CONTENT_SCALE_STRETCH_INTEGER if use_integer else Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	if window.content_scale_stretch != stretch:
		window.content_scale_stretch = stretch


## The default window is 1920×1080 (2×); screens that cannot hold it start at 1×.
static func fit(window: Window) -> void:
	if DisplayServer.get_name() == "headless" or window.mode != Window.MODE_WINDOWED:
		return
	var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
	var title_bar := 48
	if window.size.x > usable.size.x or window.size.y + title_bar > usable.size.y:
		window.size = SMALL_WINDOW
		window.position = usable.position + (usable.size - SMALL_WINDOW) / 2


static func fullscreen(window: Window) -> bool:
	return window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


static func set_fullscreen(window: Window, enabled: bool) -> void:
	if fullscreen(window) != enabled:
		window.mode = Window.MODE_FULLSCREEN if enabled else Window.MODE_WINDOWED
