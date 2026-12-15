extends "res://tests/scene_smoke.gd"

## 只使用开发版离线双人，传入 --captures=<目录> 保存主场景实机截图。
const DebugTests = preload("res://tests/test_local_debug.gd")


func _play() -> void:
	var suite := DebugTests.new(_check, main, client)
	if not captures.is_empty():
		suite.capture = _snapshot
	main.set_process(false)
	await suite.run()
	main.set_process(true)
	print("WO15 local debug: %d checks, %s" % [checks, "PASS" if failure.is_empty() else failure])
