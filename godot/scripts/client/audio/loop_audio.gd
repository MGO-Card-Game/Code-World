extends AudioStreamPlayer

## 循环音乐和环境声只用真实帧间隔淡入淡出，不跟随演出倍速。
const FADE_OUT := 0.4

var muted := false:
	set(value):
		muted = value
		present(_requested)

var _level := 0.0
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
	_level = 0.0
	volume_linear = 0.0


func present(requested: bool) -> void:
	_requested = requested
	if muted:
		# 即使已处于淡出阶段，也要同时停止尾音。未起播的音轨仍从头开始。
		_active = false
		set_process(false)
		_level = 0.0
		volume_linear = 0.0
		if has_stream_playback():
			stream_paused = true
		return
	if requested == _active:
		return
	_active = requested
	if requested:
		if stream_paused:
			stream_paused = false
		elif not playing:
			play()
	set_process(true)


func _process(delta: float) -> void:
	var target := _gain if _active else 0.0
	var duration := _fade_in if _active else FADE_OUT
	# 场景淡变和瞬时压低分开，不能把压低后的音量作为下一帧淡变的起点。
	_level = move_toward(_level, target, _gain * delta / duration)
	volume_linear = _level
	if is_equal_approx(_level, target):
		set_process(false)
		stream_paused = not _active
