extends VBoxContainer

## 战利品和弃牌均先在本地单选。只有明确确认后才向房主发送动作。
signal confirmed(action: Dictionary)

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Journey = preload("res://scripts/client/ui/art/journey_art.gd")
const Spark = preload("res://scripts/client/ui/art/pixel_sparks.gd")
const Choices = preload("res://scripts/client/ui/common/item_choices.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")

var gold := LootCard.new("掠夺金币", "purse", Palette.GOLD)
var scroll := LootCard.new("夺取卷轴", "mystery", Palette.ARCANE)
var life := LootCard.new("汲取生命", "maxHp", Palette.DANGER)
var list := ScrollContainer.new()
var scrolls := Choices.new("卷轴", true)
var description := Label.new()
var confirm := Button.new()
var _rewards := HBoxContainer.new()
var _buttons := {"gold":gold, "scroll":scroll, "hp":life}
var _offers := {}
var _selected := ""
var _locked := false
var _discard := false
var _hovered: Button


class LootCard extends Button:
	var caption: String
	var picture: Texture2D
	var tone: Color
	var gain: String
	var hint: String

	func _init(title: String, art: String, accent: Color) -> void:
		caption = title
		picture = Art.icon(art)
		tone = accent
		toggle_mode = true
		size_flags_horizontal = SIZE_EXPAND_FILL
		custom_minimum_size.y = 220
		texture_filter = TEXTURE_FILTER_NEAREST
		var empty := StyleBoxEmpty.new()
		for mode in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
			add_theme_stylebox_override(mode, empty)

	func present(value: String, note: String) -> void:
		gain = value
		hint = note
		accessibility_name = caption + " · " + gain
		accessibility_description = hint
		queue_redraw()

	func _draw() -> void:
		var active := not disabled and (is_hovered() or has_focus(true))
		var selected := button_pressed
		var accent := Palette.BUTTON_DISABLED_TEXT if disabled else tone
		var line := Palette.GOLD_BRIGHT if selected else (accent if active else accent.darkened(0.40))
		var fill := Palette.FIELD_BG.lerp(accent, 0.20 if selected or active else 0.09)
		var rect := Rect2(0, 8, size.x, size.y - 18)
		draw_style_box(Palette.pixel_box(fill, line, 0, Palette.INK), rect)
		if selected:
			draw_rect(rect.grow(-7), Palette.GOLD, false, 2)
		var center := floorf(size.x / 2)
		var point := Vector2(center, floorf(rect.get_center().y) - 12)
		var ink := Palette.MUTED if disabled else Palette.TEXT
		Journey.text(self, caption, Vector2(center, rect.position.y + 33), ink, 24)
		if not disabled:
			for i in range(10, 0, -1):
				draw_circle(point, 14 + i * 4, Color(accent, 0.048 if selected or active else 0.028))
			for offset: Vector2 in [Vector2(-54, -22), Vector2(47, -35), Vector2(57, 14), Vector2(-46, 30)]:
				Spark.star(self, point + offset, 5 if selected else 3, accent)
		draw_texture_rect(picture, Rect2(point - Vector2(48, 48), Vector2(96, 96)), false,
			Color(1, 1, 1, 0.32 if disabled else 1.0))
		var y := rect.end.y - 80
		for side: int in [-1, 1]:
			draw_rect(Rect2(center + (10 if side > 0 else -58), y, 48, 2), line)
		Spark.diamond(self, Vector2(center, y + 1), 5, accent)
		Journey.text(self, gain, Vector2(center, y + 27), accent, 24 if gain.length() <= 8 else 12, int(size.x) - 18)
		Journey.text(self, hint, Vector2(center, y + 56), ink, 12, int(size.x) - 18)


func _init() -> void:
	hide()
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 7)
	_rewards.size_flags_vertical = SIZE_EXPAND_FILL
	_rewards.add_theme_constant_override("separation", 10)
	add_child(_rewards)
	for key: String in _buttons:
		var button: Button = _buttons[key]
		_rewards.add_child(button)
		button.pressed.connect(_select.bind(key))
	list.follow_focus = true
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_vertical = SIZE_EXPAND_FILL
	list.get_v_scroll_bar().value_changed.connect(_scrolled, CONNECT_DEFERRED)
	add_child(list)
	scrolls.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_child(scrolls)
	scrolls.picked.connect(_select)
	scrolls.preview.connect(_preview)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	description.custom_minimum_size.y = 58
	var note_box := Palette.parchment_panel(8)
	note_box.content_margin_top = 6
	note_box.content_margin_bottom = 6
	description.add_theme_stylebox_override("normal", note_box)
	description.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	add_child(description)
	Palette.style_primary_button(confirm, 12)
	confirm.custom_minimum_size = Vector2(224, 36)
	confirm.size_flags_horizontal = SIZE_SHRINK_CENTER
	confirm.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	add_child(confirm)
	confirm.pressed.connect(_confirm)


func clear() -> void:
	hide()
	_selected = ""
	_hovered = null
	_offers.clear()
	scrolls.set_cards([])
	list.scroll_vertical = 0
	description.text = ""
	confirm.text = ""
	confirm.disabled = true


func present_discard(player: Dictionary, choice: Dictionary, locked: bool) -> void:
	show()
	_discard = true
	_locked = locked
	_rewards.hide()
	description.show()
	list.show()
	_offers.clear()
	var cards: Array = player.scrolls.filter(func(item: Dictionary) -> bool:
		return not item.get("hidden", false) and item.instanceId in choice.candidateIds)
	scrolls.set_cards(cards)
	for item: Dictionary in cards:
		var button: Button = scrolls._buttons[item.instanceId]
		_offers[item.instanceId] = {"name":button.accessibility_name, "description":button.accessibility_description,
			"action":{"type":"chooseScrollDiscard", "instanceId":item.instanceId}}
	_sync()


func present_loot(winner: Dictionary, loser: Dictionary, amounts: Dictionary, locked: bool) -> void:
	show()
	_discard = false
	_locked = locked
	list.hide()
	description.hide()
	_rewards.show()
	_offers.clear()
	var coins := int(amounts.gold)
	var hp := int(amounts.hp)
	var rate: int = Rules.load_rules().economy.pvpTransferPercent
	_reward("gold", coins > 0, "%d 金币" % coins, "对方金币的 %d%%" % rate if coins else "对方金币不足")
	_reward("scroll", amounts.scroll > 0, "随机 1 张", "对方有 %d 张手牌" % loser.scrolls.size() if amounts.scroll else "对方没有卷轴")
	_reward("hp", hp > 0, "%d 点生命" % hp, "生命 %d → %d" % [winner.hp, winner.hp + hp] if hp
		else ("你已满血" if winner.hp == winner.maxHp else "对方仅剩 1 点生命"))
	_sync()


func _reward(key: String, available: bool, value: String, hint: String) -> void:
	var card: LootCard = _buttons[key]
	card.present(value if available else "不可领取", hint)
	if available:
		_offers[key] = {"name":card.caption, "action":{"type":"choosePvpPenalty", "choice":key}}


func _select(id: String) -> void:
	if _locked or not _offers.has(id) or not is_visible_in_tree():
		return
	_selected = "" if id == _selected else id
	_sync()


func _sync() -> void:
	if not _offers.has(_selected):
		_selected = ""
	if _discard:
		scrolls.mark_only(_selected, _locked)
	else:
		for key: String in _buttons:
			var button: Button = _buttons[key]
			button.disabled = _locked or not _offers.has(key)
			button.mouse_default_cursor_shape = CURSOR_ARROW if button.disabled else CURSOR_POINTING_HAND
			button.set_pressed_no_signal(_selected == key)
	confirm.disabled = _locked or _selected.is_empty()
	confirm.text = "确认弃牌" if _discard else "确认领取"
	if not _selected.is_empty():
		confirm.text += "    ·    " + str(_offers[_selected].name)
	if _discard:
		_preview(null)


func _scrolled(_value: float) -> void:
	if not is_visible_in_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and list.is_ancestor_of(focus) and not list.get_global_rect().intersects(focus.get_global_rect()):
		focus.release_focus()
	if is_instance_valid(_hovered) and not list.get_global_rect().intersects(_hovered.get_global_rect()):
		_preview(null)


func _preview(button: Button) -> void:
	if not _discard:
		return
	_hovered = button
	var key := _selected
	if button != null:
		key = scrolls._buttons.find_key(button)
	if not _offers.has(key):
		description.text = "选择一张卷轴，确认后弃掉。"
		description.add_theme_color_override("font_color", Palette.PARCHMENT_MUTED)
		return
	var offer: Dictionary = _offers[key]
	description.add_theme_color_override("font_color", Palette.PARCHMENT_INK)
	description.text = "%s    ·    %s" % [offer.name, offer.description]


func _confirm() -> void:
	if confirm.is_visible_in_tree() and not confirm.disabled and _offers.has(_selected):
		confirmed.emit(_offers[_selected].action.duplicate())
