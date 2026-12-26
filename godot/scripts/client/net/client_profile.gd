extends RefCounted

## 每个客户端只持有自己的档案路径。读写前重新加载，保留其他偏好、旧版字段和回座身份。
const IDENTITY_PATH := "user://dicebound_identity.cfg"

var path: String


static func resolve_path(option: String, env_profile: String) -> String:
	var invalid := RegEx.create_from_string(r'[\x00-\x1f<>:"/\\|?*]')
	for value in [option, env_profile]:
		var profile := invalid.sub(value, "", true).strip_edges().lstrip(". ").rstrip(". ")
		if not profile.is_empty():
			return "user://dicebound_identity_%s.cfg" % profile
	return IDENTITY_PATH


func load_player_name() -> String:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return ""
	return str(config.get_value("identity", "player_name", ""))


func save_player_name(value: String) -> String:
	var normalized := value.strip_edges().substr(0, 16)
	var player_name := normalized if not normalized.is_empty() else "无名旅者"
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("identity", "player_name", player_name)
	if str(config.get_value("identity", "player_token", "")).is_empty():
		config.set_value("identity", "player_token", _generate_token())
	config.save(path)
	return player_name


func load_or_create_token(player_name: String) -> String:
	var config := ConfigFile.new()
	config.load(path)
	var token := str(config.get_value("identity", "player_token", ""))
	if not token.is_empty():
		return token
	token = _generate_token()
	config.set_value("identity", "player_token", token)
	config.set_value("identity", "player_name", player_name)
	config.save(path)
	return token


func _generate_token() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	var hex := ""
	for value in bytes:
		hex += "%02x" % value
	return "%s-%s-%s-%s-%s" % [
		hex.substr(0, 8),
		hex.substr(8, 4),
		hex.substr(12, 4),
		hex.substr(16, 4),
		hex.substr(20, 12),
	]


func save_muted(muted: bool, music_muted: bool) -> void:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("audio", "muted", muted)
	config.set_value("audio", "music_muted", music_muted)
	config.save(path)


## 音乐和音效保留上一次非零音量，沿用大厅的静音开关和旧档案。
func load_settings() -> Dictionary:
	var config := ConfigFile.new()
	config.load(path)
	var muted := bool(config.get_value("audio", "muted", false))
	var settings := {
		"muted": muted, "music_muted": bool(config.get_value("audio", "music_muted", muted)),
		"mute_unfocused": bool(config.get_value("audio", "mute_unfocused", false)),
		"fullscreen": bool(config.get_value("display", "fullscreen", false)),
		"integer_scale": bool(config.get_value("display", "integer_scale", false)),
	}
	for key: String in ["master", "music", "sfx"]:
		var value: Variant = config.get_value("audio", key, 100)
		settings[key] = clampi(int(value), 0 if key == "master" else 1, 100) if value is int or value is float else 100
	return settings


func save_settings(settings: Dictionary) -> Error:
	var config := ConfigFile.new()
	var status_code := config.load(path)
	if status_code != OK and status_code != ERR_FILE_NOT_FOUND:
		return status_code
	for key: String in ["master", "music", "sfx", "muted", "music_muted", "mute_unfocused"]:
		config.set_value("audio", key, settings[key])
	config.set_value("display", "fullscreen", settings.fullscreen)
	config.set_value("display", "integer_scale", settings.get("integer_scale", false))
	return config.save(path)


func load_fast_playback() -> bool:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return false
	# 老档案只有战斗倍速。首次切换后统一保存为演出倍速。
	return bool(config.get_value("presentation", "fast_playback", config.get_value("presentation", "fast_battle", false)))


func save_fast_playback(fast: bool) -> void:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("presentation", "fast_playback", fast)
	config.save(path)
