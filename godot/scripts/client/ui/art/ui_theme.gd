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
const MUTED := Color("c4b4a2")
const MUTED_COOL := Color("b6aec6")
const GOLD := Color("f7c948")
const GOLD_BRIGHT := Color("ffe27a")
const GOLD_DARK := Color("8a5620")
const DANGER := Color("ff8a70")
const HEALING := Color("8fe6a8")

# 方案 A 材质语义色：暖木酒馆 / 羊皮纸手账 / 暗石首领图鉴
const WOOD_GROUND := Color("281d1e")
const WOOD_INSET := Color("1d1517")
const WOOD_LINE := Color("6c4c34")
const STONE_GROUND := Color("181522")
const STONE_INSET := Color("1d1929")
const STONE_LINE := Color("4c4460")
const BOSS_GROUND := Color("16121e")
const BOSS_CRIMSON := Color("36161e")
const BOSS_CRIMSON_RIM := Color("b03e36")
const PARCHMENT_INK := Color("3a2416")
const PARCHMENT_MUTED := Color("76563a")
const PARCHMENT_CRIMSON := Color("92241e")
const PARCHMENT_RULE := Color("b48c54")

const UI_KIT: Texture2D = preload("res://assets/ui/ui_kit.png")
const KIT_REGIONS := {
	&"wood_panel": Rect2(0, 0, 48, 48),
	&"parchment_panel": Rect2(48, 0, 48, 48),
	&"stone_panel": Rect2(96, 0, 48, 48),
	&"boss_panel": Rect2(144, 0, 48, 48),
	&"inset_panel": Rect2(192, 0, 48, 48),
	&"btn_primary_normal": Rect2(0, 48, 32, 32),
	&"btn_primary_hover": Rect2(32, 48, 32, 32),
	&"btn_primary_pressed": Rect2(64, 48, 32, 32),
	&"btn_wood_normal": Rect2(96, 48, 32, 32),
	&"btn_wood_hover": Rect2(128, 48, 32, 32),
	&"btn_wood_pressed": Rect2(160, 48, 32, 32),
	&"btn_stone_normal": Rect2(192, 48, 32, 32),
	&"btn_stone_hover": Rect2(224, 48, 32, 32),
	&"btn_stone_pressed": Rect2(0, 80, 32, 32),
	&"btn_disabled": Rect2(32, 80, 32, 32),
	&"btn_danger_normal": Rect2(64, 80, 32, 32),
	&"btn_danger_hover": Rect2(96, 80, 32, 32),
	&"btn_danger_pressed": Rect2(128, 80, 32, 32),
	&"btn_tab_active": Rect2(160, 80, 32, 32),
	&"btn_tab_idle": Rect2(192, 80, 32, 32),
	&"btn_pedestal_normal": Rect2(224, 80, 32, 32),
	&"btn_pedestal_hover": Rect2(0, 112, 32, 32),
	&"btn_pedestal_pressed": Rect2(32, 112, 32, 32),
	&"endturn_normal": Rect2(64, 112, 32, 32),
	&"endturn_hover": Rect2(96, 112, 32, 32),
	&"endturn_pressed": Rect2(128, 112, 32, 32),
	&"hp_track_std": Rect2(160, 112, 32, 16),
	&"hp_fill_std": Rect2(160, 128, 32, 12),
	&"hp_track_boss": Rect2(192, 112, 32, 20),
	&"wax_seal": Rect2(224, 112, 24, 24),
	&"hourglass": Rect2(0, 144, 16, 16),
	&"close_wood": Rect2(16, 144, 26, 26),
	&"close_wood_hover": Rect2(42, 144, 26, 26),
	&"close_stone": Rect2(68, 144, 26, 26),
	&"close_stone_hover": Rect2(94, 144, 26, 26),
	&"switch_off": Rect2(120, 144, 22, 22),
	&"switch_on": Rect2(142, 144, 22, 22),
	&"scroll_rod": Rect2(164, 144, 48, 12),
	&"divider_gold": Rect2(164, 160, 48, 8),
	&"divider_stone": Rect2(164, 176, 48, 8),
	&"socket_empty": Rect2(216, 144, 36, 36),
	&"slider_track": Rect2(0, 176, 24, 12),
	&"slider_fill": Rect2(24, 176, 24, 12),
	&"slider_grip": Rect2(52, 176, 16, 22),
	&"slider_grip_hi": Rect2(72, 176, 16, 22),
	&"nameplate": Rect2(92, 176, 32, 16),
	&"tooltip": Rect2(128, 176, 32, 24),
}

# 动作品类决定光色，品质仍由卡面本身的 RARITY_LINE 表示。
const EMBER := Color("ff7047")
const GUARD := Color("75cfff")
const WIND := Color("56efd9")
const ARCANE := Color("d29aff")
const AMBER := Color("ffab48")
const CURSE := Color("ff5378")

# 窗口背景与遮罩。project.godot 里的清屏色只在启动瞬间可见，进入主场景后以这里为准。
const ENEMY_NAME := Color("ff997e")
const INSPECT_ACCENT := Color("8bceff")
const INSPECT_DIVIDER := Color("473954")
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
const TILE_SHADOW := Color("0d0914cc")

# 棋子
const PIECE_FALLBACK := Color("f7c948")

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
const LOBBY_FIRE_MID := Color("ff7a4d")
const LOBBY_FIRE_GLOW := Color("f7c94822")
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
const LOBBY_LOCAL_LINE := Color("688674")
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
static var _kit_textures: Dictionary = {}


static func kit_texture(key: StringName) -> AtlasTexture:
	if not _kit_textures.has(key):
		var atlas := AtlasTexture.new()
		atlas.atlas = UI_KIT
		atlas.region = KIT_REGIONS[key]
		atlas.filter_clip = true
		_kit_textures[key] = atlas
	return _kit_textures[key]


static func kit_box(key: StringName, left: float, top: float, right: float, bottom: float, content := 8.0,
		top_extra := 0.0, bottom_extra := 0.0) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = kit_texture(key)
	style.texture_margin_left = left
	style.texture_margin_top = top
	style.texture_margin_right = right
	style.texture_margin_bottom = bottom
	style.set_content_margin_all(content)
	style.content_margin_top += top_extra
	style.content_margin_bottom += bottom_extra
	return style


static func wood_panel(content_margin := 16.0) -> StyleBoxTexture:
	return kit_box(&"wood_panel", 16, 16, 16, 16, content_margin)


static func parchment_panel(content_margin := 12.0) -> StyleBoxTexture:
	return kit_box(&"parchment_panel", 12, 12, 12, 12, content_margin)


static func stone_panel(content_margin := 16.0) -> StyleBoxTexture:
	return kit_box(&"stone_panel", 16, 16, 16, 16, content_margin)


static func boss_panel(content_margin := 16.0) -> StyleBoxTexture:
	return kit_box(&"boss_panel", 16, 16, 16, 16, content_margin)


static func inset_panel(content_margin := 10.0) -> StyleBoxTexture:
	return kit_box(&"inset_panel", 10, 10, 10, 10, content_margin)


static func nameplate_box(content_margin := 4.0) -> StyleBoxTexture:
	return kit_box(&"nameplate", 6, 4, 6, 4, content_margin)


static func socket_box(content_margin := 6.0) -> StyleBoxTexture:
	return kit_box(&"socket_empty", 8, 8, 8, 8, content_margin)


static func wax_seal_box(content_margin := 2.0) -> StyleBoxTexture:
	return kit_box(&"wax_seal", 6, 6, 6, 6, content_margin)


static func tooltip_panel(content_margin := 8.0) -> StyleBoxTexture:
	return kit_box(&"tooltip", 8, 8, 8, 8, content_margin)


static func _btn_box(key: StringName, content_h := 8.0, content_v := 4.0, pressed := false) -> StyleBoxTexture:
	var style := kit_box(key, 10, 8, 10, 10, content_v, 2.0 if pressed else 0.0, 0.0 if pressed else 2.0)
	style.content_margin_left = content_h
	style.content_margin_right = content_h
	return style


static func hp_track_style(boss := false) -> StyleBoxTexture:
	return kit_box(&"hp_track_boss" if boss else &"hp_track_std", 8, 4, 8, 4, 0)


## 先扣掉两端铜扣和上下边框，再按生命比例分配像素。血条、刻度和伤害残影共用槽内坐标。
static func hp_inner(bounds: Rect2) -> Rect2:
	return Rect2(bounds.position + Vector2(6, 4), (bounds.size - Vector2(12, 8)).max(Vector2.ZERO))


static func hp_width(width: float, hp: float, maximum: float) -> float:
	if hp <= 0 or maximum <= 0 or width <= 0:
		return 0.0
	return clampf(roundf(width * hp / maximum), 1.0, width)


static func draw_hp_fill(canvas: Control, inner: Rect2, hp: float, maximum: float) -> void:
	var width := hp_width(inner.size.x, hp, maximum)
	if width <= 0 or inner.size.y <= 0:
		return
	# 贴图最右两列是亮边。残血时缩短亮边，保证至少保留一列红色。
	var source: Rect2 = KIT_REGIONS[&"hp_fill_std"]
	source.size.x -= 2
	var fill := Rect2(inner.position, Vector2(width, inner.size.y))
	canvas.draw_texture_rect_region(UI_KIT, fill, source)
	var cap := minf(2, floorf(width / 3))
	if cap > 0:
		canvas.draw_texture_rect_region(UI_KIT, Rect2(fill.end.x - cap, fill.position.y, cap, fill.size.y),
			Rect2(source.end.x, source.position.y, cap, source.size.y))


static func style_hp_bar(bar: ProgressBar) -> void:
	# 原生 ProgressBar 先按整个控件宽度裁切，无法再用负边距安全地扣除端盖。
	bar.add_theme_stylebox_override("fill", StyleBoxEmpty.new())
	bar.draw.connect(func() -> void:
		draw_hp_fill(bar, hp_inner(Rect2(Vector2.ZERO, bar.size)), bar.value, bar.max_value))


static func draw_pixel_divider(canvas: Control, x: float, y: float, width: float, gold := true) -> void:
	if width < 16:
		return
	var mid := floorf(x + width * 0.5)
	var line_col := Color("86603a") if gold else Color("5c5672")
	var hi_col := GOLD if gold else Color("9a94b2")
	canvas.draw_rect(Rect2(x + 2, y + 3, width - 4, 2), INK)
	canvas.draw_rect(Rect2(x + 4, y + 3, width - 8, 2), line_col)
	canvas.draw_rect(Rect2(x, y + 2, 4, 4), line_col)
	canvas.draw_rect(Rect2(x + width - 4, y + 2, 4, 4), line_col)
	canvas.draw_rect(Rect2(mid - 4, y + 1, 8, 6), INK)
	canvas.draw_rect(Rect2(mid - 3, y + 2, 6, 4), line_col)
	canvas.draw_rect(Rect2(mid - 2, y + 3, 4, 2), hi_col)


static func draw_scroll_rods(canvas: Control, bounds: Rect2) -> void:
	var rod := kit_box(&"scroll_rod", 12, 0, 12, 0, 0)
	canvas.draw_style_box(rod, Rect2(bounds.position.x - 6, bounds.position.y - 4, bounds.size.x + 12, 12))
	canvas.draw_style_box(rod, Rect2(bounds.position.x - 6, bounds.end.y - 8, bounds.size.x + 12, 12))


static func make_divider(gold := true) -> Control:
	var rule := Control.new()
	rule.custom_minimum_size = Vector2(0, 8)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.draw.connect(func() -> void: draw_pixel_divider(rule, 0, 0, rule.size.x, gold))
	return rule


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


## 同一席在棋盘、名册和演出里的兜底色由各视图决定。
static func player_color(player: Dictionary, fallback: Color) -> Color:
	return Color.from_string(player.get("color", ""), fallback)


## 名册与大厅都由 Label 裁切，保留原文供悬停和读屏使用。
static func player_name_width(label: Label) -> float:
	return label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x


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
	theme.set_color("font_pressed_color", "Button", GOLD_BRIGHT)
	theme.set_color("font_hover_pressed_color", "Button", GOLD_BRIGHT)
	theme.set_color("font_disabled_color", "Button", BUTTON_DISABLED_TEXT)
	theme.set_font_size("font_size", "Button", FONT_SIZE)
	theme.set_stylebox("normal", "Button", _btn_box(&"btn_wood_normal", 8, 3, false))
	theme.set_stylebox("hover", "Button", _btn_box(&"btn_wood_hover", 8, 3, false))
	theme.set_stylebox("pressed", "Button", _btn_box(&"btn_wood_pressed", 8, 3, true))
	theme.set_stylebox("focus", "Button", _focus_ring())
	theme.set_stylebox("disabled", "Button", _btn_box(&"btn_disabled", 8, 3, false))

	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", FIELD_PLACEHOLDER)
	theme.set_color("caret_color", "LineEdit", GOLD)
	theme.set_stylebox("normal", "LineEdit", inset_panel(7))
	theme.set_stylebox("focus", "LineEdit", pixel_box(WOOD_INSET, GOLD, 7))

	theme.set_color("font_color", "OptionButton", TEXT)
	theme.set_stylebox("normal", "OptionButton", _btn_box(&"btn_wood_normal", 8, 5, false))
	theme.set_stylebox("hover", "OptionButton", _btn_box(&"btn_wood_hover", 8, 5, false))
	theme.set_stylebox("pressed", "OptionButton", _btn_box(&"btn_wood_pressed", 8, 5, true))

	var sep := StyleBoxLine.new()
	sep.color = WOOD_LINE
	sep.thickness = 2
	theme.set_stylebox("separator", "HSeparator", sep)

	theme.set_stylebox("panel", "PanelContainer", wood_panel(0))
	theme.set_stylebox("background", "ProgressBar", hp_track_style(false))
	theme.set_stylebox("fill", "ProgressBar", kit_box(&"hp_fill_std", 0, 2, 2, 2, 0))
	theme.set_color("font_color", "ProgressBar", BAR_TEXT)
	theme.set_font_size("font_size", "ProgressBar", FONT_SIZE)
	theme.set_stylebox("panel", "TooltipPanel", tooltip_panel(8))
	theme.set_color("font_color", "TooltipLabel", TEXT)
	return theme


static func hand_color(count: int, limit: int) -> Color:
	if count >= limit:
		return DANGER
	return GOLD if count >= limit - 2 else MUTED


static func panel_style(accent := BORDER, raised := false) -> StyleBoxTexture:
	if raised:
		return wood_panel(0)
	if accent == BORDER or accent == BORDER_WARM or accent == GOLD:
		return wood_panel(0)
	return pixel_box(WOOD_GROUND, accent, 0)


static func primary_button_style(background := PRIMARY_BG, shade := PRIMARY_SHADE, rim := GOLD) -> StyleBoxTexture:
	if background == PRIMARY_BG and shade == PRIMARY_SHADE and rim == GOLD:
		return _btn_box(&"btn_primary_normal", 8, 5, false)
	if background == PRIMARY_HOVER_BG:
		return _btn_box(&"btn_primary_hover", 8, 5, false)
	if background == PRIMARY_PRESSED_BG:
		return _btn_box(&"btn_primary_pressed", 8, 5, true)
	return pixel_box(background, rim, 6, shade)


static func style_primary_button(button: Button, font_size := FONT_SIZE_TITLE, destructive := false) -> void:
	button.add_theme_stylebox_override("normal", _btn_box(&"btn_danger_normal" if destructive else &"btn_primary_normal", 8, 4, false))
	button.add_theme_stylebox_override("hover", _btn_box(&"btn_danger_hover" if destructive else &"btn_primary_hover", 8, 4, false))
	button.add_theme_stylebox_override("pressed", _btn_box(&"btn_danger_pressed" if destructive else &"btn_primary_pressed", 8, 4, true))
	button.add_theme_stylebox_override("hover_pressed", _btn_box(&"btn_danger_pressed" if destructive else &"btn_primary_pressed", 8, 4, true))
	button.add_theme_stylebox_override("disabled", _btn_box(&"btn_disabled", 8, 4, false))
	button.add_theme_color_override("font_color", PRIMARY_TEXT)
	button.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_pressed_color", PRIMARY_PRESSED_TEXT)
	button.add_theme_color_override("font_hover_pressed_color", PRIMARY_PRESSED_TEXT)
	button.add_theme_color_override("font_disabled_color", BUTTON_DISABLED_TEXT)
	button.add_theme_font_size_override("font_size", font_size)


static func style_wood_button(button: Button, font_size := FONT_SIZE) -> void:
	button.add_theme_stylebox_override("normal", _btn_box(&"btn_wood_normal", 10, 5, false))
	button.add_theme_stylebox_override("hover", _btn_box(&"btn_wood_hover", 10, 5, false))
	button.add_theme_stylebox_override("pressed", _btn_box(&"btn_wood_pressed", 10, 5, true))
	button.add_theme_stylebox_override("hover_pressed", _btn_box(&"btn_wood_pressed", 10, 5, true))
	button.add_theme_stylebox_override("disabled", _btn_box(&"btn_disabled", 10, 5, false))
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_hover_pressed_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_disabled_color", BUTTON_DISABLED_TEXT)
	button.add_theme_font_size_override("font_size", font_size)


static func style_end_turn_button(button: Button) -> void:
	button.icon = null
	var normal := _btn_box(&"endturn_normal", 6, 4, false)
	var hover := _btn_box(&"endturn_hover", 6, 4, false)
	var pressed := _btn_box(&"endturn_pressed", 6, 4, true)
	var disabled := _btn_box(&"btn_disabled", 6, 4, false)
	for box: StyleBoxTexture in [normal, hover, pressed, disabled]:
		box.content_margin_left = 24
		box.content_margin_right = 6
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", PRIMARY_TEXT)
	button.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_pressed_color", PRIMARY_PRESSED_TEXT)
	button.add_theme_color_override("font_hover_pressed_color", PRIMARY_PRESSED_TEXT)
	button.add_theme_color_override("font_disabled_color", BUTTON_DISABLED_TEXT)
	button.add_theme_font_size_override("font_size", FONT_SIZE)
	if not button.get_meta(&"_wo39_hourglass", false):
		button.set_meta(&"_wo39_hourglass", true)
		button.draw.connect(func() -> void:
			var icon := kit_texture(&"hourglass")
			var mode := button.get_draw_mode()
			var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
			var pos := Vector2(18, floorf((button.size.y - icon.get_height()) * 0.5) + (1 if down else -1))
			button.draw_texture(icon, pos, CARD_UNUSABLE_TINT if button.disabled else Color.WHITE))


static func style_pedestal_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", _btn_box(&"btn_pedestal_normal", 4, 4, false))
	button.add_theme_stylebox_override("hover", _btn_box(&"btn_pedestal_hover", 4, 4, false))
	button.add_theme_stylebox_override("pressed", _btn_box(&"btn_pedestal_pressed", 4, 4, true))
	button.add_theme_stylebox_override("hover_pressed", _btn_box(&"btn_pedestal_pressed", 4, 4, true))
	button.add_theme_stylebox_override("disabled", _btn_box(&"btn_disabled", 4, 4, false))


static func style_close_button(button: Button, stone := false) -> void:
	var idle_key: StringName = &"close_stone" if stone else &"close_wood"
	var hover_key: StringName = &"close_stone_hover" if stone else &"close_wood_hover"
	var idle := kit_box(idle_key, 0, 0, 0, 0, 0)
	var hot := kit_box(hover_key, 0, 0, 0, 0, 0)
	button.custom_minimum_size = Vector2(26, 26)
	button.clip_text = true
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("normal", idle)
	button.add_theme_stylebox_override("hover", hot)
	button.add_theme_stylebox_override("pressed", hot)
	button.add_theme_stylebox_override("hover_pressed", hot)
	button.add_theme_stylebox_override("disabled", idle)
	for color_key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		button.add_theme_color_override(color_key, Color.TRANSPARENT)
	if button.tooltip_text.is_empty():
		button.tooltip_text = "关闭 (Esc)"
	button.accessibility_name = "关闭"


static func style_tab_button(button: Button, _active_fill := WOOD) -> void:
	button.toggle_mode = true
	button.add_theme_stylebox_override("normal", _btn_box(&"btn_tab_idle", 6, 4, false))
	button.add_theme_stylebox_override("hover", _btn_box(&"btn_wood_hover", 6, 4, false))
	button.add_theme_stylebox_override("pressed", _btn_box(&"btn_tab_active", 6, 4, false))
	button.add_theme_stylebox_override("hover_pressed", _btn_box(&"btn_tab_active", 6, 4, false))
	button.add_theme_stylebox_override("disabled", _btn_box(&"btn_disabled", 6, 4, false))
	button.add_theme_color_override("font_color", MUTED)
	button.add_theme_color_override("font_hover_color", TEXT)
	button.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_hover_pressed_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_disabled_color", BUTTON_DISABLED_TEXT)


## 地图上的控件直接浮在地形上，键盘焦点仍用主题里的金色外框。
static func style_map_button(button: Button, tint := TEXT) -> void:
	var empty := StyleBoxEmpty.new()
	for mode in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.add_theme_stylebox_override(mode, empty)
	button.add_theme_color_override("font_color", tint)
	button.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_disabled_color", BUTTON_DISABLED_TEXT)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func style_ghost_button(button: Button, destructive := false) -> void:
	if destructive:
		button.add_theme_stylebox_override("normal", _btn_box(&"btn_danger_normal", 6, 2, false))
		button.add_theme_stylebox_override("hover", _btn_box(&"btn_danger_hover", 6, 2, false))
		button.add_theme_stylebox_override("pressed", _btn_box(&"btn_danger_pressed", 6, 2, true))
		button.add_theme_stylebox_override("hover_pressed", _btn_box(&"btn_danger_pressed", 6, 2, true))
		button.add_theme_color_override("font_color", DANGER)
	else:
		button.add_theme_stylebox_override("normal", _btn_box(&"btn_wood_normal", 6, 2, false))
		button.add_theme_stylebox_override("hover", _btn_box(&"btn_wood_hover", 6, 2, false))
		button.add_theme_stylebox_override("pressed", _btn_box(&"btn_wood_pressed", 6, 2, true))
		button.add_theme_stylebox_override("hover_pressed", _btn_box(&"btn_wood_pressed", 6, 2, true))
		button.add_theme_color_override("font_color", TEXT)
	button.add_theme_stylebox_override("disabled", _btn_box(&"btn_disabled", 6, 2, false))
	button.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_hover_pressed_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_disabled_color", BUTTON_DISABLED_TEXT)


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
