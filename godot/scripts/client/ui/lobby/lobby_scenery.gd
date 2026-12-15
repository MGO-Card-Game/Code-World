class_name LobbyScenery
extends Control

## 开始界面按原画像素绘制营地、旅者和火焰；集结室使用独立的远山背景。

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const CAMP_PANORAMA := preload("res://assets/lobby/summit-camp.png")
const CAMP_TRAVELERS := preload("res://assets/lobby/camp-travelers.png")
const CAMP_FIRE := preload("res://assets/lobby/campfire.png")

# 坐标以 480×270 背景的原生像素为单位，角色锚点在双脚之间。
const HEARTH := Vector2(143, 220)
const CAMP_FEET: Array[Vector2] = [Vector2(99, 238), Vector2(181, 241), Vector2(113, 205), Vector2(197, 215)]

const STEP_SECONDS := 0.09
const U := 2.0

const STARS := [
	Vector3(0.05, 0.07, 0), Vector3(0.12, 0.13, 1), Vector3(0.20, 0.05, 2),
	Vector3(0.28, 0.10, 0), Vector3(0.36, 0.04, 3), Vector3(0.45, 0.11, 1),
	Vector3(0.54, 0.06, 0), Vector3(0.62, 0.09, 2), Vector3(0.71, 0.05, 1),
	Vector3(0.80, 0.12, 0), Vector3(0.88, 0.07, 3), Vector3(0.95, 0.10, 1),
	Vector3(0.09, 0.21, 2), Vector3(0.31, 0.18, 1), Vector3(0.58, 0.17, 0),
	Vector3(0.75, 0.20, 2), Vector3(0.85, 0.16, 1), Vector3(0.40, 0.15, 3),
]

var traveler_count := 4:
	set(value):
		var clamped := clampi(value, 2, 4)
		if traveler_count != clamped:
			traveler_count = clamped
			queue_redraw()

var show_camp := true:
	set(value):
		if show_camp != value:
			show_camp = value
			queue_redraw()

var _accum := 0.0
var _tick := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_accum += delta
	if _accum >= STEP_SECONDS:
		_accum -= STEP_SECONDS
		_tick += 1
		queue_redraw()


func _draw() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	if show_camp:
		_draw_expedition_camp()
		return
	var w := size.x
	var h := size.y
	_draw_sky(w, h)
	_draw_stars(w, h)
	_draw_moon(w, h)
	_draw_clouds(w, h)
	_draw_mountains(w, h)
	_draw_ground(w, h)
	draw_rect(Rect2(0, h - 30.0, w, 30.0), Palette.SCENERY_FOOTER)


func _snap(value: float) -> float:
	return floorf(value / U) * U


func _draw_sky(w: float, h: float) -> void:
	var band_ratios: Array[float] = [0.0, 0.13, 0.26, 0.39, 0.50, 0.60, 0.69]
	for index in Palette.LOBBY_SKY_BANDS.size():
		var y1 := _snap(h * band_ratios[index])
		var y2 := _snap(h * band_ratios[index + 1])
		var col := Palette.LOBBY_SKY_BANDS[index]
		draw_rect(Rect2(0.0, y1, w, maxf(U, y2 - y1)), col)
		if index > 0:
			var x := 0.0
			while x < w:
				draw_rect(Rect2(x, y1 - U, U * 2.0, U), col)
				x += U * 4.0
	var grass_start := _snap(h * band_ratios[-1])
	draw_rect(Rect2(0.0, grass_start, w, h - grass_start), Palette.LOBBY_NEAR_FILL)


func _draw_stars(w: float, h: float) -> void:
	var blink_step := _tick / 14
	for star: Vector3 in STARS:
		var sx := _snap(star.x * w)
		var sy := _snap(star.y * h)
		var bright := (blink_step + int(star.z)) % 4 != 0
		var col := Palette.SCENERY_STAR if bright else Color(Palette.SCENERY_STAR, 0.28)
		draw_rect(Rect2(sx, sy, U * 2.0, U * 2.0), col)


func _draw_moon(w: float, h: float) -> void:
	var mx := _snap(minf(w * 0.49, 490.0))
	var my := _snap(h * 0.11)
	draw_rect(Rect2(mx - 12.0, my - 12.0, 60.0, 60.0), Palette.LOBBY_MOON_HALO)
	draw_rect(Rect2(mx, my + 4.0, 36.0, 28.0), Palette.LOBBY_MOON)
	draw_rect(Rect2(mx + 4.0, my, 28.0, 36.0), Palette.LOBBY_MOON)
	draw_rect(Rect2(mx + 6.0, my + 6.0, 12.0, 12.0), Palette.LOBBY_MOON_HI)


func _draw_clouds(w: float, h: float) -> void:
	var drift := float((_tick / 5) % int(maxf(w + 160.0, 200.0)))
	var clouds := [
		Vector3(40.0, 0.27, 96.0),
		Vector3(380.0, 0.35, 120.0),
		Vector3(720.0, 0.23, 84.0),
	]
	for cloud: Vector3 in clouds:
		var span := w + 160.0
		var cx := _snap(fmod(cloud.x + drift, span) - 120.0)
		var cy := _snap(h * cloud.y)
		var cw := cloud.z
		draw_rect(Rect2(cx, cy, cw, 8.0), Palette.LOBBY_CLOUD)
		draw_rect(Rect2(cx + 12.0, cy - 6.0, cw - 28.0, 6.0), Palette.LOBBY_CLOUD)


func _draw_stepped_mountain(w: float, h: float, ratios: Array[Vector2], fill: Color, rim: Color) -> void:
	var step := 8.0
	var x := 0.0
	while x < w:
		var rx := x / w
		var ry := 1.0
		for index in ratios.size() - 1:
			var a := ratios[index]
			var b := ratios[index + 1]
			if rx >= a.x and rx <= b.x:
				var t := (rx - a.x) / maxf(0.0001, b.x - a.x)
				ry = lerpf(a.y, b.y, t)
				break
		var y := _snap(ry * h)
		draw_rect(Rect2(x, y, step, h - y), fill)
		draw_rect(Rect2(x, y, step, 4.0), rim)
		x += step


func _draw_mountains(w: float, h: float) -> void:
	# 三 · 雷鸣峰顶（远景主峰，避开左侧大标题与右侧木牌，右半幅亦有连绵山脉）
	var peak_rx := 0.42
	var peak_ry := 0.25
	var far_ridge: Array[Vector2] = [
		Vector2(0.0, 0.62), Vector2(0.10, 0.51), Vector2(0.22, 0.57),
		Vector2(peak_rx - 0.10, 0.42), Vector2(peak_rx, peak_ry),
		Vector2(peak_rx + 0.10, 0.44), Vector2(0.62, 0.53),
		Vector2(0.76, 0.43), Vector2(0.88, 0.55), Vector2(1.0, 0.49),
	]
	_draw_stepped_mountain(w, h, far_ridge, Palette.LOBBY_PEAK_FILL, Palette.LOBBY_PEAK_RIM)

	# 峰顶金色圣光信标
	var px := _snap(w * peak_rx)
	var py := _snap(h * peak_ry)
	var beacon_on := (_tick / 10) % 3 != 0
	draw_rect(Rect2(px - 2.0, py - 14.0, 8.0, 12.0), Palette.GOLD if beacon_on else Palette.BUTTON_PRESSED_SHADE)
	if beacon_on:
		draw_rect(Rect2(px - 6.0, py - 24.0, 16.0, 22.0), Palette.LOBBY_FIRE_GLOW)
	# 偶发远峰细雷电
	if _tick % 110 == 0 or _tick % 110 == 2:
		draw_rect(Rect2(px + 34.0, py - 42.0, 4.0, 18.0), Palette.LOBBY_LIGHTNING)
		draw_rect(Rect2(px + 26.0, py - 24.0, 12.0, 4.0), Palette.LOBBY_LIGHTNING)
		draw_rect(Rect2(px + 26.0, py - 20.0, 4.0, 22.0), Palette.LOBBY_LIGHTNING)

	# 二 · 云雾山腰
	var mid_ridge: Array[Vector2] = [
		Vector2(0.0, 0.67), Vector2(0.14, 0.56), Vector2(0.27, 0.64),
		Vector2(0.43, 0.52), Vector2(0.58, 0.63), Vector2(0.72, 0.54),
		Vector2(0.88, 0.62), Vector2(1.0, 0.57),
	]
	_draw_stepped_mountain(w, h, mid_ridge, Palette.LOBBY_MID_FILL, Palette.LOBBY_MID_RIM)

	# 蜿蜒登山火把路径（从营地斜向右上方山脊延伸，收起右侧面板时可看到完整山路）
	var blink_step := _tick / 14
	var trail_points: Array[Vector2] = [
		Vector2(0.16, 0.65), Vector2(0.21, 0.62), Vector2(0.26, 0.60),
		Vector2(0.31, 0.58), Vector2(0.36, 0.55), Vector2(0.40, 0.51),
		Vector2(0.66, 0.64), Vector2(0.72, 0.61), Vector2(0.78, 0.59),
	]
	for index in trail_points.size():
		var tp := trail_points[index]
		var col := Palette.GOLD_BRIGHT if (blink_step + index) % 3 == 0 else Palette.LOBBY_TRAIL_DIM
		draw_rect(Rect2(_snap(tp.x * w), _snap(tp.y * h), 4.0, 4.0), col)

	# 一 · 山脚荒径
	var near_ridge: Array[Vector2] = [
		Vector2(0.0, 0.73), Vector2(0.18, 0.68), Vector2(0.37, 0.75),
		Vector2(0.56, 0.70), Vector2(0.75, 0.75), Vector2(0.90, 0.70),
		Vector2(1.0, 0.72),
	]
	_draw_stepped_mountain(w, h, near_ridge, Palette.LOBBY_NEAR_FILL, Palette.LOBBY_NEAR_RIM)


func _draw_ground(w: float, h: float) -> void:
	var ground_y := _snap(h * 0.785)
	draw_rect(Rect2(0.0, ground_y, w, h - ground_y), Palette.LOBBY_GRASS)
	draw_rect(Rect2(0.0, ground_y, w, 8.0), Palette.LOBBY_GRASS_RIM)

	# 营地砂土平地（左侧主视觉舞台中心）
	var camp_x := _camp_center_x(w)
	var dirt_y := _snap(h * 0.83)
	draw_rect(Rect2(camp_x - 156.0, dirt_y, 312.0, 44.0), Palette.LOBBY_DIRT)
	draw_rect(Rect2(camp_x - 140.0, dirt_y + 4.0, 280.0, 32.0), Palette.LOBBY_DIRT_INNER)
	# 缺角像素圆角
	for corner: Vector2 in [
		Vector2(camp_x - 156.0, dirt_y),
		Vector2(camp_x + 144.0, dirt_y),
		Vector2(camp_x - 156.0, dirt_y + 36.0),
		Vector2(camp_x + 144.0, dirt_y + 36.0),
	]:
		draw_rect(Rect2(corner, Vector2(12.0, 8.0)), Palette.LOBBY_GRASS)

	# 右半屏蜿蜒出营石板小径（木牌收起时展露通往守关山门的远征路）
	var stone_x := camp_x + 164.0
	var stone_index := 0
	while stone_x < w - 56.0:
		var sy := dirt_y + 12.0 - float((stone_index % 3) * 4)
		draw_rect(Rect2(_snap(stone_x), _snap(sy), 22.0, 10.0), Palette.LOBBY_DIRT)
		draw_rect(Rect2(_snap(stone_x) + 2.0, _snap(sy) + 2.0, 18.0, 6.0), Palette.LOBBY_DIRT_INNER)
		stone_x += 34.0
		stone_index += 1

	# 两侧松树剪影
	var pine_ratios := [
		Vector3(0.04, 0.79, 40.0), Vector3(0.08, 0.80, 32.0), Vector3(0.115, 0.785, 36.0),
		Vector3(0.53, 0.79, 36.0), Vector3(0.57, 0.80, 28.0),
		Vector3(0.84, 0.79, 36.0), Vector3(0.92, 0.79, 40.0), Vector3(0.96, 0.80, 32.0),
	]
	for pine: Vector3 in pine_ratios:
		_draw_pine(_snap(pine.x * w), _snap(pine.y * h), int(pine.z))


func _draw_pine(cx: float, base_y: float, height: int) -> void:
	var rows := height / 2
	for row in rows:
		var half_px := float(int(row * 0.65) * 2)
		var rw := half_px * 2.0 + 2.0
		var x := cx - half_px
		var y := base_y - float((rows - row) * 2)
		draw_rect(Rect2(x, y, rw, 2.0), Palette.LOBBY_PINE)
		if row % 3 == 1 and rw >= 6.0:
			draw_rect(Rect2(x, y, 4.0, 2.0), Palette.LOBBY_PINE_HI)
	draw_rect(Rect2(cx - 2.0, base_y, 4.0, 6.0), Palette.INK)


func _camp_center_x(w: float) -> float:
	# 960 宽下位于 284px（左舞台中心）；更宽屏幕下随左侧区域自然居中
	var left_stage := maxf(w - 404.0, w * 0.56)
	return _snap(clampf(left_stage * 0.51, 240.0, 380.0))


func _draw_expedition_camp() -> void:
	var art_size := CAMP_PANORAMA.get_size()
	var pixel_scale := maxf(1.0, roundf(size.y / art_size.y))
	var view := (size / pixel_scale).ceil()
	var slack := view - art_size
	# 让营火落在标题下方；画布较高时把多出的空间留给天空。
	var origin := Vector2(
		clampf(roundf(view.x * 0.30 - HEARTH.x), minf(0.0, slack.x), 0.0),
		maxf(slack.y, floorf(slack.y * 0.5)),
	)
	draw_set_transform(origin * pixel_scale, 0.0, Vector2.ONE * pixel_scale)
	_draw_camp_panorama(view.x - origin.x, maxf(origin.y, 0.0))

	if (_tick / 8) % 3 == 1:
		draw_rect(Rect2(197, 45, 1, 1), Palette.GOLD_BRIGHT)
	var slime_bob := -1 if (_tick / 7) % 2 else 0
	var slime_size := Vector2(16, 13 - slime_bob)
	draw_texture_rect_region(Sprites.scaled("slime", 16), Rect2(Vector2(224, 197 + slime_bob), slime_size),
		Rect2(Vector2.ZERO, slime_size), Palette.LOBBY_LOCAL_LINE.lightened(0.35))

	# 远侧站立的旅者先绘制，近侧坐姿旅者遮住各自身后的同伴。
	for seat: int in [2, 3, 0, 1]:
		if seat >= traveler_count:
			continue
		var feet := CAMP_FEET[seat]
		draw_rect(Rect2(feet.x - 7, feet.y - 2, 14, 3), Palette.LOBBY_SHADOW)
		_draw_camp_frame(CAMP_TRAVELERS, seat, feet)

	_draw_camp_frame(CAMP_FIRE, _tick % 4, HEARTH)
	for spark in 3:
		var rise := (_tick + spark * 11) % 36
		if rise < 23:
			var drift := floorf(rise * 0.23) + spark * 3 - 5
			var color := Palette.LOBBY_FIRE_MID if rise > 12 else Palette.GOLD_BRIGHT
			draw_rect(Rect2(HEARTH + Vector2(drift, -17 - rise), Vector2.ONE), color)


func _draw_camp_panorama(width: float, sky: float) -> void:
	var source := Rect2(Vector2.ZERO, CAMP_PANORAMA.get_size())
	var x := 0.0
	var mirrored := false
	while x < width:
		var span := -source.size.x if mirrored else source.size.x
		draw_texture_rect_region(CAMP_PANORAMA, Rect2(x, 0, span, source.size.y), source)
		# 将天空最上方的 24 行逐段反射，扩展时星点仍占完整像素。
		var y := 0.0
		var flip_sky := true
		while y < sky:
			var band := minf(24.0, sky - y)
			var sample_y := 0.0 if flip_sky else 24.0 - band
			draw_texture_rect_region(CAMP_PANORAMA, Rect2(x, -y - band, span, -band if flip_sky else band),
				Rect2(source.position.x, sample_y, source.size.x, band))
			y += band
			flip_sky = not flip_sky
		x += source.size.x
		# 超宽窗口只延展山门以右的谷地，营地和山门各出现一次。
		source.position.x = 360
		source.size.x = CAMP_PANORAMA.get_width() - source.position.x
		mirrored = not mirrored


func _draw_camp_frame(atlas: Texture2D, frame: int, feet: Vector2) -> void:
	var side := atlas.get_height()
	var frame_size := Vector2(side, side)
	draw_texture_rect_region(atlas, Rect2(feet - Vector2(side / 2, side), frame_size),
		Rect2(Vector2(frame * side, 0), frame_size))
