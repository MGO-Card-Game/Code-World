extends RefCounted

const Pool = preload("res://scripts/client/audio/voice_pool.gd")
const EventAudio = preload("res://scripts/client/audio/event_audio.gd")
const Order = Pool.Priority

var _check: Callable
var _starts := []


func _init(check: Callable) -> void:
	_check = check


func _started(id: int, cue: StringName, step: int, voice: AudioStreamPlayer) -> void:
	_starts.append([id, cue, step, voice.get_stream_playback()])


func run(main: Node) -> void:
	var pool := Pool.new()
	main.add_child(pool)
	pool.started.connect(_started)
	_check.call(pool.voices.size() == 6 and pool.get_child_count() == 6 and pool.voices.all(
		func(v: Pool.Voice): return v.bus == &"SFX" and v.max_polyphony == 1), "短音池固定六个单声部，全部接音效总线")
	pool.play_cue(1, &"land", 0, EventAudio.LAND, Order.CONTACT, -3)
	var landing := pool.latest
	var tail := landing.get_stream_playback()
	pool.play_cue(2, &"impact", 0, EventAudio.IMPACT, Order.CONTACT, -4)
	_check.call(pool.latest != landing and landing.playing and tail != null and landing.get_stream_playback() == tail
		and pool.latest.playing and pool.latest.stream == EventAudio.IMPACT, "新命中不替换上一枚骰子的尾音")
	pool.paused = true
	pool.play_cue(3, &"skip", 0, EventAudio.CAST, Order.CAST, 0)
	_check.call(landing.stream_paused and pool.latest.stream_paused and _starts.size() == 2, "暂停冻结已有尾音，不另起声部")
	pool.paused = false
	_check.call(not landing.stream_paused and landing.get_stream_playback() == tail, "恢复不重播尾音")
	for i in 4:
		pool.play_cue(3, &"step", i, EventAudio.CAST, Order.DETAIL, -12, 1.2)
	var oldest := pool.voices[2]
	pool.play_cue(4, &"victory", 0, EventAudio.VICTORY, Order.RESULT, -2)
	_check.call(pool.latest == oldest and landing.get_stream_playback() == tail and pool.latest.pitch_scale == 1.0
		and is_equal_approx(pool.latest.volume_db, -2), "满池时选择最早的低优先级声部，复用时还原音高和增益")
	for i in 6:
		pool.play_cue(10 + i, &"impact", 0, EventAudio.IMPACT, Order.CONTACT, -4)
	var count := _starts.size()
	pool.play_cue(21, &"cast", 0, EventAudio.CAST, Order.CAST, 0)
	_check.call(_starts.size() == count and pool.voices.all(func(v: Pool.Voice): return v.priority == Order.CONTACT),
		"满池时舍弃低优先级请求，不截断落定和命中")
	pool.muted = true
	pool.play_cue(22, &"land", 0, EventAudio.LAND, Order.CONTACT, -3)
	pool.muted = false
	_check.call(not pool.playing() and pool.latest == null and _starts.size() == count, "关闭音效清空六路，恢复时无旧声")
	for i in 8:
		pool.play_cue(23, &"slide", i, EventAudio.CAST, Order.DETAIL, -12, 1, 4)
	_check.call(pool.voices.filter(func(v: Pool.Voice): return v.playing).size() == 4 and pool.latest.step == 7,
		"发牌同类上限四路，连续触发保留最新拍")
	pool.stop_cue(&"slide")
	_check.call(not pool.playing() and pool.get_child_count() == 6, "停止发牌不增加节点")
	_starts.clear()
	pool.free()
