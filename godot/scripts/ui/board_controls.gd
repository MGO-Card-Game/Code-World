extends Control

## 地区名固定居中，右侧四枚棋盘工具与全局倍速并排。
const Palette = preload("res://scripts/ui/ui_theme.gd")
const Board = preload("res://scripts/ui/mountain_board.gd")
const Icons = preload("res://scripts/ui/board_icons.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")

@onready var zoom_out: Button = $View/ZoomOut
@onready var zoom_in: Button = $View/ZoomIn
@onready var overview: Button = $View/Overview
@onready var view_tools: HBoxContainer = $View
@onready var view_toggle: Button = $Actions/ViewToggle
@onready var locate: Button = $Actions/Locate
@onready var focus_toggle: Button = $View/Focus
@onready var journal: Button = $Actions/JournalToggle
@onready var menu: Button = $Actions/Menu
@onready var leave: Button = $Leave

var _board: Board
var _local := false
var _idle_style := Palette.pixel_box(Palette.LOBBY_GHOST_BG, Palette.BORDER, 2)
var _active_style := Palette.pixel_box(Palette.WOOD, Palette.GOLD_BRIGHT, 2)


func _ready() -> void:
	style_tool(zoom_out, "zoom_out", "缩小棋盘")
	style_tool(zoom_in, "zoom_in", "放大棋盘")
	style_tool(overview, "overview", "总览", "还原本区完整环路")
	style_tool(locate, "locate", "定位行动者", "返回行动者所在地区并跟随移动")
	style_tool(focus_toggle, "focus", "专注模式", "隐藏旅者头像")
	style_tool(journal, "journal", "冒险手记", "查看回合数和本席日志")
	style_tool(view_toggle, "view", "视角", "缩放、总览和专注模式")
	style_tool(menu, "menu", "菜单", "房间操作")
	Palette.style_ghost_button(leave)
	leave.icon = Icons.get_icon("leave")
	leave.add_theme_color_override("font_color", Palette.DANGER)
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
	button.add_theme_stylebox_override("hover", Palette.pixel_box(Palette.PANEL_RAISED, Palette.GOLD, 2))
	button.add_theme_stylebox_override("pressed", _active_style)
	button.add_theme_stylebox_override("hover_pressed", _active_style)
	button.add_theme_stylebox_override("disabled", Palette.pixel_box(Palette.LOBBY_CHIP_BG, Palette.LOBBY_TAB_IDLE_LINE, 2))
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
	leave.hide()
	view_tools.visible = open
	_sync()


func toggle_room_menu() -> void:
	var open := not leave.visible
	close_popups()
	leave.visible = open


func close_popups() -> void:
	view_toggle.set_pressed_no_signal(false)
	view_tools.hide()
	view_toggle.focus_next = NodePath("")
	leave.hide()


func _input(event: InputEvent) -> void:
	if not (view_tools.visible or leave.visible) or not event is InputEventMouseButton or not event.pressed:
		return
	var opener := view_toggle if view_tools.visible else menu
	var panel: Control = view_tools if view_tools.visible else leave
	if not panel.get_global_rect().has_point(event.position) and not opener.get_global_rect().has_point(event.position):
		close_popups()


func set_local(local: bool) -> void:
	if local == _local:
		return
	_local = local
	close_popups()
	_describe(menu, "菜单", "重新开局或返回大厅" if local else "房间操作")


func bind(board: Board) -> void:
	_board = board
	zoom_out.pressed.connect(board.zoom_by.bind(-1))
	zoom_in.pressed.connect(board.zoom_by.bind(1))
	overview.pressed.connect(board.camera.overview)
	locate.pressed.connect(board.locate_actor)
	board.camera.view_changed.connect(_sync)
	_sync()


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
