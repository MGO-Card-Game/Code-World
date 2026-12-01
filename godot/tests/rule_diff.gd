extends RefCounted


# The TS canonicalizer sorts object keys and writes mathematically integral
# JSON numbers without a decimal point. Parsed fixture numbers are doubles.
static func _json_numbers(value: Variant) -> Variant:
	if value is Dictionary:
		var result := {}
		for key in value:
			result[key] = _json_numbers(value[key])
		return result
	if value is Array:
		return value.map(_json_numbers)
	if value is int or value is float:
		if absf(value) <= 9007199254740991.0 and floorf(value) == value:
			return int(value)
		var bytes := PackedByteArray()
		bytes.resize(8)
		bytes.encode_double(0, float(value))
		bytes.reverse()
		return "@wo10:n:" + bytes.hex_encode()
	if value is String and value.begins_with("@wo10:"):
		return "@wo10:s:" + value
	return value


static func digest(value: Variant) -> String:
	return JSON.stringify(_json_numbers(value), "", true, true).sha256_text()


static func compare(expected: Variant, actual: Variant, path: String, expected_hash := "") -> String:
	var hash := expected_hash if not expected_hash.is_empty() else digest(expected)
	if hash == digest(actual):
		return ""
	return difference(expected, actual, path)


static func difference(expected: Variant, actual: Variant, path: String) -> String:
	if expected is Dictionary and actual is Dictionary:
		for key: String in expected:
			if not actual.has(key):
				return "%s.%s expected %s, got <missing>" % [path, key, JSON.stringify(expected[key])]
			var mismatch := difference(expected[key], actual[key], path + "." + key)
			if not mismatch.is_empty():
				return mismatch
		for key: String in actual:
			if not expected.has(key):
				return "%s.%s expected <missing>, got %s" % [path, key, JSON.stringify(actual[key])]
		return ""
	if expected is Array and actual is Array:
		if expected.size() != actual.size():
			return "%s.length expected %d, got %d" % [path, expected.size(), actual.size()]
		for i in expected.size():
			var mismatch := difference(expected[i], actual[i], "%s[%d]" % [path,i])
			if not mismatch.is_empty():
				return mismatch
		return ""
	if typeof(expected) == typeof(actual) or (typeof(expected) in [TYPE_INT, TYPE_FLOAT] and typeof(actual) in [TYPE_INT, TYPE_FLOAT]):
		if expected == actual:
			return ""
	return "%s expected %s, got %s" % [path, JSON.stringify(expected), JSON.stringify(actual)]
