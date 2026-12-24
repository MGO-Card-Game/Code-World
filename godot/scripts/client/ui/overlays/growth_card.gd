extends Control

const Art = preload("res://scripts/client/ui/art/journey_art.gd")
const ShopArt = preload("res://scripts/client/ui/art/shop_art.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const TONES := {"attack": Palette.DANGER, "defense": Palette.RARITY_LINE.R, "maxHp": Palette.HEALING}

var _button: Button
var _kind: String
var _caption: String
var _change: String
var _effect: String
var _arrival: Tween


func _init(host: Button, kind: String) -> void:
	_kind = kind
	_button = host
	_button.custom_minimum_size = Vector2(210, 204)
	_button.clip_text = true
	_button.self_modulate = Color.TRANSPARENT
	_button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_button.add_child(self)
	name = "Growth"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	_button.draw.connect(queue_redraw)


func show_gain(caption: String, after: String, effect: String, speed: float) -> void:
	_caption = caption
	_change = after
	_effect = effect
	_button.accessibility_description = after + "，" + effect
	if _arrival == null:
		modulate.a = 0.0
		_arrival = create_tween()
		_arrival.tween_interval(0.05 * _button.get_index())
		_arrival.tween_property(self, "modulate:a", 1.0, 0.22)
	set_rate(speed)
	queue_redraw()


func set_rate(speed: float) -> void:
	if _arrival != null and _arrival.is_valid():
		_arrival.set_speed_scale(speed)


func _draw() -> void:
	var tone: Color = TONES[_kind]
	var active := (_button.is_hovered() or _button.has_focus(true)) and not _button.disabled
	var fill := Palette.FIELD_BG.lerp(tone, 0.19 if active else 0.07)
	draw_style_box(Palette.pixel_box(fill, Palette.GOLD_BRIGHT if active else tone.darkened(0.25), 0), Rect2(Vector2.ZERO, size))
	var center := Vector2(floorf(size.x / 2), 0)
	var point := center + Vector2(0, 54 if active else 58)
	for i in range(12, 0, -1):
		draw_circle(point, 14 + i * 3, Color(tone, 0.04 if active else 0.02))
	Art.icon(self, ShopArt.icon(_kind), point, 3)
	Art.text(self, _caption, center + Vector2(0, 119), tone, 24)
	Art.text(self, _effect, center + Vector2(0, 144), Palette.MUTED)
	draw_rect(Rect2(9, 163, size.x - 18, 32), Palette.FIELD_BG)
	Art.text(self, _change, center + Vector2(0, 179), Palette.GOLD_BRIGHT if active else Palette.TEXT)
	if active:
		for side: int in [-1, 1]:
			for i in 4:
				draw_rect(Rect2(point.x + side * (70 - 2 * i), point.y - 7 + 2 * i, 2, 14 - 4 * i), tone)
