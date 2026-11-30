class_name DiceboundTheme
extends RefCounted

## 界面颜色的唯一出处。脚本和场景按用途引用这里的名字，换主题时只改这个文件。
## 玩家识别色来自服务器状态，这里只放读不到时的兜底色。

# 通用
const INK := Color("0b0f17")
const PANEL := Color("151b26")
const PANEL_RAISED := Color("1c2432")
const BORDER := Color("374356")
const BORDER_WARM := Color("705a38")
const TEXT := Color("edf1f7")
const TEXT_SHADOW := Color(0, 0, 0, 0.52)
const MUTED := Color("9aa7b9")
const GOLD := Color("e7b85d")
const GOLD_BRIGHT := Color("ffd98a")
const DANGER := Color("df806f")
const HEALING := Color("81d7a2")

# 窗口背景与遮罩。project.godot 里的清屏色只在启动瞬间可见，进入主场景后以这里为准。
const CLEAR_BACKGROUND := Color(0.035, 0.047, 0.071, 1)
const BACKGROUND_GRADIENT: Array[Color] = [
	Color(0.025, 0.035, 0.055, 1), Color(0.045, 0.065, 0.095, 1), Color(0.018, 0.025, 0.04, 1),
]
const TOP_GLOW := Color(0.91, 0.68, 0.32, 0.68)
const OVERLAY_DIM := Color(0.023, 0.031, 0.047, 0.82)

# main.tscn 里的标签，节点用 theme_type_variation 选用
const LABEL_VARIATIONS := {
	&"BrandTitleLabel": Color(0.965, 0.976, 1, 1),
	&"HeadingLabel": Color(0.96, 0.85, 0.64, 1),
	&"HighlightLabel": Color(0.95, 0.75, 0.38, 1),
	&"KickerLabel": Color(0.91, 0.68, 0.32, 1),
	&"MessageLabel": Color(0.7, 0.76, 0.84, 1),
	&"StatusLabel": Color(0.66, 0.75, 0.84, 1),
	&"SubtleLabel": Color(0.62, 0.68, 0.77, 1),
	&"CaptionLabel": Color(0.58, 0.64, 0.72, 1),
	&"HintLabel": Color(0.52, 0.58, 0.67, 1),
	&"NoticeLabel": Color(1, 0.58, 0.48, 1),
}

# 面板
const SURFACE_BG := Color("111720")
const SURFACE_RAISED_BG := Color("1a2230")
const PANEL_CONTAINER_BG := Color(0.07, 0.09, 0.13, 0.96)
const BRAND_FRAME := Color("8f6b38")
const STATUS_FRAME := Color("4b5b70")
const ROSTER_FRAME := Color("47566b")
const BOARD_FRAME := Color("79613c")
const DOCK_FRAME := Color("a4793e")
const TOOLTIP_BG := Color("0b1018")

# 按钮
const BUTTON_HOVER_BG := Color("252e3d")
const BUTTON_HOVER_BORDER := Color("b28a49")
const BUTTON_DISABLED_BG := Color("111720")
const BUTTON_DISABLED_BORDER := Color("283140")
const BUTTON_DISABLED_TEXT := Color(0.48, 0.52, 0.59, 0.58)
const BUTTON_FOCUS_BG := Color(0, 0, 0, 0)
const PRIMARY_BG := Color("8d642d")
const PRIMARY_HOVER_BG := Color("a97a38")
const PRIMARY_PRESSED_BG := Color("e1ae55")
const PRIMARY_TEXT := Color("fff0cb")
const PRIMARY_PRESSED_TEXT := Color("17120b")
const HOSTILE_CHOICE_TEXT := Color("ffae9d")

# 输入框与下拉框
const FIELD_BG := Color("0e141e")
const FIELD_FOCUS_BG := Color("111923")
const FIELD_PLACEHOLDER := Color(0.55, 0.60, 0.68, 0.72)
const OPTION_BG := Color("111923")
const OPTION_HOVER_BORDER := Color("9b7844")
const OPTION_PRESSED_BG := Color("242c38")

# 进度条（目前用于生命）
const BAR_BG := Color("0a0e15")
const BAR_BORDER := Color("2d3746")
const BAR_TEXT := Color.WHITE
const HEALTH_FILL := Color("b85d50")
const HEALTH_FILL_BORDER := Color("ed8a77")

# 左侧玩家栏
const ROSTER_ACTIVE_BG := Color("202b3b")
const ROSTER_IDLE_BG := Color("151c27")
const ROSTER_ACTIVE_NAME := Color("f5f0e7")
const ROSTER_IDLE_NAME := Color("c9d1dc")
const ROSTER_ACTIVE_STATUS := Color("e9b95f")
const ROSTER_IDLE_STATUS := Color("758296")
const ROSTER_STATS := Color("8f9bad")
const ROSTER_PLAYER_FALLBACK := Color("9aa7bd")
const EMPTY_HAND_TINT := Color("9aa7bd")

# 棋盘格子
const TILE_COLORS := {
	"start": Color("496078"),
	"battle": Color("824954"),
	"elite": Color("a54e59"),
	"treasure": Color("92703a"),
	"blessing": Color("745d9b"),
	"spring": Color("3e8290"),
	"event": Color("497564"),
	"shop": Color("8a7045"),
	"tunnel": Color("4c6075"),
	"gate": Color("9a693e"),
	"boss": Color("a83f46"),
}
const TILE_FALLBACK := Color("526174")
const TILE_TEXT := Color("f5f0e7")
const TILE_TEXT_HOVER := Color.WHITE
const TILE_OCCUPIED_BORDER := Color("ffd47d")
const TILE_SHADOW := Color(0, 0, 0, 0.5)

# 棋子
const PIECE_FALLBACK := Color("f0c56a")
const PIECE_BORDER := Color("fff3cc")
const PIECE_TEXT := Color("0b0f17")

# 棋盘中央的首领牌
const BOSS_BG := Color("3d2025")
const BOSS_HOVER_BG := Color("572a30")
const BOSS_BORDER := Color("d1a254")
const BOSS_HOVER_BORDER := Color("ffd47d")
const BOSS_TEXT := Color("ffe1a0")
const BOSS_TEXT_HOVER := Color("fff2cf")
const BOSS_SHADOW := Color(0, 0, 0, 0.62)

# 路线与风景。每个区域依次是天空、远山、近山（近山绘制时会再压暗）。
const ROAD_EDGE := Color(0.03, 0.04, 0.06, 0.76)
const ROAD_FILL := Color(0.73, 0.61, 0.41, 0.68)
const ROAD_NODE := Color("d9bd7d")
const BOSS_PATH := Color(0.83, 0.53, 0.35, 0.82)
const SCENERY_STAR := Color(1, 0.88, 0.62, 0.52)
const SCENERY_FOOTER := Color(0.04, 0.055, 0.075, 0.55)
const REGION_PALETTES := {
	"foothill": [Color("142720"), Color("203d32"), Color("557760")],
	"mountainside": [Color("182432"), Color("2a3b50"), Color("72839a")],
	"summit": [Color("222334"), Color("393c59"), Color("a3adc4")],
}


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 15

	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_shadow_color", "Label", TEXT_SHADOW)
	theme.set_constant("shadow_offset_x", "Label", 1)
	theme.set_constant("shadow_offset_y", "Label", 2)
	for variation: StringName in LABEL_VARIATIONS:
		theme.set_type_variation(variation, &"Label")
		theme.set_color("font_color", variation, LABEL_VARIATIONS[variation])

	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", GOLD_BRIGHT)
	theme.set_color("font_pressed_color", "Button", INK)
	theme.set_color("font_disabled_color", "Button", BUTTON_DISABLED_TEXT)
	theme.set_font_size("font_size", "Button", 15)
	theme.set_stylebox("normal", "Button", _box(PANEL_RAISED, BORDER, 7, 1, 12))
	theme.set_stylebox("hover", "Button", _box(BUTTON_HOVER_BG, BUTTON_HOVER_BORDER, 7, 1, 12))
	theme.set_stylebox("pressed", "Button", _box(GOLD, GOLD_BRIGHT, 7, 1, 12))
	theme.set_stylebox("focus", "Button", _box(BUTTON_FOCUS_BG, GOLD, 7, 2, 10))
	theme.set_stylebox("disabled", "Button", _box(BUTTON_DISABLED_BG, BUTTON_DISABLED_BORDER, 7, 1, 12))

	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", FIELD_PLACEHOLDER)
	theme.set_color("caret_color", "LineEdit", GOLD)
	theme.set_stylebox("normal", "LineEdit", _box(FIELD_BG, BORDER, 6, 1, 12))
	theme.set_stylebox("focus", "LineEdit", _box(FIELD_FOCUS_BG, GOLD, 6, 1, 12))

	theme.set_color("font_color", "OptionButton", TEXT)
	theme.set_stylebox("normal", "OptionButton", _box(OPTION_BG, BORDER, 6, 1, 10))
	theme.set_stylebox("hover", "OptionButton", _box(PANEL_RAISED, OPTION_HOVER_BORDER, 6, 1, 10))
	theme.set_stylebox("pressed", "OptionButton", _box(OPTION_PRESSED_BG, GOLD, 6, 1, 10))

	theme.set_stylebox("panel", "PanelContainer", _box(PANEL_CONTAINER_BG, BORDER, 10, 1, 0))
	theme.set_stylebox("background", "ProgressBar", _box(BAR_BG, BAR_BORDER, 4, 1, 0))
	theme.set_stylebox("fill", "ProgressBar", _box(HEALTH_FILL, HEALTH_FILL_BORDER, 4, 0, 0))
	theme.set_color("font_color", "ProgressBar", BAR_TEXT)
	theme.set_font_size("font_size", "ProgressBar", 11)
	theme.set_stylebox("panel", "TooltipPanel", _box(TOOLTIP_BG, BORDER_WARM, 6, 1, 10))
	theme.set_color("font_color", "TooltipLabel", TEXT)
	return theme


static func panel_style(accent := BORDER, raised := false) -> StyleBoxFlat:
	var color := SURFACE_RAISED_BG if raised else SURFACE_BG
	return _box(color, accent, 10, 1, 0)


static func primary_button_style() -> StyleBoxFlat:
	return _box(PRIMARY_BG, GOLD_BRIGHT, 8, 1, 16)


static func _box(
	background: Color,
	border: Color,
	radius: int,
	border_width: int,
	content_margin: float,
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = content_margin
	style.content_margin_top = content_margin
	style.content_margin_right = content_margin
	style.content_margin_bottom = content_margin
	return style
