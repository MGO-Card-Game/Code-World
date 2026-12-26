extends RefCounted

const Queue = preload("res://scripts/client/playback/event_queue.gd")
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
	_test_steps(main.audio.event_audio)
	_test_claw_overlap(main.audio.event_audio)
	_test_duck(main)


func _test_steps(sound: EventAudio) -> void:
	sound.reset()
	sound.beats.reached.emit(1, &"land", 0)
	var landing := sound.latest
	for step in range(1, 7):
		sound.beats.reached.emit(2, &"step", step)
	var taps := sound.voices.filter(func(v: Pool.Voice): return v.playing and v.stream == EventAudio.STEP)
	_check.call(taps.size() == 2 and sound.latest.step == 6 and landing.playing and landing.stream == EventAudio.LAND,
		"密集脚步最多两路，保留最后一步和落骰尾音")
	sound.reset()


func _test_claw_overlap(sound: EventAudio) -> void:
	# 快速推进多轮攻防时，落骰和命中尾音可能已占满声部。
	for i in Pool.CAPACITY:
		sound.beats.reached.emit(i + 1, &"impact" if i % 3 == 2 else &"land", 0)
	sound.beats.reached.emit(7, &"claw", 0)
	var windup := sound.latest
	sound.beats.reached.emit(7, &"clawHit", 0)
	_check.call(windup != sound.latest and windup.playing and windup.stream == EventAudio.CLAW_WINDUP
		and sound.latest.stream == EventAudio.CLAW_LAND, "满池时探爪与落爪仍能衔接，不截断破风声")
	sound.reset()


func _test_duck(main: Node) -> void:
	var audio = main.audio
	var music = audio.battle_music
	var sound = audio.event_audio
	var bus := AudioServer.get_bus_index(&"Music")
	var gain := AudioServer.get_bus_volume_db(bus)
	audio.reset_events()
	music.reset()
	music.stream = music.BOSS_TRACKS[0]
	music.present(true)
	music._process(0.1)
	var track: AudioStreamPlayback = music.get_stream_playback()
	var level: float = music.volume_db
	var dragon := {"type":"battleDamage","targetSide":"a","amount":8,"abilitySource":"dragon"}
	var queue := Queue.new()
	queue.enqueue([dragon.merged({"id":1}), dragon.merged({"id":2}), dragon.merged({"id":3, "amount":0}, true)])
	queue.advance(139)
	sound.beats.present(queue, "player1", "a")
	_check.call(is_equal_approx(music.volume_db, level) and sound.latest != null
		and sound.latest.cue == &"claw" and sound.latest.stream == sound.CLAW_WINDUP, "探爪只响破风声，不压低配乐")
	queue.advance(1)
	sound.beats.present(queue, "player1", "a")
	_check.call(sound.latest.cue == &"clawHit" and sound.latest.stream == sound.CLAW_LAND and is_equal_approx(music.volume_db, level - 3),
		"落爪正伤与战斗配乐下降 3 dB 同步")
	music._process(0.12)
	_check.call(music.volume_db > level - 3 and music.volume_db < level, "重击压低逐渐释放")
	queue.advance(560)
	sound.beats.present(queue, "player1", "a")
	_check.call(is_equal_approx(music.volume_db, level - 3), "相邻重击延长包络，不叠加压低")
	audio.set_presentation_rate(0)
	_check.call(is_equal_approx(music.volume_db, level) and sound.paused, "本机暂停恢复音乐增益并冻结短音")
	audio.set_presentation_rate(2)
	queue.advance(560)
	sound.beats.present(queue, "player1", "a")
	_check.call(sound.latest.cue == &"zero" and sound.latest.stream == sound.BLOCK and is_equal_approx(music.volume_db, level),
		"零伤只给中性提示，不触发重击或压低")
	music.duck()
	music._process(0.25)
	_check.call(is_equal_approx(music.volume_db, level) and is_equal_approx(AudioServer.get_bus_volume_db(bus), gain)
		and music.get_stream_playback() == track and music.pitch_scale == 1.0, "压低结束完全恢复，不调用户音量、音高或播放位置")
	music.duck()
	audio.reset_events()
	_check.call(is_equal_approx(music.volume_db, level) and not sound.playing(), "离房或跳过时同时撤销压低与尾音")
	music.reset()
	audio.set_presentation_rate(main._presentation_rate)
