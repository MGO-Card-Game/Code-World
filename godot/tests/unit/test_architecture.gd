extends RefCounted

## 只读 res://。先检查部署边界，再检查演出、音频和各界面的依赖方向。
const GAME_CLIENT := "scripts/client/net/game_client.gd"
const SERVER_SCENE := "scenes/room_server.tscn"
const MAIN_SCENE := "scenes/main.tscn"
const DEBUG_LOADS := {
	GAME_CLIENT: "scripts/debug/local_debug_game.gd",
	"scripts/client/ui/lobby/local_game_menu.gd": "scripts/debug/local_debug_panel.gd",
}
# 只有检视页和地图事件复用其他业务界面，反向引用会形成循环。
const UI_DEPENDENCIES := {
	"inspect": ["board", "battle"],
	"map_event": ["overlays"],
	"board": [], "battle": [], "lobby": [], "overlays": [], "shop": [], "trade": [],
}
const UI_SCENES := {
	"scenes/battle_panel.tscn": "battle",
	"scenes/inspect_overlay.tscn": "inspect",
	"scenes/lobby_drawer.tscn": "lobby",
}
# 逐个识别注释、完整字符串和标识符。字符串内部的伪调用和 # 不能变成代码。
var _lex := RegEx.create_from_string(r"""(?s)#[^\n]*|"{3}(?:\\.|.)*?"{3}|'{3}(?:\\.|.)*?'{3}|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|[a-zA-Z_]\w*|[^\s]""")
var _external := RegEx.create_from_string(r'^\s*\[ext_resource\b[^\]]*\bpath\s*=\s*"([^"]+)"')
var _audio_node := RegEx.create_from_string(r'^\s*\[node\b[^\]]*\btype\s*=\s*"AudioStreamPlayer(?:2D|3D)?"')
var _check: Callable


func _init(check: Callable) -> void:
	_check = check


func run() -> void:
	_examples()
	var sources := {}
	_collect("", sources)
	var errors := _scan(sources)
	for message in errors:
		printerr(message)
	_check.call(errors.is_empty(), "资源与脚本依赖遵守端侧和表现层边界")
	_check.call(_valid_project(FileAccess.get_file_as_string("res://project.godot"))
		and sources.has(MAIN_SCENE) and sources.has(SERVER_SCENE) and sources.has(GAME_CLIENT),
		"project.godot 的启动场景、GameClient 和房间服入口完整")
	print("Architecture: %d files, %d violations" % [sources.size(), errors.size()])


static func _valid_project(text: String) -> bool:
	var config := ConfigFile.new()
	return config.parse(text) == OK and config.has_section("autoload") \
		and config.get_section_keys("autoload") == PackedStringArray(["GameClient"]) \
		and config.get_value("application", "run/main_scene", "") == "res://" + MAIN_SCENE \
		and config.get_value("autoload", "GameClient", "") == "*res://" + GAME_CLIENT


func _collect(folder: String, files: Dictionary) -> void:
	var path := "res://" + folder
	for name in DirAccess.get_files_at(path):
		if name.get_extension() in ["gd", "tscn", "tres"]:
			files[folder + name] = FileAccess.get_file_as_string(path + name)
	for child in DirAccess.get_directories_at(path):
		if not child.begins_with(".") and folder + child != "tests":
			_collect(folder + child + "/", files)


static func _role(path: String) -> String:
	if path.begins_with("tests/"): return "test"
	if path.begins_with("scripts/debug/"): return "debug"
	if path.begins_with("scripts/server/") or path == SERVER_SCENE: return "server"
	if path.begins_with("scripts/shared/rules/"): return "rules"
	if path.begins_with("scripts/shared/data/") or path in ["data/rules_data.json", "data/content_catalog.json"]: return "data"
	if path.begins_with("scripts/shared/"): return "shared"
	if path.begins_with("scripts/client/playback/"): return "playback"
	if path.begins_with("scripts/client/audio/"): return "audio"
	if path in UI_SCENES: return UI_SCENES[path]
	if path.begins_with("scripts/client/ui/"):
		var area := path.trim_prefix("scripts/client/ui/").get_slice("/", 0)
		return area if area in UI_DEPENDENCIES or area in ["art", "common", "effects"] else "unknown"
	if path.begins_with("assets/") or path.begins_with("shaders/"): return "asset"
	if path.begins_with("scripts/") and not path.begins_with("scripts/client/"): return "unknown"
	return "client"


static func _is_ui(path: String) -> bool:
	return path.begins_with("scripts/client/ui/") or path in UI_SCENES


static func _violation(source: String, target: String, kind: String) -> String:
	var a := _role(source)
	var b := _role(target)
	if b == "unknown": return "脚本没有明确的目录归属"
	if b == "test": return "正式工程不能引用测试"
	if b == "debug" and a != "debug":
		if kind == "load" and DEBUG_LOADS.get(source) == target: return ""
		return "调试代码仅允许从指定的开发入口动态加载"
	if a == "server" and b not in ["server", "shared", "rules", "data"]:
		return "房间服只能访问服务端和共用层"
	if a == "shared" and b not in ["shared", "rules", "data"]:
		return "共用会话与协议不能依赖端侧代码或素材"
	if (a == "rules" and b not in ["rules", "data"]) or (a == "data" and b != "data"):
		return "规则和数据不能反向依赖上层"
	if b == "server" and a != "server": return "客户端不能引用独立房间服"
	if _is_ui(source) and target.begins_with("assets/audio/"):
		return "界面只报告演出拍点，音源由音频层加载"
	if a == "playback" and b not in ["playback", "data"]: return "播放时序不能依赖界面、音频或网络"
	if a == "audio" and b not in ["audio", "playback", "asset", "data"]: return "音频不能依赖界面"
	if a in UI_DEPENDENCIES:
		if target == GAME_CLIENT: return "界面通过主场景注入的回调派发动作"
		if b == "audio": return "界面不直接控制音频"
		if b in UI_DEPENDENCIES and b != a and b not in UI_DEPENDENCIES[a]:
			return "业务界面不能反向或跨域引用"
	if a == "effects" and b not in ["effects", "common", "art", "playback", "asset", "data"]:
		return "演出特效不能依赖业务界面"
	if a == "art" and b not in ["art", "asset", "data"]: return "美术层不能依赖控件或业务"
	if a == "common" and b not in ["common", "art", "playback", "asset", "data"]: return "通用控件不能依赖业务"
	return ""


## 先建立全局类索引，再检查继承、类型标注、构造及静态调用，避免依赖扫描顺序。
func _scan(files: Dictionary) -> Array[String]:
	var classes := {"GameClient":GAME_CLIENT}
	var edges := []
	var errors: Array[String] = []
	for path: String in files:
		if _role(path) == "unknown":
			errors.append("%s:1 脚本没有明确的目录归属" % path)
		if path.ends_with(".gd"):
			_parse_script(path, files[path], classes, edges)
		else:
			var lines: PackedStringArray = files[path].split("\n")
			for i in lines.size():
				if _is_ui(path) and _audio_node.search(lines[i]):
					errors.append("%s:%d 界面不能直接放置播放器" % [path, i + 1])
				var found := _external.search(lines[i])
				if found: edges.append([path, i + 1, "ext_resource", found.get_string(1)])
	for edge: Array in edges:
		var source: String = edge[0]
		var target: String = edge[3]
		if edge[2] == "identifier":
			if _is_ui(source) and target in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D", "AudioServer"]:
				errors.append("%s:%d 界面不能直接使用 %s" % [source, edge[1], target])
			if not classes.has(target): continue
			target = classes[target]
			if target == source: continue
		else:
			if target.begins_with("uid://"):
				target = ResourceUID.get_id_path(ResourceUID.text_to_id(target))
			if not target.begins_with("res://"):
				target = ("res://" + source).get_base_dir().path_join(target)
			target = target.simplify_path().trim_prefix("res://")
		var reason := _violation(source, target, edge[2])
		if not reason.is_empty():
			errors.append("%s:%d -> %s (%s) %s" % [source, edge[1], target, edge[2], reason])
	return errors


func _parse_script(path: String, code: String, classes: Dictionary, edges: Array) -> void:
	var previous := ""
	var prior := ""
	var cursor := 0
	var line := 1
	for token in _lex.search_all(code):
		line += code.substr(cursor, token.get_start() - cursor).count("\n")
		cursor = token.get_end()
		var word := token.get_string()
		if word.begins_with("#"): continue
		if word.begins_with('"') or word.begins_with("'"):
			var value := word.substr(1, word.length() - 2).c_unescape()
			if previous == "extends":
				edges.append([path, line, "extends", value])
			elif previous == "(" and prior in ["load", "preload"]:
				edges.append([path, line, prior, value])
			elif previous == "(" and prior in ["get_node", "get_node_or_null"] and value == "/root/GameClient":
				edges.append([path, line, "identifier", "GameClient"])
			line += word.count("\n")
			word = "string"
		elif previous == "class_name":
			classes[word] = path
		elif previous != "." and word.is_valid_identifier():
			edges.append([path, line, "identifier", word])
		prior = previous
		previous = word


func _examples() -> void:
	var rule := "scripts/shared/rules/example.gd"
	var ui := "scripts/client/ui/board/example.gd"
	var debug := 'load("res://scripts/debug/local_debug_game.gd")'
	var samples := {
		"界面脚本必须归类": {"scripts/client/ui/misplaced.gd":"extends Control"},
		"公共选择器不能加载交易面板": {"scripts/client/ui/common/item_choices.gd":'const X = preload("../trade/trade_side.gd")'},
		"美术不能反向加载控件": {"scripts/client/ui/art/shop_art.gd":'const X = preload("../common/item_choices.gd")'},
		"特效不能加载战斗场景": {"scripts/client/ui/effects/scroll_cast.gd":'const X = preload("res://scenes/battle_panel.tscn")'},
		"落骰音效不能加载骰面": {"scripts/client/audio/event_audio.gd":'const X = preload("../ui/common/roll_face.gd")'},
		"播放时序不能加载音频": {"scripts/client/playback/event_queue.gd":'const X = preload("../audio/event_audio.gd")'},
		"棋盘不能直接查找单例": {ui:'var client = get_node("/root/GameClient")'},
		"弹层不能直接派发客户端动作": {"scripts/client/ui/overlays/example.gd":"func submit(): GameClient.dispatch({})"},
		"发牌不再创建内置播放器": {"scripts/client/ui/effects/opening_deal.gd":"var sound = AudioStreamPlayer.new()"},
		"界面不再直接加载音源": {ui:'const Sound = preload("res://assets/audio/your_turn.wav")'},
		"界面不能自行静音总线": {ui:'AudioServer.set_bus_mute(0, true)'},
		"界面场景不能绕过音频层": {"scenes/battle_panel.tscn":'[node name="Local" type="AudioStreamPlayer2D" parent="."]'},
		"界面不能控制音频": {ui:'const X = preload("../../audio/event_audio.gd")'},
		"棋盘不能反向引用检视": {ui:'const X = preload("../inspect/inspect_overlay.gd")'},
		"战斗不能反向引用检视": {"scripts/client/ui/battle/battle_panel.gd":'const X = preload("res://scenes/inspect_overlay.tscn")'},
		"弹层不能反向引用地图事件": {"scripts/client/ui/overlays/phase_overlay_router.gd":'const X = preload("../map_event/map_event_overlay.gd")'},
		"共用层越界和相对路径": {rule:'const X = preload("../../client/ui/board/example.gd")'},
		"共用会话不能依赖房间服": {"scripts/shared/session/example.gd":'const X = preload("res://scripts/server/room_host.gd")'},
		"共用协议不能依赖客户端": {"scripts/shared/net/example.gd":'const X = preload("res://scripts/client/net/game_client.gd")'},
		"规则不能依赖会话": {rule:'const X = preload("../session/local_game.gd")'},
		"规则不能依赖协议": {rule:'const X = preload("../net/room_protocol.gd")'},
		"客户端不能加载房间服": {ui:'const X = preload("res://scripts/server/room_host.gd")'},
		"房间服不能加载本机房主": {"scripts/server/example.gd":'const X = preload("../client/session/local_host.gd")'},
		"未指定脚本归属": {"scripts/unknown/example.gd":"extends Node"},
		"房间服场景携带美术": {SERVER_SCENE:'[ext_resource type="Texture2D" path="res://assets/a.png" id="1"]'},
		"调试入口不能静态加载": {GAME_CLIENT:"pre" + debug},
		"动态加载不能绕过入口": {ui:debug},
		"脚本路径继承": {rule:"extends 'res://scripts/client/net/game_client.gd'"},
		"跨层类型标注": {rule:"var view: Array[SampleView]", ui:"class_name SampleView"},
		"跨层构造": {rule:"var view = SampleView.new()", ui:"class_name SampleView"},
		"跨层继承": {rule:"extends SampleView", ui:"class_name SampleView"},
		"自动加载节点": {rule:'var c = get_node("/root/GameClient")'},
		"公共数据跨层加载": {"scripts/shared/data/sample.gd":'var v = load("res://scenes/main.tscn")'},
		"时序不能引用 UI": {"scripts/client/playback/visual_state.gd":'var a = load("res://scripts/client/ui/common/roll_face.gd")'},
		"公共控件不能反向引用商店": {"scripts/client/ui/common/scroll_card.gd":'var a = preload("res://scripts/client/ui/shop/shop_card.gd")'},
	}
	for label in samples:
		_check.call(_scan(samples[label]).size() == 1, "架构反例 " + label)
	var ok := {GAME_CLIENT:debug, ui:'class_name SampleView\n# AudioServer\nvar note = "AudioStreamPlayer.new()"',
		"scripts/client/audio/event_audio.gd":"var voice = AudioStreamPlayer.new()",
		"scripts/client/ui/effects/sample.gd":'const Card = preload("../common/scroll_card.gd")',
		"scripts/client/ui/inspect/sample.gd":'const Board = preload("../board/example.gd")',
		"scripts/client/ui/map_event/sample.gd":'const Router = preload("../overlays/phase_overlay_router.gd")',
		rule:"extends \"./state.gd\"\n# SampleView.new()\nvar text = 'preload(\"res://scripts/client/ui/board/example.gd\") # SampleView'"}
	_check.call(_scan(ok).is_empty(), "允许规则内部依赖、界面单向复用和开发入口动态加载，忽略注释与字符串")
	var failure := _scan({rule:'# comment\nvar b = preload(\n  "../../client/ui/board/example.gd")'})
	_check.call(failure.size() == 1 and failure[0].begins_with(rule + ":3 -> " + ui), "错误包含来源、行号和归一化路径")
	var config := '[application]\nrun/main_scene="res://%s"\n[autoload]\nGameClient="*res://%s"\n' % [MAIN_SCENE, GAME_CLIENT]
	_check.call(_valid_project(config) and not _valid_project(config.replace(MAIN_SCENE, SERVER_SCENE))
		and not _valid_project(config + 'Probe="*res://tests/probe.gd"'), "拒绝错误的入口和遗留导出探针")
