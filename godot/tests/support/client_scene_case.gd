extends RefCounted

## 使用真实客户端与窗口的场景用例。各组依布局与动画需要指定等待帧数。
const Client = preload("res://scripts/client/net/game_client.gd")
const Pointer = preload("res://tests/support/pointer.gd")
var check: Callable
var capture: Callable
var main: Node
var client: Client
var window: Window
var settle_frames := 3
var label_size := false


func _init(check_fn: Callable, scene: Node, game_client: Client) -> void:
	check = check_fn
	main = scene
	client = game_client
	window = main.get_window()


func _settle() -> void:
	await Pointer.settle(main, settle_frames)


func _key(code: Key) -> void:
	Pointer.key(window, code)


func _shot(label: String) -> void:
	if capture.is_valid():
		Pointer.hover_at(window, Vector2(4, 4))
		if label_size:
			label += "-%dx%d" % [window.size.x, window.size.y]
		await capture.call(label)
