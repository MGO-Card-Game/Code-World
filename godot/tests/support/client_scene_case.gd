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
var _last_beat := []


func _init(check_fn: Callable, scene: Node, game_client: Client) -> void:
	check = check_fn
	main = scene
	client = game_client
	window = main.get_window()
	main.audio.event_audio.beats.reached.connect(_on_beat)


func _on_beat(id: int, cue: StringName, _step: int) -> void:
	_last_beat = [id, cue]


## 同一桌面入口可带 --muted。两种模式都验准确的时点，另以实际声部证明播放或静默。
func _cue_matches(id: int, cue: StringName, stream: AudioStream) -> bool:
	if _last_beat != [id, cue]:
		return false
	var sound = main.audio.event_audio
	if "--muted" in OS.get_cmdline_user_args():
		return sound.muted and not sound.playing() and sound.latest == null
	return not sound.muted and sound.latest != null and sound.latest.event_id == id \
		and sound.latest.cue == cue and sound.latest.stream == stream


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
