extends RefCounted

const PATH := "res://data/rules_data.json"
static var _rules: Dictionary


static func load_rules() -> Dictionary:
	if _rules.is_empty():
		var loaded: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if loaded is not Dictionary or loaded.get("schemaVersion") != 1:
			push_error("Invalid rule data: " + PATH)
			return {}
		_freeze(loaded)
		_rules = loaded
	return _rules


static func _freeze(value: Variant) -> void:
	if value is Dictionary or value is Array:
		for item in (value.values() if value is Dictionary else value):
			_freeze(item)
		value.make_read_only()
