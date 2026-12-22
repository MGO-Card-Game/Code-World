extends Control

## 开局发五张，每回合补一张。翻到侧面后交给手牌栏里的真卡面，
## 不移动按钮，不更改手牌数据。时间完全跟随事件回放，窗口缩放时重新取落点。
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Queue = preload("res://scripts/client/playback/event_queue.gd")
const Card = preload("res://scripts/client/ui/common/scroll_card.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const HALF := Card.CARD_SIZE * 0.5
const LAUNCH := 300.0
const INTERVAL := 150.0
const FLIGHT := 390.0
const HALF_FLIP := 112.0
const REVEAL := FLIGHT + HALF_FLIP * 0.5
const GLOW := 420.0
const SINGLE_END := LAUNCH + REVEAL + GLOW

var _rail: Control
var _cards: Array[Card] = []
var _recipient: Control
var _drawn := Card.new()
var _time := 0.0
var _slide := AudioStreamPlayer.new()
var _chime := AudioStreamPlayer.new()
var muted := false:
	set(value):
		muted = value
		if muted:
			_slide.stop()
			_chime.stop()


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 1
	texture_filter = TEXTURE_FILTER_NEAREST
	_drawn.pivot_offset = HALF
	_drawn.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	_drawn.focus_mode = FOCUS_NONE
	_drawn.disabled = true
	_drawn.hide()
	add_child(_drawn)
	_slide.stream = preload("res://assets/audio/deal_slide.wav")
	_chime.stream = preload("res://assets/audio/deal_chime.wav")
	for sound: AudioStreamPlayer in [_slide, _chime]:
		sound.bus = &"SFX"
		sound.max_polyphony = 4
		sound.volume_db = -12 if sound == _slide else -17
		add_child(sound)


func set_paused(paused: bool) -> void:
	_slide.stream_paused = paused
	_chime.stream_paused = paused


func prepare(rail: Control, cards: Array[Card], recipient: Control = null, kind := "") -> void:
	if visible and (_cards != cards or recipient != _recipient):
		finish()
	if cards.is_empty() and recipient == null:
		finish()
		return
	_recipient = recipient
	if recipient != null:
		_drawn.show_card(Catalog.scroll_info(kind), true, kind)
	_rail = rail
	_rail.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	_rail.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	_cards = cards
	for card in _cards:
		card.face.pivot_offset = HALF
	show()


func finish() -> void:
	if not visible:
		return
	hide()
	_slide.stop()
	_chime.stop()
	_time = 0.0
	_recipient = null
	_drawn.hide()
	_rail.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED
	_rail.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED
	for card in _cards:
		if is_instance_valid(card):
			card.face.show()
			card.face.pivot_offset = Vector2.ZERO
			card.face.scale = Vector2.ONE
			card.face.position.y = 0
	_cards.clear()


func animate(progress: float) -> void:
	var previous := _time
	var count := 1 if _recipient != null else _cards.size()
	_time = progress * (SINGLE_END if count == 1 else Queue.DEAL_MS)
	for i in count:
		var launch := LAUNCH + INTERVAL * i
		var age := _time - launch
		# 只有跨过对应时刻才发声，重复快照、跳过或长帧不补放一串旧音效。
		if not muted and previous < launch and age >= 0 and age < INTERVAL:
			_slide.pitch_scale = 0.94 + 0.035 * i
			_slide.play()
		var card := _drawn if _recipient != null else _cards[i]
		var reveal := 0.0 if _recipient != null else REVEAL
		if _recipient != null:
			_fly_to_player(age)
		card.face.visible = age >= reveal
		if not card.face.visible:
			continue
		if not muted and card.rarity in ["R", "SR", "PR"] and previous < launch + reveal and age - reveal < INTERVAL:
			_chime.pitch_scale = {"R": 1.0, "SR": 1.125, "PR": 1.25}[card.rarity]
			_chime.play()
		var turn := clampf((age - reveal) / HALF_FLIP, 0.0, 1.0)
		card.face.scale = Vector2(maxf(0.02, sin(turn * PI * 0.5)), 1.0)
		card.face.position.y = -roundf(4.0 * (1.0 - smoothstep(0.0, 1.0, turn)))
	queue_redraw()


## 观看他人补牌时先在桌面翻开，再把同一张正面牌送到对方头像。
func _fly_to_player(age: float) -> void:
	_drawn.visible = age >= 0
	if not _drawn.visible:
		return
	var origin := (size * Vector2(0.5, 0.46)).round()
	var end := _recipient.get_global_rect().get_center() - global_position
	var t := smoothstep(GLOW, SINGLE_END - LAUNCH - 40.0, age)
	_drawn.position = (origin.lerp(end, t) - Vector2(0, 42 * sin(PI * t)) - HALF).round()
	_drawn.rotation = -0.2 * sin(PI * t)
	_drawn.scale = Vector2.ONE * lerpf(1.0, 0.28, t)
	_drawn.modulate.a = 1.0 - smoothstep(0.8, 1.0, t)


func _draw() -> void:
	if _time <= 0.0:
		return
	var origin := (size * Vector2(0.5, 0.46)).round()
	var rise := smoothstep(0.0, 260.0, _time)
	var count := 1 if _recipient != null else _cards.size()
	var last := LAUNCH + INTERVAL * (count - 1)
	var aura := rise * (1.0 - smoothstep(last, last + 230.0, _time))
	if aura > 0.0:
		for ring in 10:
			draw_circle(origin, 48.0 + ring * 5, Color(Palette.GOLD, aura * 0.035))
		for i in 16:
			var cycle := fmod(_time / 760.0 + i * 0.37, 1.0)
			var point := origin + Vector2.from_angle(i * 2.4) * (57.0 + 27.0 * cycle)
			_star(point - Vector2(0, 18 * cycle), Color(Palette.GOLD_BRIGHT, aura * sin(PI * cycle)), i % 3 == 0)
	# 先绘制底牌。牌堆随发牌逐渐变薄，最后一张离开后只留微光。
	for i in range(count - 1, -1, -1):
		var age := _time - LAUNCH - INTERVAL * i
		if age >= 0:
			continue
		var depth := i - (count - 1) * 0.5
		var stack := origin + Vector2(depth * 3, depth * 2 + 13 * (1.0 - rise))
		_back(stack, -depth * 0.042, Vector2.ONE * (0.82 + 0.36 * rise), rise)
	if _recipient != null:
		return
	for i in _cards.size():
		var age := _time - LAUNCH - INTERVAL * i
		if age < 0:
			continue
		var target := _cards[i].get_global_rect().get_center() - global_position
		if age < REVEAL:
			_fly(origin, target, i - (_cards.size() - 1) * 0.5, age)
		elif age < REVEAL + GLOW and age >= REVEAL + 60.0:
			_flash(target, inverse_lerp(60.0, GLOW, age - REVEAL), _cards[i].rarity)


func _fly(origin: Vector2, target: Vector2, offset: float, age: float) -> void:
	var t := clampf(age / FLIGHT, 0.0, 1.0)
	var start := origin + Vector2(offset * 3, offset * 2)
	var end := target - Vector2(0, 4)
	var bend := Vector2(end.x + offset * 23, origin.y - 14)
	var center := start.bezier_interpolate(start + Vector2(offset * 16, -38), bend, end, 1.0 - pow(1.0 - t, 1.65))
	var angle := lerpf(-offset * 0.042, 0.0, t) + sin(PI * t) * (offset * 0.118 + 0.08)
	var turn := clampf((REVEAL - age) / HALF_FLIP, 0.0, 1.0)
	var zoom := 1.0 + 0.18 * (1.0 - t) + 0.09 * sin(PI * t)
	_back(center, angle, Vector2(maxf(0.02, sin(turn * PI * 0.5)), 1.0) * zoom, 1.0)


func _back(center: Vector2, angle: float, zoom: Vector2, opacity: float) -> void:
	draw_set_transform(center.round(), angle, zoom)
	draw_rect(Rect2(-HALF + Vector2(1, 3), Card.CARD_SIZE), Color(Palette.INK, 0.6 * opacity))
	draw_texture(Sprites.SCROLL_BACK, -HALF, Color(Color.WHITE, opacity))
	draw_set_transform(Vector2.ZERO)


func _flash(center: Vector2, progress: float, rarity: String) -> void:
	var rare := rarity != "N"
	var ink: Color = Palette.RARITY_LINE.get(rarity, Color.WHITE) if rare else Color.WHITE
	var light := smoothstep(0.0, 0.18, progress) * (1.0 - smoothstep(0.23, 1.0, progress))
	if not rare:
		light *= 0.58
	var rect := Rect2(center - HALF, Card.CARD_SIZE)
	for i in range(1, 6):
		draw_rect(rect.grow(i * 2), Color(ink, light * (6 - i) * (0.09 if rare else 0.036)), false, 2)
	draw_rect(rect, Color(ink, light * 0.18))
	draw_rect(rect, Color(ink, light), false, 2)
	if rare:
		for i in 8:
			var point := center + Vector2.from_angle(i * 2.4) * (HALF + Vector2.ONE * (2.0 + 20.0 * progress))
			_star(point - Vector2(0, 26.0 * progress), Color(ink.lightened(0.45), light), i % 2 == 0)


func _star(point: Vector2, color: Color, large: bool) -> void:
	var p := point.round() - Vector2.ONE
	var arm := 3 if large else 1
	if large:
		draw_rect(Rect2(p - Vector2.ONE, Vector2(4, 4)), Color(color, color.a * 0.7))
	draw_rect(Rect2(p.x - arm, p.y, 2 + arm * 2, 2), color)
	draw_rect(Rect2(p.x, p.y - arm, 2, 2 + arm * 2), color)
