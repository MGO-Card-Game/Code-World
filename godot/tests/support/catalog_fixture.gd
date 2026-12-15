extends RefCounted

## 直接维护两份 JSON。逐个核对跨表引用，避免加载时的占位图或默认值掩盖漏项。
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
var c := Catalog.load_catalog()
var r := Rules.load_rules()
var check: Callable


func _init(check_fn: Callable) -> void:
	check = check_fn


func _same_ids(ids: Array, expected: Array, label: String) -> void:
	var found := {}
	for id in ids:
		check.call(id not in found and id in expected, label + " 重复或无效 ID " + str(id))
		found[id] = true
	for id in expected:
		check.call(found.has(id), label + " 缺少 " + str(id))
