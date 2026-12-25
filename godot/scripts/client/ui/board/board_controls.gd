extends Control

## 地区名固定居中，右侧三枚棋盘工具与全局菜单、倍速并排。
signal center_changed

const Roster = preload("res://scripts/client/ui/board/roster_panel.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Board = preload("res://scripts/client/ui/board/mountain_board.gd")
const Icons = preload("res://scripts/client/ui/board/board_icons.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")

@onready var region_title: Button = $Region/Title
@onready var region_prev: Button = $Region/Previous
@onready var region_next: Button = $Region/Next
@onready var zoom_out: Button = $View/ZoomOut
@onready var zoom_in: Button = $View/ZoomIn
@onready var overview: Button = $View/Overview
@onready var view_tools: HBoxContainer = $View
@onready var view_toggle: Button = $Actions/ViewToggle
@onready var locate: Button = $Actions/Locate
@onready var focus_toggle: Button = $View/Focus
@onready var journal: Button = $Actions/JournalToggle

var _board: Board
var _roster: Roster
var _idle_style := Palette.kit_box(&"btn_wood_normal", 6, 6, 6, 8, 2)
var _hover_style := Palette.kit_box(&"btn_wood_hover", 6, 6, 6, 8, 2)
var _active_style := Palette.kit_box(&"btn_tab_active", 6, 6, 6, 8, 2)
var _disabled_style := Palette.kit_box(&"btn_disabled", 6, 6, 6, 8, 2)


func _ready() -> void:
	style_tool(zoom_out, "zoom_out", "缩小棋盘")
	style_tool(zoom_in, "zoom_in", "放大棋盘")
	style_tool(overview, "overview", "总览", "还原本区完整环路")
	style_tool(locate, "locate", "定位行动者", "返回行动者所在地区并跟随移动")
	style_tool(focus_toggle, "focus", "专注模式", "隐藏旅者头像")
	style_tool(journal, "journal", "冒险手记", "查看回合数和本席日志")
	style_tool(view_toggle, "view", "视角", "缩放、总览和专注模式")
	view_toggle.toggled.connect(_toggle_view)
	overview.pressed.connect(close_popups)
	focus_toggle.toggled.connect(_focus_changed)
	for button: Button in [$Region/Previous, $Region/Next]:
		Palette.style_map_button(button)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.icon = Icons.get_icon("previous" if button == $Region/Previous else "next")
		button.accessibility_name = button.tooltip_text
	Palette.style_map_button($Region/Title)
	$Region/Title.accessibility_description = $Region/Title.tooltip_text


func style_tool(button: Button, glyph: String, title: String, hint := "") -> void:
	button.custom_minimum_size = Vector2(32, 32)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("normal", _idle_style)
	button.add_theme_stylebox_override("hover", _hover_style)
	button.add_theme_stylebox_override("pressed", _active_style)
	button.add_theme_stylebox_override("hover_pressed", _active_style)
	button.add_theme_stylebox_override("disabled", _disabled_style)
	button.icon = Sprites.scaled("scroll", 24) if glyph == "journal" else Icons.get_icon(glyph)
	_describe(button, title, hint)


func _describe(button: Button, title: String, hint := "") -> void:
	button.accessibility_name = title
	button.accessibility_description = hint
	button.tooltip_text = title if hint.is_empty() else "%s · %s" % [title, hint]


func _focus_changed(on: bool) -> void:
	close_popups()
	focus_toggle.icon = Icons.get_icon("restore" if on else "focus")
	if on:
		_describe(focus_toggle, "退出专注", "恢复旅者头像，或按 Esc")
	else:
		_describe(focus_toggle, "专注模式", "隐藏旅者头像")


func _toggle_view(open: bool) -> void:
	view_tools.visible = open
	_sync()


func close_popups() -> void:
	view_toggle.set_pressed_no_signal(false)
	view_tools.hide()
	view_toggle.focus_next = NodePath("")


func _input(event: InputEvent) -> void:
	if not view_tools.visible or not event is InputEventMouseButton or not event.pressed:
		return
	if not view_tools.get_global_rect().has_point(event.position) and not view_toggle.get_global_rect().has_point(event.position):
		close_popups()


func bind(board: Board, roster: Roster) -> void:
	_roster = roster
	_board = board
	zoom_out.pressed.connect(board.zoom_by.bind(-1))
	zoom_in.pressed.connect(board.zoom_by.bind(1))
	overview.pressed.connect(board.camera.overview)
	locate.pressed.connect(board.locate_actor)
	board.camera.view_changed.connect(_sync)
	_sync()
	focus_toggle.toggled.connect(func(focused: bool) -> void: roster.players_list.visible = not focused)
	focus_toggle.toggled.connect(board.set_focused)
	board.region_changed.connect(func(region_name: String) -> void: region_title.text = region_name)
	board.region_chosen.connect(close_map_tools)
	board.gui_input.connect(_on_ground_input)
	region_prev.pressed.connect(_cycle_region.bind(-1))
	region_next.pressed.connect(_cycle_region.bind(1))
	region_title.toggled.connect(_toggle_map_tool.bind(region_title))
	journal.toggled.connect(_toggle_map_tool.bind(journal))


func _cycle_region(step: int) -> void:
	_board.cycle_region(step)
	close_map_tools()


func _toggle_map_tool(open: bool, source: Button) -> void:
	if open:
		close_popups()
		_roster.close_info()
		var other := journal if source == region_title else region_title
		other.set_pressed_no_signal(false)
	center_changed.emit()


func close_map_tools() -> void:
	close_popups()
	_roster.close_info()
	journal.set_pressed_no_signal(false)
	region_title.set_pressed_no_signal(false)
	center_changed.emit()


func _on_ground_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		close_map_tools()


## 收起互斥的手记和地区页签，再让主场景同步中央旁白、选点和手牌。
func sync_tools(locked: bool, blocked: bool) -> bool:
	for button: Button in [journal, region_title, region_prev, region_next]:
		button.disabled = locked
	if locked:
		journal.set_pressed_no_signal(false)
		region_title.set_pressed_no_signal(false)
	_roster.journal.visible = journal.button_pressed
	_board.region_tabs.visible = region_title.button_pressed
	var reading := _roster.journal.visible or _board.region_tabs.visible
	set_locked(locked or reading or blocked)
	return reading


func set_locked(locked: bool) -> void:
	if _board.camera.enabled == (not locked):
		return
	_board.camera.enabled = not locked
	if locked:
		close_popups()
	_sync()


func _sync() -> void:
	var camera := _board.camera
	_describe(zoom_out, "缩小棋盘", "当前 %d×，也可向下滚动" % camera.zoom)
	_describe(zoom_in, "放大棋盘", "当前 %d×，放大后按住左键拖动" % camera.zoom)
	zoom_out.disabled = not camera.enabled or camera.zoom <= 1
	zoom_in.disabled = not camera.enabled or camera.zoom >= camera.MAX_ZOOM
	overview.disabled = not camera.enabled
	locate.disabled = not camera.enabled
	view_toggle.disabled = not camera.enabled
	focus_toggle.disabled = not camera.enabled and not focus_toggle.button_pressed
	if view_tools.visible:
		view_toggle.focus_next = view_toggle.get_path_to(zoom_in if zoom_out.disabled else zoom_out)
	else:
		view_toggle.focus_next = NodePath("")
	overview.add_theme_stylebox_override("normal", _active_style if camera.zoom == 1 else _idle_style)
	locate.add_theme_stylebox_override("normal", _active_style if camera.following else _idle_style)
