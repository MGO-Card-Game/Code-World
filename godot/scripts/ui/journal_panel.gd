class_name JournalPanel
extends PanelContainer

## 冒险手记：房间服按座位裁剪过的 history，最新的在最上面。

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const Playback = preload("res://scripts/anim/playback_controller.gd")

var lines := VBoxContainer.new()
var _empty := Label.new()
var _key: Array = []
var _texts: Array[String] = []


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	heading.add_child(Sprites.icon(Sprites.scaled("scroll", 24)))
	var title := _ink_label("冒险手记", Palette.GOLD_BRIGHT)
	title.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	heading.add_child(title)
	_empty.text = "暂无记录"
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.theme_type_variation = &"HintLabel"
	column.add_child(_empty)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", 2)
	scroll.add_child(lines)


func reset() -> void:
	_key = []
	_show([] as Array[String])


## history 已经是结算后的结果，演出还没播完时先保持原样，免得提前说出结局。
## 换房间或换座位时清空：上一席能看到的内容不能留给下一席。
func set_game_state(state: Dictionary, room: String, viewer: String, playback: Playback) -> void:
	if _key != [room, viewer]:
		_key = [room, viewer]
		_show([] as Array[String])
	if playback.is_playing():
		return
	var texts: Array[String] = []
	for entry: Dictionary in state.get("history", []):
		texts.append(entry.get("text", ""))
	_show(texts)


func texts() -> Array[String]:
	return _texts.duplicate()


func _show(next: Array[String]) -> void:
	if next == _texts:
		return
	_texts = next
	_empty.visible = next.is_empty()
	while lines.get_child_count() > next.size():
		var last := lines.get_child(-1)
		lines.remove_child(last)
		last.queue_free()
	for index in next.size():
		if index == lines.get_child_count():
			var label := _ink_label("", Palette.TEXT)
			label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lines.add_child(label)
		var line: Label = lines.get_child(index)
		line.text = next[index]
		line.add_theme_color_override("font_color", Palette.TEXT if index == 0 else Palette.MUTED)


func _ink_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	return label
