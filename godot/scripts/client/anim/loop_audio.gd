extends AudioStreamPlayer

## 循环音乐和环境声只用真实帧间隔淡入淡出，不跟随演出倍速。
const FADE_OUT := 0.4

var muted := false:
	set(value):
		muted = value
		present(_requested)

var _gain: float
var _fade_in: float
var _requested := false
var _active := false


func _init(track: AudioStream, channel: StringName, gain: float, fade_in := 0.4) -> void:
	stream = track
	bus = channel
	_gain = gain
	_fade_in = fade_in


func _ready() -> void:
	reset()


func reset() -> void:
	set_process(false)
	_requested = false
	_active = false
	stop()
	stream_paused = false
	volume_linear = 0.0


func present(requested: bool) -> void:
	_requested = requested
	var active := requested and not muted
	if active == _active:
		return
	_active = active
	if muted:
		set_process(false)
		volume_linear = 0.0
		stream_paused = true
		return
	if active:
		if stream_paused:
			stream_paused = false
		elif not playing:
			play()
	set_process(true)


func _process(delta: float) -> void:
	var target := _gain if _active else 0.0
	var duration := _fade_in if _active else FADE_OUT
	volume_linear = move_toward(volume_linear, target, _gain * delta / duration)
	if is_equal_approx(volume_linear, target):
		set_process(false)
		stream_paused = not _active
