class_name BattlePanel
extends PanelContainer

signal action_requested(action: Dictionary)
signal skip_requested

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Modal = preload("res://scripts/ui/phase_modal.gd")
const Catalog = preload("res://scripts/data/content_catalog.gd")
const Combatant = preload("res://scripts/ui/battle_combatant.gd")

const Playback = preload("res://scripts/anim/playback_controller.gd")
const Visual = preload("res://scripts/anim/visual_state.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const Face = preload("res://scripts/ui/roll_face.gd")
const HandRailNode = preload("res://scripts/ui/hand_rail.gd")
const ScrollCardNode = preload("res://scripts/ui/scroll_card.gd")
const KIND_LABELS := {"pve": "山路遭遇", "boss": "最终决战", "pvp": "旅者相遇战"}

@onready var title: Label = %Title
@onready var kicker: Label = %Kicker
@onready var initiative: Label = %Initiative
@onready var round_label: Label = %Round
@onready var side_a: Combatant = %SideA
@onready var side_b: Combatant = %SideB
@onready var prompt: Label = %Prompt
@onready var skip: Button = %Skip
var hand := HandRailNode.new()
@onready var confirm: Button = %Confirm
@onready var log_text: Label = %LogText
@onready var result: PanelContainer = %Result
@onready var result_text: Label = %ResultText
var _log_key: Array = []
var _last_log_event := -1
var _buttons: Dictionary[String, ScrollCardNode] = {}
var _selected: Array[String] = []
var _choice_hint := ""
var _peeked_card := ""
var _draft_key: Array = []
var _choosing_side := ""


func _ready() -> void:
	add_theme_stylebox_override("panel", Palette.flat_box(Palette.CLEAR_BACKGROUND, Palette.INK, 0, 0))
	%Header.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.WOOD, Palette.STATUS_FRAME, 8))
	%Arena.add_theme_stylebox_override("panel", Palette.flat_box(Palette.INK, Palette.INK, 2, 2))
	%Actions.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.WOOD, Palette.DOCK_FRAME, 8))
	%Beat.add_theme_stylebox_override("panel", Palette.flat_box(Palette.WOOD_DARK, Palette.BORDER, 1, 5))
	result.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.INK, Palette.GOLD, 8))
	%Journal.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.PARCHMENT, Palette.PARCHMENT_LINE, 10))
	%LogHeading.add_theme_color_override("font_color", Palette.PARCHMENT_TITLE)
	log_text.add_theme_color_override("font_color", Palette.PARCHMENT_TEXT)
	log_text.add_theme_constant_override("line_spacing", 4)
	%EncounterIcon.texture = Sprites.scaled("sword", 24)
	%LogIcon.texture = Sprites.scaled("scroll", 12)
	Palette.apply_text_shadow(title, 2)
	Palette.apply_text_shadow(round_label, 2)
	Palette.apply_text_shadow(%BeatText, 1)
	side_a.setup_side("a")
	side_b.setup_side("b")
	%Cards.add_child(hand)
	hand.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm.set_script(Palette.CenteredIconButton)
	confirm.icon = Sprites.scaled("d6", 24)
	confirm.add_theme_stylebox_override("normal", Palette.primary_button_style())
	confirm.add_theme_stylebox_override("hover", Palette.primary_button_style(Palette.PRIMARY_HOVER_BG))
	confirm.add_theme_stylebox_override("pressed", Palette.primary_button_style(Palette.PRIMARY_PRESSED_BG, Palette.PRIMARY_PRESSED_BG))
	Palette.add_shadowed_caption(confirm, 1, {&"font_color": Palette.PRIMARY_TEXT, &"font_pressed_color": Palette.PRIMARY_PRESSED_TEXT})
	confirm.pressed.connect(_submit)
	skip.pressed.connect(skip_requested.emit)


func reserve_seat_banner(enabled: bool) -> void:
	var inset := 20 if enabled else 8
	if $Margin.get_theme_constant("margin_top") != inset:
		$Margin.add_theme_constant_override("margin_top", inset)


func set_game_state(state: Dictionary, viewer: String, playback: Playback) -> void:
	var battle := playback.lingering_battle
	visible = not battle.is_empty()
	if not visible:
		_draft_key.clear()
		_log_key.clear()
		_selected.clear()
		_sync_cards({}, false)
		return
	var players: Dictionary = state.get("players", {})
	var a: Dictionary = players.get(battle.get("aPlayerId", ""), {})
	var b: Dictionary = players.get(battle.get("bPlayerId", ""), {})
	if battle.has("enemyId"):
		b = playback.lingering_battle_enemy
		if b.is_empty():
			b = Catalog.enemy_info(battle.enemyId)

	var pending := playback.queue.pending_events()
	var current := playback.queue.current_event()
	# In PvP the next player takes over only after the handover finishes.
	if current.get("type") == "battleRoundAdvanced" and battle.kind == "pvp":
		pending.push_front(current)
	var timeline := Visual.battle_timeline(playback.queue.seen_events())
	var attacker := Visual.visual_attacker(battle, pending)
	var shown_round := Visual.visual_battle_round(battle, pending)
	side_a.portrait.texture = Sprites.traveler(Color.from_string(a.get("color", ""), Palette.PIECE_FALLBACK), 128)
	if not battle.has("enemyId"):
		side_b.portrait.texture = Sprites.traveler(Color.from_string(b.get("color", ""), Palette.PIECE_FALLBACK), 128)
	elif battle.enemyId == "slime":
		side_b.portrait.texture = Sprites.scaled("slime", 128)
	else:
		side_b.portrait.texture = Sprites.boss(battle.enemyId, 128) if battle.kind == "boss" else Sprites.scaled("skull", 128)
	kicker.text = KIND_LABELS.get(battle.get("kind", ""), "山路遭遇")
	title.text = "%s VS %s" % [a.get("name", "—"), b.get("name", "—")]
	if battle.has("tileIndex"):
		for tile: Dictionary in state.get("map", {}).get("tiles", []):
			if int(tile.id) == int(battle.tileIndex):
				title.text = tile.get("label", title.text)
				break
	title.tooltip_text = title.text
	round_label.text = "第 %d 轮" % shown_round
	initiative.text = "先攻 %d : %d" % [battle.get("initiativeA", 0), battle.get("initiativeB", 0)]
	if not Visual.first_of_type(pending, "initiativeRolled").is_empty():
		initiative.text = "准备掷先攻骰"
	if current.get("type") == "battleEnded" and current.get("outcome") == "playerWon":
		initiative.text = "战斗胜利"
	var attack := Visual.visual_roll("attack", timeline, pending)
	var defense := Visual.visual_roll("defense", timeline, pending)
	side_a.show_stats(a, Visual.visual_battle_hp(battle, "a", pending), "a", attacker, current, attack if attacker == "a" else defense)
	side_b.show_stats(b, Visual.visual_battle_hp(battle, "b", pending), "b", attacker, current, attack if attacker == "b" else defense)
	_show_status(battle)
	_update_result(current, attack, defense)
	var log_key := [playback.battle_instance, viewer]
	if _log_key != log_key:
		_log_key = log_key
		_last_log_event = -1
		log_text.text = ""
	if not playback.is_playing():
		log_text.text = "\n".join(battle.get("log", []))
	animate(current, playback.queue.progress())
	skip.visible = playback.is_playing()

	var choosing_side := ""
	if state.phase.kind == "battle" and shown_round == int(battle.get("round", 0)):
		choosing_side = _pending_side(battle)
	var key := [
		playback.battle_instance, state.get("turn"), battle.get("kind"), battle.get("aPlayerId"),
		battle.get("bPlayerId"), battle.get("enemyId"), battle.get("round"), choosing_side, viewer,
	]
	if _draft_key != key:
		_selected.clear()
		hand.page = 0
		hand.queue_sort()
		_peeked_card = ""
		_draft_key = key
	_choosing_side = choosing_side
	_show_choice(state, battle, viewer, playback.is_playing())
	%Beat.visible = not hand.visible
	var actor_name: String = (a if attacker == "a" else b).get("name", "旅者")
	%BeatText.text = "%s进攻" % actor_name
	%BeatIcon.texture = Sprites.scaled("sword", 24)
	if not prompt.visible:
		%BeatText.text = _beat_caption(current, actor_name)
	elif confirm.visible and not hand.visible:
		%BeatIcon.texture = Sprites.scaled("scroll", 24)
	var beat_width := Palette.FONT.get_string_size(%BeatText.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	%BeatText.add_theme_font_size_override("font_size", 24 if beat_width < 360 else 12)


func animate(event: Dictionary, progress: float) -> void:
	if not visible:
		return
	side_a.animate("a", event, progress)
	side_b.animate("b", event, progress)
	if event.get("type") == "initiativeRolled":
		if progress < Face.LAND_AT:
			initiative.text = "掷先攻骰…"
		else:
			var first := side_a if event.get("firstAttacker") == "a" else side_b
			initiative.text = "先攻 %d : %d   ·   %s先行动" % [int(event.get("rollA", 0)), int(event.get("rollB", 0)), first.heading.text.get_slice(" · ", 0)]
	_record_beat(event, progress)


func _update_result(event: Dictionary, attack: Dictionary, defense: Dictionary) -> void:
	result.visible = event.get("type") == "battleDamage"
	if not result.visible:
		return
	var amount := int(event.get("amount", 0))
	result_text.text = "防住" if amount == 0 else "伤害 %d" % amount
	if attack.has("total") and defense.has("total") and defense.get("side") == event.get("targetSide") and attack.get("side") != defense.get("side"):
		var offense := int(attack.total)
		var guard := int(defense.total)
		if amount > 0 and offense - guard == amount:
			result_text.text = "攻 %d − 防 %d = %d" % [offense, guard, amount]
		else:
			result_text.text = "攻 %d   防 %d   ·   %s" % [offense, guard, result_text.text]


func _beat_caption(event: Dictionary, actor_name: String) -> String:
	match event.get("type"):
		"battleStarted", "initiativeRolled": return "双方正在决定先攻"
		"attackRolled": return "%s掷攻击骰" % actor_name
		"defenseRolled": return "防守方掷防御骰"
		"battleDamage":
			var target := side_a if event.get("targetSide") == "a" else side_b
			var actor := target.heading.text.get_slice(" · ", 0)
			return "%s挡住了这一击" % actor if event.get("amount", 0) == 0 else "%s受到 %d 点伤害" % [actor, event.amount]
		"battleHealed": return "恢复生命"
		"battleEnded": return "战斗结束"
	return "等待战斗结算"


## RoomView 中的完整日志可能已经包含下一击，播放时只写入已揭示的结果。
func _record_beat(event: Dictionary, progress: float) -> void:
	var id := int(event.get("id", -1))
	if id <= _last_log_event:
		return
	var line := ""
	match event.get("type"):
		"initiativeRolled":
			if progress < Face.LAND_AT:
				return
			line = initiative.text
		"attackRolled", "defenseRolled":
			if progress < Face.LAND_AT:
				return
			var roller := side_a if event.get("side") == "a" else side_b
			var role := "攻击" if event.type == "attackRolled" else "防御"
			line = "%s · %s合计 %d" % [roller.heading.text.get_slice(" · ", 0), role, int(event.total)]
		"battleDamage", "battleHealed":
			var target := side_a if event.get("targetSide") == "a" else side_b
			line = "%s · %s" % [target.heading.text.get_slice(" · ", 0), target.health.text]
		"battleEnded":
			line = "战斗胜利" if event.get("outcome") == "playerWon" else "战斗结束"
	_last_log_event = id
	if not line.is_empty():
		log_text.text = line if log_text.text.is_empty() else line + "\n" + log_text.text


func _show_status(battle: Dictionary) -> void:
	var penalty := int(battle.get("nextPlayerAttackPenalty", 0))
	side_a.status.visible = penalty > 0
	side_a.status.text = "霜冻侵蚀 · 下一次攻击 -%d" % penalty if penalty > 0 else ""
	var lines := PackedStringArray()
	if battle.get("enemyId") == "uncannyFlesh":
		lines.append("崩解倒计时 %d / 3 次攻击" % mini(3, int(battle.get("enemyAttacksPerformed", 0))))
	var affix := Catalog.affix_info(battle.get("enemyAffix", ""))
	if not affix.is_empty():
		lines.append("%s · 怪物词条 · %s  %s" % [affix.rarity, affix.name, Modal.card_description(affix)])
	side_b.status.text = "\n".join(lines)
	side_b.status.visible = not lines.is_empty()


func _pending_side(battle: Dictionary) -> String:
	var attacker: String = battle.get("attacker", "a")
	for side: String in [attacker, "b" if attacker == "a" else "a"]:
		if battle.get("choice" + side.to_upper(), {}).get("status") == "pending":
			return side
	return ""


func _show_choice(state: Dictionary, battle: Dictionary, viewer: String, playing: bool) -> void:
	var owner: String = battle.get(_choosing_side + "PlayerId", "")
	var mine := not _choosing_side.is_empty() and owner == viewer and not viewer.is_empty()
	var cards := {}
	prompt.visible = not _choosing_side.is_empty()
	_choice_hint = ""
	if mine:
		var timing := "beforeAttackRoll" if _choosing_side == battle.attacker else "beforeDefenseRoll"
		var allowed: Array = state.get("viewerPlayableScrollIds", {}).get(timing, [])
		for scroll: Dictionary in state.players[viewer].scrolls:
			if not scroll.get("hidden", false) and scroll.instanceId in allowed:
				cards[scroll.instanceId] = Catalog.scroll_info(scroll.kind)
		_choice_hint = "选择本轮卷轴，可多选。" if not cards.is_empty() else "本轮无可用卷轴"
		var other := "choiceB" if _choosing_side == "a" else "choiceA"
		if battle.get(other, {}).get("status", "pending") != "pending":
			_choice_hint += "  对方已提交"
	elif prompt.visible:
		_choice_hint = "等待%s决定是否使用卷轴……" % state.players.get(owner, {}).get("name", "旅者")
	_sync_cards(cards, playing)
	hand.visible = mine and not cards.is_empty()
	confirm.visible = mine
	confirm.disabled = playing or not mine
	_update_confirm_text()


func _sync_cards(cards: Dictionary, playing: bool) -> void:
	for id: String in _buttons.keys():
		if not cards.has(id):
			var old := _buttons[id]
			_buttons.erase(id)
			if _peeked_card == id:
				_peeked_card = ""
			hand.remove_child(old)
			old.queue_free()
			_selected.erase(id)
	var index := 0
	for id: String in cards:
		if not _buttons.has(id):
			var button := ScrollCardNode.new()
			button.toggle_mode = true
			button.pressed.connect(_toggle.bind(id))
			button.mouse_entered.connect(_peek.bind(id))
			button.focus_entered.connect(_peek.bind(id))
			button.mouse_exited.connect(_unpeek.bind(id))
			button.focus_exited.connect(_unpeek.bind(id))
			hand.add_child(button)
			_buttons[id] = button
		var button := _buttons[id]
		var info: Dictionary = cards[id]
		button.show_card(info, not playing)
		button.tooltip_text = "%s · %s · %s\n%s" % [info.name, info.rarity, info.categorySigil, Modal.card_description(info)]
		button.accessibility_name = info.name
		button.accessibility_description = button.tooltip_text
		button.disabled = playing
		button.set_chosen(id in _selected)
		if button.get_index() != index:
			hand.move_child(button, index)
		index += 1
	_update_hand_hint()


func _peek(id: String) -> void:
	_peeked_card = id
	_update_hand_hint()


func _unpeek(id: String) -> void:
	if id == _peeked_card:
		_peeked_card = ""
		_update_hand_hint()


func _update_hand_hint() -> void:
	var card := _buttons.get(_peeked_card) as ScrollCardNode
	prompt.text = card.tooltip_text if card != null else _choice_hint


func _toggle(id: String) -> void:
	if not hand.is_visible_in_tree() or not _buttons.has(id) or _buttons[id].disabled:
		return
	if id in _selected:
		_selected.erase(id)
	else:
		_selected.append(id)
	_buttons[id].set_chosen(id in _selected)
	_update_confirm_text()


func _update_confirm_text() -> void:
	confirm.text = "直接投骰" if _selected.is_empty() else "打出并确认 · %d" % _selected.size()


func _submit() -> void:
	if confirm.is_visible_in_tree() and not confirm.disabled:
		action_requested.emit({"type": "submitScrollChoice", "side": _choosing_side, "instanceIds": _selected.duplicate()})
