class_name JournalPanel
extends PanelContainer

## 冒险手记：房间服按座位裁剪过的 history，最新的在最上面。

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")

var lines := VBoxContainer.new()
var _title := _ink_label("冒险手记", Palette.PARCHMENT_CRIMSON)
var _empty := Label.new()
var _key: Array = []
var _texts: Array[String] = []


func _ready() -> void:
	var frame := Palette.parchment_panel(14)
	frame.content_margin_top = 18
	frame.content_margin_bottom = 16
	add_theme_stylebox_override("panel", frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	heading.add_theme_constant_override("separation", 6)
	heading.add_child(Sprites.icon(Sprites.scaled("scroll", 24)))
	_title.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	heading.add_child(_title)
	var rule := ColorRect.new()
	rule.color = Palette.PARCHMENT_RULE
	rule.custom_minimum_size = Vector2(0, 2)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rule)
	_empty.text = "暂无记录"
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.add_theme_color_override("font_color", Palette.PARCHMENT_MUTED)
	_empty.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	column.add_child(_empty)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", 4)
	scroll.add_child(lines)


func _draw() -> void:
	Palette.draw_scroll_rods(self, Rect2(Vector2.ZERO, size))


func reset() -> void:
	_key = []
	_title.text = "冒险手记"
	_show([] as Array[String])


## history 已经是结算后的结果，演出还没播完时先保持原样，免得提前说出结局。
## 换房间或换座位时清空：上一席能看到的内容不能留给下一席。
func set_game_state(state: Dictionary, room: String, viewer: String, playback: Playback) -> void:
	if _key != [room, viewer]:
		reset()
		_key = [room, viewer]
	if playback.is_playing():
		return
	var texts: Array[String] = []
	var current := int(state.get("turn", 0))
	var turn := current
	for entry: Dictionary in state.get("history", []):
		var text: String = entry.get("text", "")
		if text.begins_with("先攻投骰 ") and text.ends_with("先行动。"):
			# 兼容原房主记录，区分棋盘开局与战斗先攻。
			text = "开局掷骰 · " + text.trim_prefix("先攻投骰 ")
		if turn > 0 and _starts_turn(text):
			text = "第 %d 回合 · %s" % [turn, text]
			turn -= 1
		texts.append(text)
	# 长回合的开场记录可能已经超出最近 12 条，此时仍能从手记标题看当前回合。
	_title.text = "冒险手记 · 第 %d 回合" % current if current > 0 and turn == current else "冒险手记"
	_show(texts)


## 座位视图中的历史只有文字，每回合有且仅有一条开局、交接或跳过移动记录。
## 倒序读取当下的完整列表，换席、重连和重复广播都不依赖上一席的本地缓存。
static func _starts_turn(text: String) -> bool:
	return ((text.begins_with("开局掷骰 · ") and text.ends_with("先行动。"))
		or (text.begins_with("轮到") and text.ends_with("行动。"))
		or text.ends_with("影响，本回合跳过移动骰。"))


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
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lines.add_child(label)
		var line: Label = lines.get_child(index)
		line.text = next[index]
		var turn_start := line.text.begins_with("第 ") and line.text.contains(" 回合 · ")
		line.add_theme_color_override("font_color", Palette.PARCHMENT_CRIMSON if turn_start else (Palette.PARCHMENT_INK if index == 0 else Palette.PARCHMENT_MUTED))


func _ink_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	return label
