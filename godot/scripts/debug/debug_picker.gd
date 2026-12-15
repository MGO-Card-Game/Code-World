extends VBoxContainer

## 在面板内筛选，避免长下拉菜单超出最小画布。选中只填入参数，执行另有按钮。
signal chosen(value: Variant)
signal cancelled

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")

var search := LineEdit.new()
var results := ItemList.new()
var _total := Label.new()
var _entries: Array[Dictionary] = []


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	search.clear_button_enabled = true
	search.custom_minimum_size.y = 32
	search.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(search)
	_total.add_theme_color_override("font_color", Palette.MUTED)
	row.add_child(_total)
	var back := Button.new()
	back.text = "返回"
	back.custom_minimum_size.x = 66
	Palette.style_ghost_button(back)
	back.pressed.connect(cancelled.emit)
	row.add_child(back)
	add_child(results)
	results.size_flags_vertical = SIZE_EXPAND_FILL
	results.max_columns = 2
	results.same_column_width = true
	results.fixed_column_width = 240
	results.fixed_icon_size = Vector2i(24, 24)
	results.add_theme_stylebox_override("panel", Palette.flat_box(Palette.FIELD_BG, Palette.BORDER, 2, 6))
	results.add_theme_stylebox_override("selected", Palette.flat_box(Palette.WOOD, Palette.GOLD, 1, 2))
	results.add_theme_constant_override("v_separation", 4)
	results.add_theme_constant_override("icon_margin", 8)
	results.add_theme_color_override("font_color", Palette.TEXT)
	results.add_theme_color_override("font_selected_color", Palette.GOLD_BRIGHT)
	search.text_changed.connect(_filter)
	search.text_submitted.connect(func(_text: String) -> void:
		if results.item_count > 0:
			_choose(0))
	search.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_down") and results.item_count > 0:
			search.accept_event()
			results.grab_focus())
	results.item_activated.connect(_choose)
	results.item_clicked.connect(func(index: int, _pos: Vector2, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			_choose(index))
	hide()


func scrolls() -> void:
	_entries.clear()
	for kind: String in Catalog.load_catalog().scrolls:
		var info := Catalog.scroll_info(kind)
		_entries.append({"value":kind, "label":"%s · %s" % [info.name, info.categoryName],
			"hint":info.description, "icon":Sprites.scroll_badge(info)})
	_open("搜索卷轴名称、类型或代号")


func tiles(map: Dictionary) -> void:
	_entries.clear()
	for tile: Dictionary in map.tiles:
		_entries.append({"value":int(tile.id), "label":tile_label(map, tile), "hint":"仅定位，不结算落点",
			"icon":Sprites.scaled(Sprites.TILE_ICONS.get(tile.type, "quest"), 24)})
	_open("输入编号、格名或地区名")


static func tile_label(map: Dictionary, tile: Dictionary) -> String:
	for region: Dictionary in map.regions:
		if region.id == tile.region:
			return "%02d   %s · %s" % [tile.id, region.name, tile.label]
	return tile.label


func _open(placeholder: String) -> void:
	search.placeholder_text = placeholder
	search.accessibility_name = placeholder
	search.clear()
	_filter("")
	show()
	search.grab_focus()


func _filter(query: String) -> void:
	var term := query.strip_edges()
	results.clear()
	for entry: Dictionary in _entries:
		if entry.value is int and term.is_valid_int():
			if int(term) != entry.value:
				continue
		elif not term.is_empty() and entry.label.findn(term) < 0 and str(entry.value).findn(term) < 0:
			continue
		var index := results.add_item(entry.label, entry.icon)
		results.set_item_metadata(index, entry.value)
		results.set_item_tooltip(index, entry.hint)
	_total.text = "%d / %d" % [results.item_count, _entries.size()] if results.item_count else "没有匹配项"
	if results.item_count > 0:
		results.select(0)
		results.get_v_scroll_bar().value = 0


func _choose(index: int) -> void:
	if visible and index >= 0 and index < results.item_count:
		chosen.emit(results.get_item_metadata(index))
