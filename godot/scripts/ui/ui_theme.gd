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
const EMPTY_HAND_TINT := Color("b9aacd")

# 冒险手记
const PARCHMENT := Color("e9d6a8")
const PARCHMENT_LINE := Color("b08a52")
const PARCHMENT_TITLE := Color("3b2616")
const PARCHMENT_TEXT := Color("5e4630")
const PARCHMENT_LATEST := Color("8f221b")

# 手牌。稀有度只用底色和边框区分，卡面不写文字。
const RARITY_GROUND := {"N": Color("565c6b"), "R": Color("1d6aa3"), "SR": Color("6a329c"), "PR": Color("9a6e10")}
const RARITY_LINE := {"N": Color("cdd5e0"), "R": Color("6cc8ff"), "SR": Color("cfa0ff"), "PR": Color("ffd257")}
const CARD_BACK_GROUND := Color("2c2419")
const CARD_BACK_LINE := Color("6a5a44")
const CARD_INSET := Color(0, 0, 0, 0.24)
const CARD_NAME_PLATE := Color(0, 0, 0, 0.45)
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
const ROAD_EDGE := Color("0d0914c7")
const ROAD_FILL := Color("8c6a43")
const SCENERY_STAR := Color("ffe6ad8c")
const SCENERY_FOOTER := Color("0d091466")
const REGION_PALETTES := {
	"foothill": [Color("1f3a2c"), Color("2a4c34"), Color("5c9650")],
	"mountainside": [Color("222c45"), Color("323f62"), Color("7f8db0")],
	"summit": [Color("2c2148"), Color("43336a"), Color("a892c8")],
}

static var _pixel_textures: Dictionary = {}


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


static func panel_style(accent := BORDER, raised := false) -> StyleBoxTexture:
	var color := SURFACE_RAISED_BG if raised else SURFACE_BG
	return pixel_box(color, accent, 0)


static func primary_button_style(background := PRIMARY_BG, shade := PRIMARY_SHADE) -> StyleBoxTexture:
	return pixel_box(background, GOLD, 6, shade)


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
