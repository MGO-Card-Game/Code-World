extends "res://tests/run_solo_debug_smoke.gd"

## 只使用开发版离线双人，传入 --captures=<目录> 保存主场景实机截图。
const DebugTests = preload("res://tests/test_local_debug.gd")
var captures := ""
var checks := 0


func _play() -> void:
	var suite := DebugTests.new(_check, main, client)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captures="):
			captures = arg.trim_prefix("--captures=")
	if not captures.is_empty():
		if DirAccess.make_dir_recursive_absolute(captures) != OK:
			failure = "无法创建截图目录"
			return
		suite.capture = _snapshot
	main.lobby_panel.show_dev_tools = false
	main.set_process(false)
	await suite.run()
	main.set_process(true)
	print("WO15 local debug: %d checks, %s" % [checks, "PASS" if failure.is_empty() else failure])


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		print("FAIL: ", label)
		if failure.is_empty():
			failure = label


func _snapshot(label: String) -> void:
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(captures.path_join(label + ".png")) != OK:
		failure = "无法保存截图 " + label
