extends "res://tests/support/scene_smoke.gd"

## 使用真实混音线程和临时偏好。只读两声道峰值，不写音频，也不依赖桌面扬声器。
const Audio = preload("res://scripts/client/audio/event_audio.gd")
const Queue = preload("res://scripts/client/playback/event_queue.gd")
const QUIET := 0.0001
const AUDIBLE := 0.01

var _levels := {}


func _measure(label: String, seconds := 0.32) -> float:
	var until := Time.get_ticks_msec() + roundi(seconds * 1000)
	var bus := AudioServer.get_bus_index(&"Master")
	var level := 0.0
	while Time.get_ticks_msec() < until:
		await process_frame
		var left := AudioServer.get_bus_peak_volume_left_db(bus, 0)
		var right := AudioServer.get_bus_peak_volume_right_db(bus, 0)
		level = maxf(level, db_to_linear(maxf(left, right)))
	_levels[label] = level
	return level


## 65 ms 的脚步可能整段落在两次绘制之间。读取混音帧，保持原来的可听阈值。
func _clip_peak(meter: AudioEffectCapture, cue: StringName, duration: float) -> float:
	# 赐福尾音超过半秒，按素材时长留出混音线程结束播放的时间。
	await create_timer(maxf(0.5, duration + 0.15)).timeout
	var count := meter.get_frames_available()
	var level := 0.0
	for frame: Vector2 in meter.get_buffer(count):
		level = maxf(level, maxf(absf(frame.x), absf(frame.y)))
	_levels[cue] = level
	return level


## 场景用例验证何时发声。这里单独检查拍点对应的实际文件和导入后的混音输出。
func _foley(sound: Audio) -> void:
	var files := {
		&"roll":"dice_roll.wav", &"step":"pawn_step.wav", &"trapSet":"trap_set.wav",
		&"guard":"guard.wav", &"absorb":"absorb.wav", &"clawHit":"claw_land.wav",
		&"coin":"coin_pouch.wav", &"heal":"heal.wav", &"chest":"chest_open.wav",
		&"trapSnap":"trap_snap.wav", &"buy":"shop_buy.wav", &"sell":"shop_sell.wav",
		&"confirm":"ui_confirm.wav",
		&"cast":"cast_scroll.wav", &"blessing":"blessing.wav", &"claw":"claw_windup.wav",
		&"defeat":"defeat.wav", &"wheel":"wheel_stop.wav", &"trade":"trade_done.wav",
	}
	main._on_mute_toggled(true, true)
	for cue: StringName in files:
		sound.beats.reached.emit(6, cue, 1 if cue == &"step" else 0)
	_check(await _measure("foley-off", 0.5) <= QUIET and sound.latest == null, "关闭音效后全部拟音静默")
	main._on_mute_toggled(false, true)
	main.audio.set_presentation_rate(2)
	var bus := AudioServer.get_bus_index(&"Master")
	var slot := AudioServer.get_bus_effect_count(bus)
	var meter := AudioEffectCapture.new()
	meter.buffer_length = 2.0
	AudioServer.add_bus_effect(bus, meter)
	for cue: StringName in files:
		meter.clear_buffer()
		sound.beats.reached.emit(7, cue, 1 if cue == &"step" else 0)
		var voice := sound.latest
		_check(voice != null and voice.cue == cue and voice.bus == &"SFX" and voice.pitch_scale == 1.0
			and voice.stream is AudioStreamWAV and voice.stream.mix_rate == 48000
			and voice.stream.resource_path == "res://assets/audio/" + files[cue], "双倍速原调播放 " + files[cue])
		var peak := await _clip_peak(meter, cue, voice.stream.get_length() if voice != null else 0.0)
		_check(peak > AUDIBLE and peak < 1.0 and not sound.playing(), "单次输出有效且按时停止 " + files[cue])
	_check(meter.get_discarded_frames() == 0, "混音测试无溢出丢帧")
	AudioServer.remove_bus_effect(bus, slot)
	main.audio.set_presentation_rate(main._presentation_rate)


func _play() -> void:
	main.set_process(false)
	var audio = main.audio
	var sound: Audio = audio.event_audio
	var muted := "--muted" in OS.get_cmdline_user_args()
	_check(sound.muted == muted and audio.lobby_music.muted == muted, "继承临时档案的两路开关")
	# 先隔离音乐和环境声。新建播放器有意绕开所有音频协调器开关，实测分轨静音。
	main._on_mute_toggled(true, true)
	audio.present_lobby(false)
	await create_timer(0.4).timeout
	var probe := AudioStreamPlayer.new()
	probe.stream = Audio.LAND
	main.add_child(probe)
	for bus: StringName in [&"Music", &"SFX"]:
		probe.bus = bus
		probe.play()
		_check(await _measure(str(bus) + "-off") <= QUIET, "直接接入播放器也服从分轨静音 " + str(bus))
		main._on_mute_toggled(bus != &"SFX", bus != &"Music")
		probe.play()
		_check(await _measure(str(bus) + "-on") > AUDIBLE, "只打开当前总线可听 " + str(bus))
		main._on_mute_toggled(true, true)
		await create_timer(0.16).timeout
	probe.free()
	main._on_mute_toggled(false, true)
	var queue := Queue.new()
	queue.enqueue([{"id":1, "type":"turnStarted", "playerId":"player2"}])
	sound.beats.present(queue, "player1", "")
	_check(await _measure("other-seat") <= QUIET, "非行动席无回合提醒")
	queue.advance(320)
	queue.enqueue([{"id":2, "type":"turnStarted", "playerId":"player1"}])
	sound.beats.present(queue, "player1", "")
	_check(await _measure("my-turn", 0.65) > AUDIBLE, "本席实际响起回合提醒")
	sound.beats.present(queue, "player1", "")
	_check(await _measure("repeat") <= QUIET, "重复状态不重播回合提醒")
	queue.advance(320)
	queue.enqueue([{"id":3, "type":"battleEnded", "outcome":"pvpDecided", "winnerSide":"a"}])
	sound.beats.present(queue, "watcher", "")
	_check(await _measure("spectator") <= QUIET, "旁观者无胜负提示")
	queue.advance(700)
	queue.enqueue([{"id":4, "type":"trapTriggered", "kind":"pitfallTrap", "castCards":[{}], "castCount":1}])
	sound.beats.present(queue, "player1", "")
	_check(await _measure("trap") > AUDIBLE and sound.latest != null and sound.latest.stream == Audio.TRAP_SNAP,
		"踩中陷阱时播放机关触发声")
	sound.beats.present(queue, "player1", "")
	_check(await _measure("trap-repeat") <= QUIET, "重复呈现不重放陷阱触发声")
	main._on_setting_changed("mute_unfocused", true)
	main.get_window().focus_exited.emit()
	audio.play_preview()
	_check(await _measure("blur") <= QUIET, "失焦不启动预听")
	main.get_window().focus_entered.emit()
	audio.play_preview()
	_check(await _measure("preview") > AUDIBLE, "聚焦后恢复预听")
	main._on_setting_changed("master", 0)
	sound.deal_step(5, 0)
	sound.deal_step(5, 0, "PR")
	main._on_setting_changed("master", 100)
	sound.deal_step(5, 0)
	sound.deal_step(5, 0, "PR")
	_check(await _measure("unmute") <= QUIET, "静音期间的滑牌和稀有度不补放")
	sound.deal_step(5, 1, "PR")
	_check(await _measure("reveal", 0.46) > AUDIBLE, "恢复后下一张正面提示播放")
	await _foley(sound)
	audio.reset_events()
	print("Audio buses: ", checks, " checks, peak linear ", JSON.stringify(_levels))
