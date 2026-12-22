extends RefCounted

const SMALL_WINDOW := Vector2i(960, 540)


## The canvas is drawn at low resolution and scaled by a whole number. Godot keeps the
## base size and letterboxes the remainder, so grow the canvas to cover the window.
static func fill(window: Window) -> void:
	var base := Vector2i(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"),
	)
	var factor := maxi(1, mini(window.size.x / base.x, window.size.y / base.y))
	var canvas := (window.size / factor).max(base)
	if window.content_scale_size != canvas:
		window.content_scale_size = canvas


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
		fill(window)
