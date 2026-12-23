class_name BattlePanel
extends Control

signal action_requested(action: Dictionary)
signal inspected(side: String)

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Combatant = preload("res://scripts/client/ui/battle/battle_combatant.gd")
const BattleDuel = preload("res://scripts/client/ui/battle/battle_duel.gd")

const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const HandRailNode = preload("res://scripts/client/ui/common/hand_rail.gd")
const ScrollCardNode = preload("res://scripts/client/ui/common/scroll_card.gd")
const Journal = preload("res://scripts/client/ui/battle/battle_journal.gd")
const Opening = preload("res://scripts/client/ui/battle/battle_opening.gd")
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
const DragonStrike = preload("res://scripts/client/ui/battle/dragon_strike.gd")
const ScrollCast = preload("res://scripts/client/ui/effects/scroll_cast.gd")
const HANDOFF_SECONDS := 2.8

@onready var opening: Opening = %Opening
@onready var initiative: Label = %Initiative
@onready var side_a: Combatant = %SideA
@onready var side_b: Combatant = %SideB
@onready var journal_note: Label = %JournalNote
@onready var beat_text: Label = %BeatText
@onready var duel: BattleDuel = %Duel
@onready var confirm: Button = %Confirm
@onready var retreat: Button = %Retreat
@onready var retreat_review: CenterContainer = %RetreatReview
@onready var count_badge: Label = %Count
@onready var minimize: Button = %Minimize
@onready var log_button: Button = %LogHeading
@onready var log_preview: Label = %LogPreview
@onready var log_text: Label = %LogText

var presentation_rate := 1.0
var hand := HandRailNode.new(true)
var journal := Journal.new()
var strike := DragonStrike.new()
var cast := ScrollCast.new()
var _buttons: Dictionary[String, ScrollCardNode] = {}
var _selected: Array[String] = []
var _submission_note := ""
var _peeked_card := ""
var _draft_key: Array = []
var viewer_side := ""
var spectator_minimized := false
var _choosing_side := ""
var _round_attacker := ""
var _both_standing := false
var _verdict := false
var _preparing_thrust := false
var _opening := false
var _last_viewer := ""
var _handoff := ""
var _handoff_remaining := 0.0
var _playing := false
var _request_pending := false
var _pvp := false


func _ready() -> void:
	set_process(false)
	Palette.style_ghost_button(minimize)
	minimize.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	log_button.toggled.connect(_set_journal_expanded)
	log_text.add_theme_constant_override("line_spacing", 6)
	%Journal.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.PANEL, Palette.BORDER_WARM, 14))
	log_text.minimum_size_changed.connect(_fit_journal)
	resized.connect(_fit_journal)
	side_a.resized.connect(_fit_journal)
	side_a.resized.connect(_place_prompts)
	for label: Label in [beat_text, journal_note, log_preview, log_text, count_badge, %ToolHint]:
		Palette.apply_text_outline(label, 1)
	for label: Label in [initiative, duel]:
		Palette.apply_text_outline(label, 2)
	duel.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	side_a.inspect_button.pressed.connect(inspected.emit.bind("a"))
	side_b.inspect_button.pressed.connect(inspected.emit.bind("b"))
	side_a.setup_side("a")
	side_b.setup_side("b")
	# 前臂压在肩颈和石沿前，飘字、骰子和结算判定留在动作上方。
	side_b.add_child(strike)
	side_b.move_child(strike, 1)
	$Stage.add_child(cast)
	%Cards.add_child(hand)
	hand.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	confirm.add_theme_stylebox_override("normal", Palette.primary_button_style())
	confirm.add_theme_stylebox_override("hover", Palette.primary_button_style(Palette.PRIMARY_HOVER_BG))
	confirm.add_theme_stylebox_override("pressed", Palette.primary_button_style(Palette.PRIMARY_PRESSED_BG, Palette.PRIMARY_PRESSED_BG))
	confirm.add_theme_stylebox_override("disabled", Palette.pixel_box(Palette.PANEL, Palette.BORDER, 4))
	count_badge.add_theme_stylebox_override("normal", Palette.pixel_box(Palette.WOOD, Palette.GOLD_BRIGHT, 3))
	count_badge.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	confirm.pressed.connect(_submit)
	confirm.focus_entered.connect(_update_hand_hint)
	confirm.focus_exited.connect(_update_hand_hint)
	Palette.style_ghost_button(retreat)
	retreat.icon = Sprites.scaled("tent", 24)
	retreat.accessibility_description = retreat.tooltip_text
	Palette.style_primary_button(%KeepFighting, Palette.FONT_SIZE)
	Palette.style_ghost_button(%ConfirmRetreat)
	%ConfirmRetreat.add_theme_color_override("font_color", Palette.DANGER)
	%RetreatReview/Panel.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.PANEL, Palette.BORDER_WARM, 16))
	for button: Button in [retreat, %KeepFighting, %ConfirmRetreat]:
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	retreat.pressed.connect(_review_retreat)
	%KeepFighting.pressed.connect(_cancel_retreat)
	%ConfirmRetreat.pressed.connect(_retreat)
	visibility_changed.connect(_hide_tool_hint)


func bind_tools(menu: Button, speed: Button) -> void:
	for button: Button in [menu, speed, log_button]:
		button.focus_entered.connect(_tool_focus.bind(button))
		button.focus_exited.connect(_hide_tool_hint)
		if button != menu:
			button.pressed.connect(_tool_focus.bind(button))


func _tool_focus(button: Button) -> void:
	%ToolHint.visible = is_visible_in_tree() and button.has_focus() and not %Journal.visible
	%ToolHint.text = button.tooltip_text


func _hide_tool_hint() -> void:
	%ToolHint.hide()


func _set_journal_expanded(expanded: bool) -> void:
	%Journal.visible = expanded
	log_button.accessibility_description = "收起战斗记录" if expanded else "查看完整战斗记录"
	log_button.tooltip_text = log_button.accessibility_description
	if expanded:
		_hide_tool_hint()
		%LogScroll.scroll_vertical = 0
		_fit_journal()
	_update_hand_hint()


func _fit_journal() -> void:
	if not %Journal.visible:
		return
	var half_width := minf(260, floorf(size.x * 0.1875))
	if side_a.giant:
		var width := clampf(floorf(size.x * 0.315), 300, 450)
		if side_a.summit:
			# 超宽画布的龙头仍靠右，记录面板只覆盖眼睛右侧的翼根。
			width = minf(width, 180 * side_a.summit.step)
		%Journal.offset_right = floorf(size.x / 2) - 12
		%Journal.offset_left = %Journal.offset_right - width
	else:
		%Journal.offset_left = -half_width
		%Journal.offset_right = half_width
	var body_height := ceilf(log_text.get_combined_minimum_size().y)
	var header_height: float = %Journal.get_combined_minimum_size().y
	%Journal.offset_bottom = minf(size.y - 164, %Journal.offset_top + header_height + body_height + 4)


func _place_prompts() -> void:
	$Stage/Scenery.fit_field(side_a.size)
	var field := side_a.size
	var baseline := Giants.midpoint(field) if side_a.giant else minf(floorf(field.y / 2), field.y - 218)
	var center := 0.0
	if side_a.summit:
		baseline = side_a.summit.exchange.y
		center = side_a.summit.exchange.x - field.x / 2
	duel.arrow_pixel = Giants.unit(field)
	var verdict := side_a.summit.verdict - Vector2(field.x / 2, 0) if side_a.summit and _verdict else Vector2(center, baseline)
	duel.offset_left = verdict.x - 100
	duel.offset_right = verdict.x + 100
	var half_line := 24 if side_a.summit else 21
	duel.offset_top = verdict.y - half_line
	duel.offset_bottom = verdict.y + half_line
	var half_height := 8 if side_a.giant else 28
	if side_a.summit:
		baseline -= 10 * Giants.unit(field) + 12
	initiative.offset_left = center - 174
	initiative.offset_right = center + 174
	initiative.offset_top = baseline - half_height
	initiative.offset_bottom = baseline + half_height


func _review_retreat() -> void:
	if not retreat.is_visible_in_tree() or retreat.disabled:
		return
	close_popups()
	%Actions.hide()
	retreat_review.show()
	%KeepFighting.grab_focus()


func _cancel_retreat() -> void:
	retreat_review.hide()
	%Actions.show()
	if retreat.is_visible_in_tree() and not retreat.disabled:
		retreat.grab_focus()


func _retreat() -> void:
	if retreat_review.is_visible_in_tree() and not _request_pending and not _playing:
		set_request_pending(true)
		action_requested.emit({"type":"retreatPve"})


func close_popups() -> bool:
	var was_open := log_button.button_pressed or retreat_review.visible
	if retreat_review.visible:
		_cancel_retreat()
	log_button.button_pressed = false
	_hide_tool_hint()
	return was_open


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not %Journal.visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not %Journal.get_global_rect().has_point(event.position) and not log_button.get_global_rect().has_point(event.position):
			close_popups()
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		var step := maxi(1, int(%LogScroll.size.y) - 24)
		%LogScroll.scroll_vertical += step if event.keycode == KEY_PAGEDOWN else -step
		get_viewport().set_input_as_handled()


func _render_log() -> void:
	log_text.text = journal.full_text()
	%Journal/Column/Heading.text = "战斗记录" if not log_text.text.is_empty() else "等待首次结算"
	log_preview.text = journal.latest
	_update_hand_hint()


func _process(delta: float) -> void:
	# 交接只提示，不占用事件队列或延迟出牌。
	if _playing:
		return
	_handoff_remaining -= delta * presentation_rate
	if _handoff_remaining <= 0.0:
		_clear_handoff()
		_update_hand_hint()


func _clear_handoff() -> void:
	_handoff = ""
	_handoff_remaining = 0.0
	set_process(false)


func set_game_state(state: Dictionary, viewer: String, playback: Playback, same_screen := false,
		request_pending := false, minimized := false) -> void:
	_request_pending = request_pending
	var battle := playback.lingering_battle
	viewer_side = ""
	if not viewer.is_empty():
		if viewer == battle.get("aPlayerId"):
			viewer_side = "a"
		elif viewer == battle.get("bPlayerId"):
			viewer_side = "b"
	# 收起观战仍接收新回合和战斗记录。只有战斗真正结束才清空演出。
	minimize.visible = not same_screen and not battle.is_empty() and viewer_side.is_empty() and state.get("players", {}).has(viewer)
	spectator_minimized = minimize.visible and minimized
	visible = not battle.is_empty() and not spectator_minimized
	var handoff := same_screen and not _last_viewer.is_empty() and viewer != _last_viewer
	if not battle.is_empty() or state.get("phase", {}).get("kind") != "battle":
		_last_viewer = viewer
	if battle.is_empty():
		_clear_handoff()
		cast.clear()
		close_popups()
		opening.hide()
		initiative.hide()
		$Stage.position = Vector2.ZERO
		strike.present(null, -1.0)
		for fighter: Combatant in [side_a, side_b]:
			fighter.cast.hide()
			fighter.cast_icon.texture = null
			fighter.cast_name.text = ""
			fighter.set_stance("", false)
			fighter.portrait.position = Vector2.ZERO
		_draft_key.clear()
		journal.reset()
		_selected.clear()
		_submission_note = ""
		_sync_cards({}, false)
		_render_log()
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
	var progress := playback.queue.progress()
	var approaching := Visual.claw_approaching(current, progress)
	if approaching:
		pending.push_front(current)
	var kind: String = current.get("type", "")
	var attacker := Visual.visual_attacker(battle, pending)
	# 交接开始时同步切换金圈和日志回合，落地后才给新一方出牌。
	if kind == "battleRoundAdvanced":
		attacker = current.get("attacker", attacker)
	_round_attacker = attacker
	var timeline := Visual.battle_timeline(playback.queue.seen_events())
	var shown_round := Visual.visual_battle_round(battle, pending)
	var giant_id: String = battle.get("enemyId", "") if battle.get("kind") == "boss" else ""
	if not Giants.PORTRAITS.has(giant_id):
		giant_id = ""
	var giant := not giant_id.is_empty()
	if giant != side_a.giant:
		$Stage/Margin.add_theme_constant_override("margin_top", 0 if giant else 54)
	duel.vertical = giant_id == "frostFang"
	duel.inline_dice = giant_id == "dragon"
	# 只有紧接本次防御骰的正常攻防才起跳，卷轴直伤、断线回座都不补演。
	var following: Dictionary = {} if pending.is_empty() else pending.front()
	_preparing_thrust = duel.inline_dice and kind == "defenseRolled" and current.get("side") == "b" \
		and following.get("type") == "battleDamage" and following.get("targetSide") == "b"
	side_b.get_parent_control().clip_contents = not duel.inline_dice
	var color := Color.from_string(a.get("color", ""), Palette.PIECE_FALLBACK)
	side_a.set_portrait(Giants.traveler(color, Giants.SUMMIT_HERO if duel.inline_dice else Giants.BACK) if giant else Sprites.battle_traveler(color), giant_id)
	if giant:
		side_b.set_portrait(Giants.PORTRAITS[giant_id], giant_id)
	elif not battle.has("enemyId"):
		side_b.set_portrait(Sprites.battle_traveler(Color.from_string(b.get("color", ""), Palette.PIECE_FALLBACK), true))
	else:
		var is_boss: bool = battle.get("kind") == "boss"
		side_b.set_portrait(Sprites.battle_enemy(battle.enemyId, is_boss))
	var region: String = battle.get("stageId", "foothill")
	var tile_id := int(battle.get("tileIndex", a.get("position", -1)))
	for tile: Dictionary in state.get("map", {}).get("tiles", []):
		if int(tile.id) == tile_id:
			region = tile.get("region", region)
			break
	if battle.get("kind") == "boss":
		region = $Stage/Scenery.BOSS_REGIONS.get(battle.get("enemyId"), region)
	$Stage/Scenery.set_region(region, giant_id)
	var initiative_pending := pending.any(func(ev): return ev.type in ["initiativeRolled", "initiativeGranted"])
	_opening = initiative_pending or kind in ["battleStarted", "initiativeRolled", "initiativeGranted"]
	opening.visible = kind == "battleStarted"
	initiative.visible = kind in ["initiativeRolled", "initiativeGranted"]
	side_b.boss_name.visible = giant and not opening.visible
	_place_prompts()
	var actors := {}
	for side: String in ["a", "b"]:
		var actor := side_a if side == "a" else side_b
		if battle.has(side + "PlayerId"):
			actors[battle[side + "PlayerId"]] = actor.portrait
		actor.cast.visible = current.has("castCards") and current.playerId == battle.get(side + "PlayerId")
		if actor.cast.visible:
			actor.cast_name.text = Catalog.scroll_name(current.kind)
			actor.cast_icon.texture = Sprites.scroll_badge(Catalog.scroll_info(current.kind))
		else:
			actor.cast_icon.texture = null
			actor.cast_name.text = ""
	cast.sync(state, viewer, playback, hand, _buttons, actors, true, giant_id)
	var attack := Visual.visual_roll("attack", timeline, pending)
	var defense := Visual.visual_roll("defense", timeline, pending)
	var hp_a := Visual.visual_battle_hp(battle, "a", pending)
	var hp_b := Visual.visual_battle_hp(battle, "b", pending)
	_both_standing = hp_a > 0 and hp_b > 0
	if initiative_pending or kind in ["battleStarted", "battleEnded"]:
		_round_attacker = ""
	elif kind in ["initiativeRolled", "initiativeGranted"]:
		_round_attacker = current.get("firstAttacker", "")
	var names := {"a": a.get("name", "旅者"), "b": b.get("name", "对手")}
	if journal.sync(playback.battle_instance, viewer, names, state.get("lastEvents", []),
			current, pending, battle.get("log", []), progress, shown_round):
		close_popups()
		_clear_handoff()
	_render_log()
	side_a.show_stats(a, hp_a, "a", attacker, {} if approaching else current, attack if attacker == "a" else defense, false, journal.hit)
	side_b.show_stats(b, hp_b, "b", attacker, current, attack if attacker == "b" else defense, battle.has("enemyId"), journal.hit)
	if opening.visible:
		opening.present(side_a.actor_name, side_b.actor_name, side_a.accent, side_b.accent, giant_id)
	_show_status(battle)
	animate(current, progress)

	var choosing_side := ""
	_pvp = battle.get("kind") == "pvp"
	var changing_seats := _pvp and kind == "battleRoundAdvanced"
	if state.phase.kind == "battle" and not changing_seats and shown_round == int(battle.get("round", 0)):
		choosing_side = _pending_side(battle)
	var key := [
		playback.battle_instance, state.get("turn"), battle.get("kind"), battle.get("aPlayerId"),
		battle.get("bPlayerId"), battle.get("enemyId"), battle.get("round"), choosing_side, viewer,
	]
	if _draft_key != key:
		if retreat_review.visible:
			_cancel_retreat()
		_selected.clear()
		hand.page = 0
		hand.queue_sort()
		_peeked_card = ""
		_draft_key = key
	_choosing_side = choosing_side
	beat_text.text = ""
	%BeatIcon.texture = Sprites.scaled("sword", 24)
	_playing = playback.is_playing()
	if _pvp and handoff and not viewer_side.is_empty():
		# 操作区常驻，换席时不能让上一个人的键盘焦点继续落在提交键上。
		confirm.release_focus()
		_handoff = "请%s接手 · %s" % [players[viewer].name, "进攻" if viewer_side == battle.attacker else "防守"]
		_handoff_remaining = HANDOFF_SECONDS
		set_process(true)
	_show_choice(state, battle, viewer)
	%Beat.visible = not hand.visible and not beat_text.text.is_empty()


func animate(event: Dictionary, progress: float) -> void:
	if not visible:
		return
	cast.animate(progress)
	if journal.reveal(event, progress):
		_render_log()
	var striking := side_b.summit != null and Visual.is_dragon_strike(event)
	var arm_progress := progress if striking else -1.0
	var stopped: bool = striking and event.amount == 0
	if striking:
		if progress < Visual.CLAW_LAND_AT:
			event = {}
		else:
			progress = inverse_lerp(Visual.CLAW_LAND_AT, 1.0, progress)
	var kind: String = event.get("type", "")
	if kind == "battleStarted":
		opening.animate(progress)
	var shake := Vector2.ZERO
	if kind == "battleDamage" and int(event.get("amount", 0)) > 0 and progress * 560 < 120:
		var steps := [Vector2(2, 0), Vector2(-2, 1), Vector2(1, -1), Vector2(-1, 0)]
		shake = steps[floori(progress * 560 / 30)]
	$Stage.position = shake
	var hit: bool = kind == "battleDamage" and journal.hit.get("id") == event.id
	var show_verdict: bool = hit or kind == "battleEnded"
	if _verdict != show_verdict:
		_verdict = show_verdict
		if side_a.summit:
			_place_prompts()
	var paired_hit: bool = hit and journal.hit.paired
	var attacker := _round_attacker
	if kind == "initiativeRolled" and progress < Visual.ROLL_LAND_AT:
		attacker = ""
	var from_attacker: String = event.get("fromAttacker", "") if kind == "battleRoundAdvanced" else ""
	side_a.set_stance(attacker, _both_standing, from_attacker, progress)
	side_b.set_stance(attacker, _both_standing, from_attacker, progress)
	# 防御骰落定后才向前跃起。伤害事件开始的一帧，剑尖已经到达下颌。
	var thrust := smoothstep(0.79, 1.0, progress) if _preparing_thrust else 0.0
	if side_a.summit and paired_hit and attacker == "a":
		thrust = 1.0 - smoothstep(0.25, 0.61, progress)
	if thrust <= 0.05:
		thrust = 0.0
	side_a.animate("a", event, progress, paired_hit, thrust)
	side_b.animate("b", event, progress, paired_hit or striking, thrust)
	strike.present(side_b.summit, arm_progress, stopped)
	if side_b.summit:
		strike.modulate = side_b.portrait.modulate
	elif side_b.giant:
		$Stage/Scenery.shift_shadow(side_b.advance_y())
	if kind in ["initiativeRolled", "initiativeGranted"]:
		var first := side_a if event.get("firstAttacker") == "a" else side_b
		if kind == "initiativeGranted":
			initiative.text = "逐风者 · %s先攻" % first.actor_name
		else:
			initiative.text = "掷先攻骰" if progress < Visual.ROLL_LAND_AT else "%s先攻" % first.actor_name
		initiative.add_theme_font_size_override("font_size", 12 if side_a.giant or initiative.text.length() > 14 else 24)
		initiative.modulate.a = 1.0 - smoothstep(0.76, 1.0, progress)
	if kind == "defenseRolled" and thrust == 0 and progress >= Visual.ROLL_LAND_AT \
			and journal.defense.get("id") == event.id and not journal.attack.is_empty() and journal.attack.side != event.side:
		if journal.attack.side == "a":
			duel.show_exchange(journal.attack.total, event.total, true)
		else:
			duel.show_exchange(event.total, journal.attack.total, false)
	elif hit:
		duel.show_result(journal.hit.verdict)
	elif kind == "battleEnded":
		duel.show_result("战斗胜利" if event.get("outcome") == "playerWon" else "战斗结束")
	else:
		duel.show_result("")


func _show_status(battle: Dictionary) -> void:
	var penalty := int(battle.get("nextPlayerAttackPenalty", 0))
	var frost := "霜冻侵蚀 · 下一次攻击 -%d" % penalty if penalty > 0 else ""
	side_a.set_status("frost", Sprites.status_icon("frost"), frost, str(penalty))
	var count := mini(3, int(battle.get("enemyAttacksPerformed", 0)))
	var countdown := "崩解倒计时 %d / 3 次攻击" % count if battle.get("enemyId") == "uncannyFlesh" else ""
	side_b.set_status("disintegrate", Sprites.status_icon("disintegrate"), countdown, str(count))
	var affix_id: String = battle.get("enemyAffix", "")
	var affix := Catalog.affix_info(affix_id)
	var description := ""
	if not affix.is_empty():
		description = "%s · 怪物词条 · %s  %s" % [affix.rarity, affix.name, Modal.card_description(affix)]
	side_b.set_status("affix", Sprites.affix_icon(affix_id), description)


func _pending_side(battle: Dictionary) -> String:
	var attacker: String = battle.get("attacker", "a")
	for side: String in [attacker, "b" if attacker == "a" else "a"]:
		if battle.get("choice" + side.to_upper(), {}).get("status") == "pending":
			return side
	return ""


func _show_choice(state: Dictionary, battle: Dictionary, viewer: String) -> void:
	var owner: String = battle.get(_choosing_side + "PlayerId", "")
	var mine := not _choosing_side.is_empty() and owner == viewer and not viewer.is_empty()
	var cards := {}
	_submission_note = ""
	if mine:
		var timing := "beforeAttackRoll" if _choosing_side == battle.attacker else "beforeDefenseRoll"
		var allowed: Array = state.get("viewerPlayableScrollIds", {}).get(timing, [])
		var rules := Catalog.Rules.load_rules()
		for scroll: Dictionary in state.players[viewer].scrolls:
			if scroll.get("hidden", false):
				continue
			if scroll.instanceId in allowed:
				cards[scroll.instanceId] = scroll
			elif timing == "beforeAttackRoll" and Selectors.requires_weapon(rules.scrolls[scroll.kind]):
				var effect: Dictionary = rules.scrolls[scroll.kind].effects[0]
				if Catalog.Progress.weapon_throw(state.players[viewer], effect, rules).is_empty():
					_submission_note = "%s需要装备武器" % Catalog.scroll_name(scroll.kind)
		if cards.is_empty():
			var equipment: Array = state.players[viewer].get("equipment", [])
			if timing == "beforeAttackRoll" and equipment.any(func(item: Dictionary) -> bool: return item.kind == "warcasterPauldron"):
				beat_text.text = "受魔战肩影响，攻击时无法使用卷轴"
			elif not _submission_note.is_empty():
				beat_text.text = _submission_note
				_submission_note = ""
			else:
				beat_text.text = "本轮没有可用卷轴"
			%BeatIcon.texture = Sprites.scaled("scroll", 24)
		var other := "choiceB" if _choosing_side == "a" else "choiceA"
		if battle.get("kind") == "pvp" and battle.get(other, {}).get("status", "pending") != "pending":
			_submission_note = "对方已提交" if _submission_note.is_empty() else "对方已提交 · " + _submission_note
	elif not _choosing_side.is_empty() and not _playing:
		var who: String = state.players.get(owner, {}).get("name", "旅者")
		beat_text.text = "等待%s选牌" % who
		if _pvp and not viewer_side.is_empty() and battle["choice" + viewer_side.to_upper()].status != "pending":
			beat_text.text = "已提交 · 等待%s选牌" % who
	var locked := _playing or _request_pending
	_sync_cards(cards, locked, state.players.get(viewer, {}))
	hand.visible = mine and not cards.is_empty() and not _opening
	confirm.visible = mine and not _opening
	confirm.disabled = locked or not mine
	retreat.visible = mine and not _opening and Selectors.can_retreat(battle)
	retreat.disabled = locked
	if retreat.visible:
		var player: Dictionary = state.players[viewer]
		var recovery := Selectors.defeat_recovery(player, Catalog.Rules.load_rules())
		var destination := "不屈意志生效，原地复活" if recovery.inPlace else "退回本阶段营地"
		%RetreatNote.text = "撤退按战败结算，本场没有战利品。\n%s，生命变为 %d/%d。" % [
			destination, recovery.hp, player.maxHp]
		%ConfirmRetreat.accessibility_description = %RetreatNote.text
	%ConfirmRetreat.disabled = locked
	%KeepFighting.disabled = _request_pending
	if _playing:
		beat_text.text = ""
	_update_confirm()
	_update_hand_hint()


func set_request_pending(pending: bool) -> void:
	_request_pending = pending
	retreat.disabled = pending or _playing
	%ConfirmRetreat.disabled = pending or _playing
	%KeepFighting.disabled = pending
	if not is_visible_in_tree() or not confirm.visible:
		return
	confirm.disabled = pending or _playing
	for button: ScrollCardNode in _buttons.values():
		button.disabled = confirm.disabled
	_update_hand_hint()


func _sync_cards(cards: Dictionary, playing: bool, player: Dictionary = {}) -> void:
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
	var rules := Catalog.Rules.load_rules()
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
		var info := Catalog.held_scroll_info(cards[id])
		button.show_card(info, not playing, cards[id].kind)
		var caption := "%s · %s · %s\n" % [info.name, info.rarity, info.categoryName]
		var definition: Dictionary = rules.scrolls[cards[id].kind]
		if Selectors.requires_weapon(definition):
			var hit := Catalog.Progress.weapon_throw(player, definition.effects[0], rules)
			if not hit.is_empty():
				caption = "%s · %s (%s) · 直接伤害 %d\n" % [info.name, rules.equipment[hit.kind].name, hit.rarity, hit.amount]
		button.tooltip_text = caption + Catalog.detail_text(info)
		button.accessibility_name = info.name
		button.accessibility_description = caption + info.description.replace("\n", " ")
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
	var hint := _submission_note
	if not _handoff.is_empty():
		hint = _handoff
	if card != null:
		hint = card.accessibility_description
	if confirm.has_focus() and not confirm.disabled:
		hint = confirm.tooltip_text
	if _request_pending and confirm.visible:
		hint = "已提交，等待确认"
	journal_note.text = "" if _opening or _playing else hint
	var passing := not _handoff.is_empty() and hint == _handoff
	var font_size := 24 if passing else 12
	if journal_note.get_theme_font_size("font_size") != font_size:
		journal_note.add_theme_font_size_override("font_size", font_size)
		journal_note.add_theme_color_override("font_color", Palette.GOLD_BRIGHT if passing else Palette.TEXT)
	journal_note.visible = not journal_note.text.is_empty()
	log_preview.visible = not _opening and not %Journal.visible and not journal_note.visible and not log_preview.text.is_empty()


func _toggle(id: String) -> void:
	if not hand.is_visible_in_tree() or not _buttons.has(id) or _buttons[id].disabled:
		return
	if id in _selected:
		_selected.erase(id)
	else:
		_selected.append(id)
	_buttons[id].set_chosen(id in _selected)
	_update_confirm()


func _update_confirm() -> void:
	var selected := not _selected.is_empty()
	confirm.icon = Sprites.battle_action(selected)
	count_badge.visible = selected
	count_badge.text = str(_selected.size()) if selected else ""
	confirm.accessibility_name = "出牌并提交" if selected else "直接掷骰"
	confirm.accessibility_description = "已选 %d 张卷轴" % _selected.size() if selected else "不使用卷轴，确认本次选择"
	confirm.tooltip_text = "%s · %s" % [confirm.accessibility_name, confirm.accessibility_description]


func has_selected_cards() -> bool:
	return not _selected.is_empty()


func _submit() -> void:
	if confirm.is_visible_in_tree() and not confirm.disabled:
		_clear_handoff()
		if _pvp:
			set_request_pending(true)
		action_requested.emit({"type": "submitScrollChoice", "side": _choosing_side, "instanceIds": _selected.duplicate()})
