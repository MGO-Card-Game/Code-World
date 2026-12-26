extends "res://tests/support/client_scene_case.gd"

const Sim = preload("res://tests/support/room_simulation.gd")
const Settings = preload("res://scripts/client/ui/lobby/settings_panel.gd")


func run() -> void:
	var panel: Settings = main.settings
	var before := client.load_settings()
	var player_name := client.load_player_name()
	var old_speed := client.load_fast_playback()
	var processing: bool = main.is_processing()
	main.set_process(false)
	await _settle()
	var confirmations := []
	var watch := func(id: int, cue: StringName, step: int) -> void: confirmations.append([id, cue, step])
	main.audio.event_audio.beats.reached.connect(watch)
	Pointer.hover_at(window, main.lobby_settings.get_global_rect().get_center())
	check.call(confirmations.is_empty(), "悬停不预告操作生效")
	Pointer.click_button(main.lobby_settings)
	await _settle()
	check.call(panel.sliders.master.has_focus() and not panel.sliders.master.has_focus(true),
		"鼠标打开设置时可直接调节音量，不显示焦点框")
	main._open_settings(main.lobby_settings)
	check.call(panel.is_visible_in_tree() and panel.sliders.master.has_focus()
		and main.get_global_rect().encloses(panel.frame.get_global_rect()), "大厅设置居中且可键盘操作")
	check.call(panel.sliders.master.value == 100 and panel.sliders.music.value == 0 and panel.sliders.sfx.value == 0,
		"旧静音偏好在两条分轨均显示为零")
	var music := AudioServer.get_bus_index(&"Music")
	var effects := AudioServer.get_bus_index(&"SFX")
	check.call(AudioServer.is_bus_mute(music) and AudioServer.is_bus_mute(effects)
		and main.audio.event_audio.muted, "旧档静音在两条总线上生效")
	_key(KEY_LEFT)
	main.audio.event_audio.beats.reached.disconnect(watch)
	check.call(confirmations.size() == 1 and confirmations[0].slice(0, 2) == [0, &"confirm"]
		and not main.audio.event_audio.playing(), "只为真正打开设置报告一次本地确认，重复打开和调节不提示")
	check.call(panel.sliders.master.value == 99 and _gain("Master", 0.99), "方向键调整总音量")
	Pointer.click_at(window, panel.sliders.music.get_global_rect().get_center())
	var previews := []
	panel.preview_requested.connect(func() -> void: previews.append(main.audio.preview.playing), CONNECT_ONE_SHOT)
	panel.sliders.sfx.value = 35
	check.call(_gain("Music", 0.5) and _gain("SFX", 0.35) and not main.audio.event_audio.muted
		and main.lobby_panel.music_button.text == "开" and main.lobby_panel.mute_button.text == "开",
		"分轨即时调节并与大厅快捷开关同步")
	await main.get_tree().create_timer(0.32).timeout
	check.call(previews == [true] and main.audio.preview.bus == &"SFX"
		and client.load_settings().sfx == 35, "音效试听独立，停下自动保存")
	check.call(not AudioServer.is_bus_mute(music) and not AudioServer.is_bus_mute(effects), "拖回正音量时两轨恢复")
	var theme: AudioStreamPlayback = main.audio.lobby_music.get_stream_playback()
	panel.sliders.sfx.value = 0
	panel.preview_requested.emit()
	check.call(AudioServer.is_bus_mute(effects) and not AudioServer.is_bus_mute(music) and _gain("SFX", 0.35)
		and main.audio.event_audio.muted and not main.audio.preview.playing and main.audio.campfire.stream_paused,
		"音效归零保留原增益，预听和篝火静默，不影响音乐")
	panel.sliders.music.value = 0
	check.call(AudioServer.is_bus_mute(music) and _gain("Music", 0.5) and main.audio.lobby_music.stream_paused,
		"音乐归零保留原增益和循环进度")
	panel.sliders.sfx.value = 35
	panel.sliders.music.value = 50
	check.call(main.audio.lobby_music.get_stream_playback() == theme and not main.audio.lobby_music.stream_paused
		and not AudioServer.is_bus_mute(effects) and not AudioServer.is_bus_mute(music), "恢复双轨原位续播")
	var master := AudioServer.get_bus_index("Master")
	window.focus_entered.emit()
	var old_size := window.size
	window.size = Vector2i(1280, 720)
	await _settle()
	Pointer.click_button(panel.switches.integer_scale)
	check.call(panel.switches.integer_scale.button_pressed and client.load_settings().integer_scale
		and window.content_scale_stretch == Window.CONTENT_SCALE_STRETCH_INTEGER, "开启并保存整倍缩放")
	window.size = Vector2i(800, 500)
	main._process(0.0)
	check.call(window.content_scale_stretch == Window.CONTENT_SCALE_STRETCH_FRACTIONAL
		and client.load_settings().integer_scale, "过小窗口临时缩小，不覆盖整倍偏好")
	window.size = old_size
	main._process(0.0)
	Pointer.click_button(panel.switches.mute_unfocused)
	window.focus_exited.emit()
	panel.preview_requested.emit()
	check.call(AudioServer.is_bus_mute(master) and client.load_settings().music == 50 and not main.audio.preview.playing
		and main.audio.event_audio.muted and not AudioServer.is_bus_mute(effects), "失焦仅临时静音，禁止开始预听")
	window.focus_entered.emit()
	check.call(not AudioServer.is_bus_mute(master) and _gain("SFX", 0.35), "重新聚焦恢复原音量")
	panel.sliders.master.value = 0
	window.focus_exited.emit()
	window.focus_entered.emit()
	check.call(AudioServer.is_bus_mute(master) and main.audio.event_audio.muted and not main.audio.preview.playing,
		"主动静音时重新聚焦仍保持静音")
	panel.sliders.master.value = 80
	panel.sliders.music.value = 0
	Pointer.click_button(main.lobby_panel.local_button)
	check.call(panel.visible and not main.game_panel.visible, "设置遮挡下层点击")
	_key(KEY_ESCAPE)
	check.call(not panel.visible and main.lobby_settings.has_focus(true) and client.load_settings().master == 80
		and client.load_music_muted(), "Esc 收起后立即保存并还原焦点")
	Pointer.click_button(main.lobby_panel.music_button)
	check.call(panel.sliders.music.value == 50 and _gain("Music", 0.5), "快捷开关恢复上次非零音量")
	Pointer.click_button(main.lobby_settings)
	await _settle()
	Pointer.click_button(panel.defaults)
	check.call(_gain("Master", 1.0) and _gain("Music", 1.0) and _gain("SFX", 1.0)
		and not panel.switches.mute_unfocused.button_pressed and not client.load_settings().mute_unfocused
		and not panel.switches.integer_scale.button_pressed and not client.load_settings().integer_scale
		and window.content_scale_stretch == Window.CONTENT_SCALE_STRETCH_FRACTIONAL
		and client.load_fast_playback() == old_speed and client.load_player_name() == player_name,
		"恢复默认不变更昵称和倍速")
	Pointer.click_button(panel.done)
	check.call(not panel.visible and main.lobby_settings.has_focus() and not main.lobby_settings.has_focus(true),
		"鼠标点完成返回大厅，设置入口不显示焦点框")
	check.call(_cue_matches(0, &"confirm", main.audio.event_audio.CONFIRM), "设置完成按钮播放本地确认声")

	client.start_local_game(108)
	await _settle()
	Pointer.click_button(main.game_menu)
	await _settle()
	check.call(main.local_menu.resume.has_focus() and main.local_menu.restart.accessibility_description.contains("丢失本局进度")
		and main.local_menu.leave.accessibility_description.contains("丢失本局进度"), "暂停默认继续，两个放弃进度的操作均有说明")
	Pointer.click_button(main.local_menu.settings)
	check.call(main.audio.event_audio.paused and _cue_matches(0, &"confirm", main.audio.event_audio.CONFIRM)
		and not main.audio.event_audio.latest.stream_paused, "暂停菜单打开设置仍可听到确认声")
	var remaining: float = main.playback.queue.remaining_ms()
	main._process(0.1)
	check.call(panel.visible and main.local_menu.visible and main.playback.queue.remaining_ms() == remaining,
		"本机设置沿用暂停状态")
	_key(KEY_ESCAPE)
	check.call(not panel.visible and main.local_menu.settings.has_focus() and main.local_menu.visible,
		"从设置返回本机暂停菜单")
	main._on_leave_room()

	var sim := Sim.new()
	sim.open(2)
	client._handle_message(JSON.parse_string(sim.packets.b.get_string_from_utf8()))
	await _settle()
	var snapshot := client.room.duplicate(true)
	Pointer.click_button(main.game_menu)
	check.call(main.room_settings.has_focus() and main.room_leave.accessibility_description.contains("其他旅者可继续"),
		"房间菜单先聚焦设置，离开前说明对其他人的影响")
	_key(KEY_TAB)
	check.call(main.room_leave.has_focus(), "Tab 从设置到离开")
	_key(KEY_TAB)
	check.call(main.room_settings.has_focus() and client.room == snapshot, "Tab 留在房间菜单内，不穿透棋盘")
	Pointer.click_button(main.room_settings)
	remaining = main.playback.queue.remaining_ms()
	main._process(0.05)
	_key(KEY_TAB)
	check.call(panel.visible and not main.room_actions.visible and main.playback.queue.remaining_ms() < remaining
		and panel.is_ancestor_of(window.gui_get_focus_owner()), "联机设置保留播放进度，焦点不穿透")
	_key(KEY_ESCAPE)
	check.call(not panel.visible and main.game_menu.has_focus() and client.room == snapshot
		and main.playback.is_playing(), "联机关闭设置不跳过演出或发送指令")
	Pointer.click_button(main.game_menu)
	Pointer.click_button(main.room_settings)
	main._on_leave_room()
	check.call(not panel.visible and main.lobby_settings.is_visible_in_tree(), "离房关闭设置并还原大厅入口")
	main._on_mute_toggled(before.muted, before.music_muted)
	main.set_process(processing)


func _gain(bus: String, expected: float) -> bool:
	return is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))), expected)
