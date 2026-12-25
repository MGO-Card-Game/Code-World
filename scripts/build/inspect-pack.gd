extends SceneTree

## 从包外用 --main-pack 启动。DirAccess 保留原始条目，包含不在资源浏览器里的证书。
var files := {}
var redirects := {}
var problems := []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path():
		printerr("Expected an absolute report path")
		quit(1)
		return
	_walk("res://")
	var logical := []
	var generated := {}
	for path: String in files:
		if path.ends_with(".remap") or path.ends_with(".import"):
			var config := ConfigFile.new()
			if config.load("res://" + path) != OK or not config.has_section("remap"):
				problems.append("Invalid resource mapping: " + path)
				continue
			var targets := []
			for key in config.get_section_keys("remap"):
				if key == "path" or key.begins_with("path."):
					var to: String = config.get_value("remap", key)
					if not to.begins_with("res://") or not files.has(to.trim_prefix("res://")):
						problems.append("Missing mapping target: %s -> %s" % [path, to])
					elif path.ends_with(".gd.remap") and to != "res://" + path.get_basename() + "c":
						problems.append("Wrong compiled script: %s -> %s" % [path, to])
					targets.append(to)
					generated[to.trim_prefix("res://")] = true
			if targets.is_empty(): problems.append("Empty resource mapping: " + path)
			redirects[path] = targets
			logical.append(path.get_basename())
	for path: String in files:
		if path in redirects or path in generated: continue
		if path in ["project.binary", "icudt_godot.dat", ".godot/global_script_class_cache.cfg", ".godot/uid_cache.bin"]: continue
		logical.append(path)
	logical.sort()
	var autoloads := {}
	for prop in ProjectSettings.get_property_list():
		if prop.name.begins_with("autoload/"):
			autoloads[prop.name] = ProjectSettings.get_setting(prop.name)
	var hashes := {}
	for path: String in logical:
		if path.begins_with("data/"):
			hashes[path] = FileAccess.get_sha256("res://" + path)
	var report := {"resources":logical, "files":files.keys(), "redirects":redirects,
		"mainScene":ProjectSettings.get_setting("application/run/main_scene", ""),
		"autoloads":autoloads, "hashes":hashes, "problems":problems}
	var output := FileAccess.open(args[0], FileAccess.WRITE)
	if output == null:
		printerr("Cannot write " + args[0])
		quit(1)
		return
	output.store_line(JSON.stringify(report, "  "))
	output.close()
	if not problems.is_empty():
		printerr("Pack inspection failed: ", problems)
		quit(1)
		return
	print("Pack inventory PASS: %d resources, %d files" % [logical.size(), files.size()])
	quit()


func _walk(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		problems.append("Cannot enumerate " + folder)
		return
	dir.include_hidden = true
	for name in dir.get_files():
		files[folder.path_join(name).trim_prefix("res://")] = true
	for name in dir.get_directories():
		_walk(folder.path_join(name))
