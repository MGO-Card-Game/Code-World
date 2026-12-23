class_name DiceboundTheme
extends RefCounted

## 界面颜色、字体和像素边框的唯一出处。脚本和场景按用途引用这里的名字，换主题时只改这个文件。
## 当前是 A「冒险者酒馆」配色。玩家识别色来自服务器状态，这里只放读不到时的兜底色。

# 缝合像素字体 12px，字号取 12 的整数倍。导入时关闭了抗锯齿。许可见 res://assets/fonts/
const FONT: Font = preload("res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.otf.woff2")
const FONT_SIZE := 12
const FONT_SIZE_TITLE := 24

## 像素边框的一格。画面按 960×540 绘制后整数倍放大，默认窗口里一格是 4 个屏幕像素。
const UNIT := 2

# 棋盘中央的待掷按钮和投掷动画共用相同的骰面、占位和间距。
const MAP_DIE_SIZE := 60
const MAP_DIE_SLOT := Vector2i(64, 68)
const MAP_DIE_GAP := 8

# 通用
const INK := Color("0d0914")
const PANEL := Color("231c33")
const PANEL_RAISED := Color("2d2440")
const BORDER := Color("6e4a31")
const BORDER_WARM := Color("9a6a45")
const TEXT := Color("fff6e0")
const TEXT_SHADOW := Color("0d0914e6")
const MUTED := Color("b9aacd")
const GOLD := Color("f7c948")
const GOLD_BRIGHT := Color("ffe27a")
const DANGER := Color("ff8a70")
const HEALING := Color("8fe6a8")

# 窗口背景与遮罩。project.godot 里的清屏色只在启动瞬间可见，进入主场景后以这里为准。
const ENEMY_NAME := Color("ff997e")
const CLEAR_BACKGROUND := Color("1b1528")
const BACKGROUND_GRADIENT: Array[Color] = [Color("1f182d"), Color("1b1528"), Color("140f1d")]
const TOP_GLOW := Color("f7c948ad")
const OVERLAY_DIM := Color("0d0914d6")

# main.tscn 里的标签，节点用 theme_type_variation 选用
const LABEL_VARIATIONS := {
	&"BrandTitleLabel": Color("f7c948"),
	&"HeadingLabel": Color("ffe6ad"),
	&"HighlightLabel": Color("f7c948"),
	&"KickerLabel": Color("f7c948"),
	&"MessageLabel": Color("f3deb5"),
	&"StatusLabel": Color("e8cfa4"),
	&"SubtleLabel": Color("c9bfe0"),
	&"CaptionLabel": Color("c9bfe0"),
	&"HintLabel": Color("a79fc0"),
	&"NoticeLabel": Color("ff8a70"),
}

# 面板
const WOOD := Color("3a2619")
const WOOD_DARK := Color("241710")
const SURFACE_BG := Color("231c33")
const SURFACE_RAISED_BG := Color("3a2619")
const PANEL_CONTAINER_BG := Color("231c33")
const BRAND_FRAME := Color("f7c948")
const STATUS_FRAME := Color("9a6a45")
const BOARD_FRAME := Color("9a6a45")
const DOCK_FRAME := Color("9a6a45")
const TOOLTIP_BG := Color("171126")

# 按钮
const BUTTON_BG := Color("241710")
const BUTTON_BORDER := Color("8a5f3c")
const BUTTON_SHADE := Color("170e0a")
const BUTTON_HOVER_BG := Color("4a3120")
const BUTTON_HOVER_BORDER := Color("f7c948")
const BUTTON_PRESSED_BG := Color("f7c948")
const BUTTON_PRESSED_BORDER := Color("ffe27a")
const BUTTON_PRESSED_SHADE := Color("b8862a")
const BUTTON_DISABLED_BG := Color("2b2430")
const BUTTON_DISABLED_BORDER := Color("52454c")
const BUTTON_DISABLED_TEXT := Color("9a8d96")
const BUTTON_FOCUS_BG := Color(0, 0, 0, 0)
const PRIMARY_BG := Color("a8322c")
const PRIMARY_SHADE := Color("5a1a1a")
const PRIMARY_HOVER_BG := Color("c44238")
const PRIMARY_PRESSED_BG := Color("8a2822")
const PRIMARY_TEXT := Color("fff6e0")
const PRIMARY_PRESSED_TEXT := Color("fff6e0")
const HOSTILE_CHOICE_TEXT := Color("ff9d8a")

# 输入框与下拉框
const FIELD_BG := Color("171126")
const FIELD_FOCUS_BG := Color("1f1830")
const FIELD_PLACEHOLDER := Color("8f84a8")
const OPTION_BG := Color("171126")
const OPTION_HOVER_BORDER := Color("f7c948")
const OPTION_PRESSED_BG := Color("2d2440")

# 进度条（目前用于生命）
const BAR_BG := Color("0d0914")
const BAR_BORDER := Color("0d0914")
const BAR_TEXT := Color("fff6e0")
const HEALTH_FILL := Color("e0493c")
const HEALTH_FILL_BORDER := Color("ff8a70")

# 左侧玩家栏
const ROSTER_ACTIVE_BG := Color("2d2440")
const ROSTER_IDLE_BG := Color("1c1629")
const ROSTER_ACTIVE_STATUS := Color("f7c948")
const ROSTER_IDLE_STATUS := Color("a79fc0")
const ROSTER_STATS := Color("c9bfe0")
const ROSTER_PLAYER_FALLBACK := Color("b9aacd")
const MAP_HP_TRACK := Color("4e4046")
const MAP_HP := Color("f16d62")
const MAP_HP_LOW := Color("ff5247")
const EMPTY_HAND_TINT := Color("b9aacd")

# 地图事件的类别色只用于图框、标记和标题装饰。实际得失使用 HEALING / DANGER。
const EVENT_COLORS := {
	"recovery": Color("79e4b6"), "hazard": Color("ff8c79"), "reward": GOLD,
	"boon": Color("d6a0ff"), "casino": Color("ffa753"),
}

# 冒险手记
const PARCHMENT := Color("e9d6a8")
const PARCHMENT_LINE := Color("b08a52")
const PARCHMENT_TITLE := Color("3b2616")
const PARCHMENT_TEXT := Color("5e4630")
const PARCHMENT_LATEST := Color("8f221b")

# 手牌。稀有度只用底色和边框区分，卡面不写文字。
const RARITY_GROUND := {"N": Color("565c6b"), "R": Color("1d6aa3"), "SR": Color("6a329c"), "PR": Color("9a6e10"), "鬼牌": Color("541530")}
const RARITY_LINE := {"N": Color("cdd5e0"), "R": Color("6cc8ff"), "SR": Color("cfa0ff"), "PR": Color("ffd257"), "鬼牌": Color("ff6388")}
const CARD_BACK_GROUND := Color("2c2419")
const CARD_BACK_LINE := Color("6a5a44")
const CARD_NAME_TINT := 0.22
const CARD_SHADOW := Color(0, 0, 0, 0.5)
const CARD_UNUSABLE_TINT := Color(0.66, 0.66, 0.66)

# 棋盘格子
const TILE_COLORS := {
	"start": Color("4a6a8a"),
	"battle": Color("8c3a42"),
	"elite": Color("b0353a"),
	"treasure": Color("9a7628"),
	"blessing": Color("6a4aa0"),
	"spring": Color("2f7488"),
	"event": Color("3f7a5c"),
	"shop": Color("8a6a34"),
	"forge": Color("c75430"),
	"tunnel": Color("4a4f70"),
	"gate": Color("6a4a86"),
	"boss": Color("a83f46"),
}
const TILE_FALLBACK := Color("4a4f70")
const TILE_TEXT := Color("fff6e0")
const TILE_TEXT_HOVER := Color.WHITE
const TILE_OCCUPIED_BORDER := Color("ffe27a")
const TILE_SHADOW := Color("0d0914cc")

# 棋子
const PIECE_FALLBACK := Color("f7c948")

# 棋盘中央的首领牌
const BOSS_BG := Color("221a31")
const BOSS_HOVER_BG := Color("2d2440")
const BOSS_BORDER := Color("a83e3a")
const BOSS_HOVER_BORDER := Color("ffe27a")
const BOSS_TEXT := Color("ffb0a0")

# 路线与风景。每个区域依次是天空、远山、近山（近山绘制时会再压暗）。
const SCENERY_STAR := Color("ffe6ad8c")
const SCENERY_FOOTER := Color("0d091466")
const REGION_PALETTES := {
	"foothill": [Color("1f3a2c"), Color("2a4c34"), Color("5c9650")],
	"mountainside": [Color("222c45"), Color("323f62"), Color("7f8db0")],
	"summit": [Color("2c2148"), Color("43336a"), Color("a892c8")],
}

# 开始界面与集结室
const SEAT_COLORS: Array[Color] = [
	Color("ff7a4d"),
	Color("55bde8"),
	Color("8fc58a"),
	Color("c89bff"),
]
const SEAT_PORTRAIT_BG: Array[Color] = [
	Color("4a2119"),
	Color("18374d"),
	Color("1f3b26"),
	Color("32204d"),
]
const LOBBY_SKY_BANDS: Array[Color] = [
	Color("18122b"),
	Color("231b42"),
	Color("342754"),
	Color("4e355e"),
	Color("724461"),
	Color("9a5858"),
]
const LOBBY_MOON := Color("fbeec4")
const LOBBY_MOON_HI := Color("fff9e6")
const LOBBY_MOON_HALO := Color("fbeec420")
const LOBBY_CLOUD := Color("ffe6ad22")
const LOBBY_PEAK_FILL := Color("2d2148")
const LOBBY_PEAK_RIM := Color("523d7a")
const LOBBY_MID_FILL := Color("27324f")
const LOBBY_MID_RIM := Color("44557c")
const LOBBY_NEAR_FILL := Color("1e382a")
const LOBBY_NEAR_RIM := Color("356041")
const LOBBY_GRASS := Color("264732")
const LOBBY_GRASS_RIM := Color("3b6b46")
const LOBBY_DIRT := Color("5c4636")
const LOBBY_DIRT_INNER := Color("7a5c42")
const LOBBY_PINE := Color("162920")
const LOBBY_PINE_HI := Color("2b4f3a")
const LOBBY_FIRE_OUTER := Color("e0493c")
const LOBBY_FIRE_MID := Color("ff7a4d")
const LOBBY_FIRE_CORE := Color("f7c948")
const LOBBY_FIRE_SPARK := Color("fff6e0")
const LOBBY_FIRE_GLOW := Color("f7c94822")
const LOBBY_FIRE_WARM := Color("ff7a4d2b")
const LOBBY_LIGHTNING := Color("e7d8ff")
const LOBBY_TRAIL_DIM := Color("b8742a")
const LOBBY_SHADOW := Color("0d0914a6")
const LOBBY_TITLE_LINE := Color(GOLD, 0.72)
const LOBBY_CHIP_BG := Color("0d0914b8")
const LOBBY_CHIP_LINE := Color("5c4636")
const LOBBY_TAB_IDLE_BG := Color("1c1529")
const LOBBY_TAB_IDLE_LINE := Color("564234")
const LOBBY_TAB_HOVER_BG := Color("2b213d")
const LOBBY_GHOST_BG := Color("171126cc")
const LOBBY_GHOST_LINE := Color("5c4636")
const LOBBY_LOCAL_BG := Color("20352f")
const LOBBY_LOCAL_HOVER := Color("2e493e")
const LOBBY_LOCAL_LINE := Color("688674")
const LOBBY_LOCAL_BADGE_BG := Color("1c3224")
const LOBBY_EMPTY_SLOT_BG := Color("171126cc")
const LOBBY_EMPTY_SLOT_LINE := Color("5c4636")
const LOBBY_EMPTY_PORTRAIT_BG := Color("171126")
const LOBBY_EMPTY_PORTRAIT_LINE := Color("2d2440")
const LOBBY_SILHOUETTE := Color("3b3154cc")
const STATUS_DOTS := {
	"idle": Color("8f84a8"),
	"connecting": Color("f7c948"),
	"online": Color("7fd05f"),
	"local": Color("55bde8"),
	"offline": Color("e0493c"),
}
const STATUS_TEXTS := {
	"idle": Color("c9bfe0"),
	"connecting": Color("ffe27a"),
	"online": Color("8fe6a8"),
	"local": Color("8fd8ff"),
	"offline": Color("ff8a70"),
}
const TOAST_ERR_BG := Color("3b1822")
const TOAST_ERR_LINE := Color("ff8a70")
const TOAST_INFO_BG := Color("223329")
const TOAST_INFO_LINE := Color("8fe6a8")

static var _pixel_textures: Dictionary = {}


## Godot 的 Button 不绘制文字投影。保留原生 text 供布局与无障碍使用，
## 由这个不接收输入的 Label 按按钮当前状态绘制同一句文字。
class ButtonCaption extends Label:
	var corner_badge := false
	const MODES := {
		BaseButton.DRAW_NORMAL: [&"normal", &"font_color"],
		BaseButton.DRAW_HOVER: [&"hover", &"font_hover_color"],
		BaseButton.DRAW_PRESSED: [&"pressed", &"font_pressed_color"],
		BaseButton.DRAW_HOVER_PRESSED: [&"hover_pressed", &"font_hover_pressed_color"],
		BaseButton.DRAW_DISABLED: [&"disabled", &"font_disabled_color"],
	}
	var _button: Button
	var _colors: Dictionary

	func _init(button: Button, colors: Dictionary) -> void:
		_button = button
		_colors = colors
		name = "Caption"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		for mode: Array in MODES.values():
			button.add_theme_color_override(mode[1], Color.TRANSPARENT)
		button.add_theme_color_override("font_focus_color", Color.TRANSPARENT)
		button.draw.connect(_sync)

	func _ready() -> void:
		if corner_badge:
			set_anchors_preset(Control.PRESET_TOP_RIGHT)
			offset_left = -21
			offset_right = 1
			offset_top = -2
			offset_bottom = 18
		else:
			set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_sync()

	func _sync() -> void:
		var mode := _button.get_draw_mode()
		var state: Array = MODES[mode]
		var key: StringName = &"font_focus_color" if mode == BaseButton.DRAW_NORMAL and _button.has_focus() else state[1]
		var color: Color = _colors.get(key, get_theme_color(key, &"Button"))
		if get_theme_color("font_color") != color:
			add_theme_color_override("font_color", color)
		var font := _button.get_theme_font("font")
		if get_theme_font("font") != font:
			add_theme_font_override("font", font)
		var font_size := _button.get_theme_font_size("font_size")
		if get_theme_font_size("font_size") != font_size:
			add_theme_font_size_override("font_size", font_size)
		text = _button.text
		text_direction = _button.text_direction
		language = _button.language
		clip_text = _button.clip_text
		text_overrun_behavior = _button.text_overrun_behavior
		if corner_badge:
			return
		var style: StringName = state[0]
		if mode == BaseButton.DRAW_HOVER_PRESSED and not _button.has_theme_stylebox(style):
			style = &"pressed"
		var box := _button.get_theme_stylebox(style)
		var reserved := 0 if _button.icon == null else _button.icon.get_width() + _button.get_theme_constant("h_separation")
		offset_left = box.get_margin(SIDE_LEFT) + (0 if is_layout_rtl() else reserved)
		offset_right = -box.get_margin(SIDE_RIGHT) - (reserved if is_layout_rtl() else 0)
		offset_top = box.get_margin(SIDE_TOP)
		offset_bottom = -box.get_margin(SIDE_BOTTOM)


static func apply_text_outline(label: Label, pixels: int) -> void:
	label.add_theme_constant_override("outline_size", pixels)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)


## 只截短昵称，保留两侧的回合、席位与行进信息。
static func fit_player_name(label: Label, prefix: String, nickname: String, suffix: String, width: float) -> void:
	var full := prefix + nickname + suffix
	if label.accessibility_name == full and label.get_meta("name_width", 0) == width:
		return
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var shown := full
	while not nickname.is_empty() and font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		nickname = nickname.left(-1)
		shown = prefix + nickname + "…" + suffix
	label.set_meta("name_width", width)
	label.text = shown
	label.tooltip_text = full if shown != full else ""
	label.accessibility_name = full


static func apply_text_shadow(label: Label, pixels: int) -> void:
	label.add_theme_color_override("font_shadow_color", INK)
	label.add_theme_constant_override("shadow_outline_size", 0)
	label.add_theme_constant_override("shadow_offset_x", pixels)
	label.add_theme_constant_override("shadow_offset_y", pixels)


static func add_shadowed_caption(button: Button, pixels: int, colors: Dictionary) -> void:
	var caption := ButtonCaption.new(button, colors)
	apply_text_shadow(caption, pixels)
	button.add_child(caption)


## 原生 Button 负责文字、状态和最小尺寸。保留图标占位，只把可见图标移到居中文字旁。
class CenteredIconButton extends Button:
	func _init() -> void:
		add_theme_constant_override("h_separation", 6)
		for tint: StringName in [&"icon_normal_color", &"icon_hover_color", &"icon_pressed_color",
				&"icon_hover_pressed_color", &"icon_focus_color", &"icon_disabled_color"]:
			add_theme_color_override(tint, Color.TRANSPARENT)

	func centered_icon_position() -> Vector2:
		var caption_width := get_theme_font("font").get_string_size(
			atr(text), HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")).x
		var group_width := icon.get_width() + get_theme_constant("h_separation") + caption_width
		var x := (size.x - group_width) * 0.5
		# 长昵称被截断时，图标仍应留在按钮内的预留位置。
		if clip_text:
			x = maxf(x, get_theme_stylebox("normal").get_margin(SIDE_LEFT))
		if is_layout_rtl():
			x = size.x - x - icon.get_width()
		return Vector2(x, (size.y - icon.get_height()) * 0.5).floor()

	func _draw() -> void:
		if icon != null:
			draw_texture(icon, centered_icon_position(), CARD_UNUSABLE_TINT if disabled else Color.WHITE)


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font = FONT
	theme.default_font_size = FONT_SIZE

	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_shadow_color", "Label", TEXT_SHADOW)
	theme.set_constant("shadow_offset_x", "Label", 1)
	theme.set_constant("shadow_offset_y", "Label", 1)
	for variation: StringName in LABEL_VARIATIONS:
		theme.set_type_variation(variation, &"Label")
		theme.set_color("font_color", variation, LABEL_VARIATIONS[variation])

	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", GOLD_BRIGHT)
	theme.set_color("font_pressed_color", "Button", INK)
	theme.set_color("font_disabled_color", "Button", BUTTON_DISABLED_TEXT)
	theme.set_font_size("font_size", "Button", FONT_SIZE)
	theme.set_stylebox("normal", "Button", pixel_box(BUTTON_BG, BUTTON_BORDER, 7, BUTTON_SHADE))
	theme.set_stylebox("hover", "Button", pixel_box(BUTTON_HOVER_BG, BUTTON_HOVER_BORDER, 7, BUTTON_SHADE))
	theme.set_stylebox("pressed", "Button", pixel_box(BUTTON_PRESSED_BG, BUTTON_PRESSED_BORDER, 7, BUTTON_PRESSED_SHADE))
	theme.set_stylebox("focus", "Button", _focus_ring())
	theme.set_stylebox("disabled", "Button", pixel_box(BUTTON_DISABLED_BG, BUTTON_DISABLED_BORDER, 7))

	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", FIELD_PLACEHOLDER)
	theme.set_color("caret_color", "LineEdit", GOLD)
	theme.set_stylebox("normal", "LineEdit", pixel_box(FIELD_BG, BORDER, 7))
	theme.set_stylebox("focus", "LineEdit", pixel_box(FIELD_FOCUS_BG, GOLD, 7))

	theme.set_color("font_color", "OptionButton", TEXT)
	theme.set_stylebox("normal", "OptionButton", pixel_box(OPTION_BG, BORDER, 6))
	theme.set_stylebox("hover", "OptionButton", pixel_box(PANEL_RAISED, OPTION_HOVER_BORDER, 6))
	theme.set_stylebox("pressed", "OptionButton", pixel_box(OPTION_PRESSED_BG, GOLD, 6))

	theme.set_stylebox("panel", "PanelContainer", pixel_box(PANEL_CONTAINER_BG, BORDER, 0))
	theme.set_stylebox("background", "ProgressBar", flat_box(BAR_BG, BAR_BORDER, UNIT, 0))
	theme.set_stylebox("fill", "ProgressBar", flat_box(HEALTH_FILL, HEALTH_FILL_BORDER, 0, 0))
	theme.set_color("font_color", "ProgressBar", BAR_TEXT)
	theme.set_font_size("font_size", "ProgressBar", FONT_SIZE)
	theme.set_stylebox("panel", "TooltipPanel", pixel_box(TOOLTIP_BG, BORDER_WARM, 8))
	theme.set_color("font_color", "TooltipLabel", TEXT)
	return theme


static func hand_color(count: int, limit: int) -> Color:
	if count >= limit:
		return DANGER
	return GOLD if count >= limit - 2 else MUTED


static func panel_style(accent := BORDER, raised := false) -> StyleBoxTexture:
	var color := SURFACE_RAISED_BG if raised else SURFACE_BG
	return pixel_box(color, accent, 0)


static func primary_button_style(background := PRIMARY_BG, shade := PRIMARY_SHADE) -> StyleBoxTexture:
	return pixel_box(background, GOLD, 6, shade)


static func style_primary_button(button: Button, font_size := FONT_SIZE_TITLE) -> void:
	button.add_theme_stylebox_override("normal", primary_button_style())
	button.add_theme_stylebox_override("hover", primary_button_style(PRIMARY_HOVER_BG))
	button.add_theme_stylebox_override("pressed", primary_button_style(PRIMARY_PRESSED_BG, PRIMARY_PRESSED_BG))
	button.add_theme_stylebox_override("disabled", pixel_box(BUTTON_DISABLED_BG, BUTTON_DISABLED_BORDER, 6, WOOD_DARK))
	button.add_theme_color_override("font_color", PRIMARY_TEXT)
	button.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_pressed_color", PRIMARY_PRESSED_TEXT)
	button.add_theme_color_override("font_hover_pressed_color", PRIMARY_PRESSED_TEXT)
	button.add_theme_color_override("font_disabled_color", BUTTON_DISABLED_TEXT)
	button.add_theme_font_size_override("font_size", font_size)


static func style_tab_button(button: Button, active_fill := WOOD) -> void:
	button.toggle_mode = true
	button.add_theme_stylebox_override("normal", pixel_box(LOBBY_TAB_IDLE_BG, LOBBY_TAB_IDLE_LINE, 4))
	button.add_theme_stylebox_override("hover", pixel_box(LOBBY_TAB_HOVER_BG, BORDER_WARM, 4))
	button.add_theme_stylebox_override("pressed", pixel_box(active_fill, GOLD, 4))
	button.add_theme_stylebox_override("hover_pressed", pixel_box(active_fill, GOLD_BRIGHT, 4))
	button.add_theme_color_override("font_color", MUTED)
	button.add_theme_color_override("font_hover_color", TEXT)
	button.add_theme_color_override("font_pressed_color", GOLD)
	button.add_theme_color_override("font_hover_pressed_color", GOLD_BRIGHT)


## 地图上的控件直接浮在地形上，键盘焦点仍用主题里的金色外框。
static func style_map_button(button: Button, tint := TEXT) -> void:
	var empty := StyleBoxEmpty.new()
	for mode in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.add_theme_stylebox_override(mode, empty)
	button.add_theme_color_override("font_color", tint)
	button.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_disabled_color", BUTTON_DISABLED_TEXT)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func style_ghost_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", pixel_box(LOBBY_GHOST_BG, LOBBY_GHOST_LINE, 4))
	button.add_theme_stylebox_override("hover", pixel_box(PANEL_RAISED, GOLD, 4))
	button.add_theme_stylebox_override("pressed", pixel_box(WOOD, GOLD_BRIGHT, 4))
	button.add_theme_color_override("font_color", MUTED)
	button.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_pressed_color", TEXT)


## 像素风九宫格：缺角的墨色外框、一圈彩色边、一圈墨色内线。shade 不透明时在底部压一条厚度。
## 贴图按当前配色现场生成，换主题时不需要另做图片。每次返回新的 StyleBox，调用方可以改边距。
static func pixel_box(fill: Color, line: Color, content_margin: float, shade := Color(0, 0, 0, 0)) -> StyleBoxTexture:
	var border := UNIT * 3
	var lip := UNIT if shade.a > 0.0 else 0
	var style := StyleBoxTexture.new()
	style.texture = _pixel_texture(fill, line, shade)
	style.set_texture_margin_all(border)
	style.texture_margin_bottom = border + lip
	style.set_content_margin_all(content_margin)
	return style


## 方角、不抗锯齿的纯色框，用于需要在运行时改颜色的元素。
static func flat_box(background: Color, border: Color, border_width: int, content_margin: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.anti_aliasing = false
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_content_margin_all(content_margin)
	return style


static func _focus_ring() -> StyleBoxFlat:
	var style := flat_box(BUTTON_FOCUS_BG, GOLD_BRIGHT, UNIT, 5)
	style.set_expand_margin_all(UNIT)
	return style


static func _pixel_texture(fill: Color, line: Color, shade: Color) -> ImageTexture:
	var key := "%s|%s|%s" % [fill.to_html(), line.to_html(), shade.to_html()]
	if _pixel_textures.has(key):
		return _pixel_textures[key]
	const SIDE := UNIT * 10
	var image := Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	image.fill(INK)
	image.fill_rect(Rect2i(UNIT, UNIT, SIDE - UNIT * 2, SIDE - UNIT * 2), line)
	image.fill_rect(Rect2i(UNIT * 2, UNIT * 2, SIDE - UNIT * 4, SIDE - UNIT * 4), INK)
	var inner := Rect2i(UNIT * 3, UNIT * 3, SIDE - UNIT * 6, SIDE - UNIT * 6)
	image.fill_rect(inner, fill)
	if shade.a > 0.0:
		image.fill_rect(Rect2i(inner.position.x, inner.end.y - UNIT, inner.size.x, UNIT), shade)
	for x in [0, SIDE - UNIT]:
		for y in [0, SIDE - UNIT]:
			image.fill_rect(Rect2i(x, y, UNIT, UNIT), Color(0, 0, 0, 0))
	var texture := ImageTexture.create_from_image(image)
	_pixel_textures[key] = texture
	return texture
