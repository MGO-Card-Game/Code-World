class_name PhaseOverlayRouter
extends Control

signal return_to_lobby_requested
signal restore_requested
signal camp_shop_requested
signal movement_pick_requested

const THEME_FACTORY = preload("res://scripts/client/ui/art/ui_theme.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const RulesData = preload("res://scripts/shared/data/rules_data.gd")

const PHASE_GUIDANCE := {
	"awaitingRoll": "移动阶段 · 掷移动骰",
	"springRoll": "泉水 · 掷骰恢复生命",
	"turnComplete": "地图阶段 · 继续用牌或结束回合",
	"encounterChoice": "旅者相遇 · 选择相遇对象",
	"scrollTargetChoice": "干扰卷轴 · 选择一名玩家",
	"scrollDiscardChoice": "缴械 · 目标需要弃置卷轴",
	"handOverflow": "手牌已满 · 选择弃牌",
	"encounterDecision": "相遇抉择",
	"tradeOffer": "交易报价",
	"bossGateChoice": "首领入口",
	"battle": "战斗阶段",
	"blessingChoice": "赐福抉择",
	"pvpPenalty": "相遇战代价",
	"equipmentChoice": "装备取舍",
	"pveReward": "战利品结算",
	"treasureReward": "宝箱收获",
	"blessingReward": "赐福获得",
	"mapEventNotice": "旅途见闻",
	"mapEventScrollChoice": "选择卷轴",
	"mapEventEquipmentChoice": "选择装备",
	"mapEventTravelChoice": "商会驿站",
	"mapEventHarmonyChoice": "调和属性",
	"statGrowthChoice": "永久成长",
	"shop": "沿途商栈",
	"forge": "雪岭铁匠铺",
	"casino": "赌场转盘",
	"gameOver": "全员登顶",
	"waitingForPlayers": "等待未登顶的旅者回座",
}

const RESTORE_LABELS := {
	"equipmentChoice": "继续装备取舍", "blessingChoice": "继续赐福抉择", "pveReward": "查看战斗奖励",
	"treasureReward": "查看宝箱收获", "blessingReward": "查看新赐福", "mapEventNotice": "查看事件结果",
	"coinRainRoll": "回到金钱雨",
	"mapEventCheck": "继续选择路线",
	"lakeGoddess": "回到湖中女神",
	"scrollCollector": "回到卷轴收藏家", "exchangeHand": "继续置换卷轴",
	"mapEventScrollChoice": "继续选择卷轴", "mapEventEquipmentChoice": "继续收藏家交易",
	"mapEventTravelChoice": "继续商会驿站行程", "mapEventHarmonyChoice": "继续调和攻防",
	"statGrowthChoice": "继续永久成长", "bossGateChoice": "返回首领入口", "pvpPenalty": "继续交付代价",
	"scrollDiscardChoice": "继续选择弃牌", "tradeOffer": "查看交易报价",
	"handOverflow": "继续整理手牌",
	"shop": "回到商栈", "casino": "回到赌场", "forge": "回到铁匠铺",
}

const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const INTENTS := {"greet": "友好招呼", "battle": "发起战斗"}

@onready var info: VBoxContainer = $Info
@onready var tile_actions: HBoxContainer = $TileActions
@onready var extras: VBoxContainer = $Extras
@onready var restore: Button = $Extras/Restore
@onready var message: Label = $Info/Message
@onready var card_detail: Label = $Info/CardDetail
@onready var choices: HBoxContainer = $Info/TargetChoices
@onready var guidance: Label = $Info/Guidance
@onready var movement_die: Button = $MovementDie
@onready var roll_glow: Panel = $MovementDie/RollGlow
@onready var spring_hint: Label = $MovementDie/SpringHint
@onready var end_turn: Button = $EndTurn
@onready var boss_gate: Button = $TileActions/BossGate
@onready var camp_shop: Button = $TileActions/CampShop

var dispatch_callable: Callable
var _playback: Playback
var _pulse: Tween
var _has_turn_action := false
var _roll_action := "rollMovement"
var _choose_movement := false
var _can_open_gate := false
var _can_visit_camp := false
var _tile_decision := false
# A draft or minimized overlay belongs to this phase instance. Its controls
# can change independently when the viewer submits or gains a choice.
var _phase_key := ""
var _choice_actions: Array[Dictionary] = []


func _ready() -> void:
	movement_die.pressed.connect(func() -> void: _on_primary_pressed(movement_die, _roll_action))
	end_turn.pressed.connect(_on_primary_pressed.bind(end_turn, "endTurn"))
	boss_gate.pressed.connect(func() -> void:
		if boss_gate.is_visible_in_tree():
			dispatch_action({"type": "openBossGate"}))
	camp_shop.pressed.connect(func() -> void:
		if camp_shop.is_visible_in_tree():
			camp_shop_requested.emit())
	restore.pressed.connect(restore_requested.emit)
	THEME_FACTORY.style_primary_button(end_turn, THEME_FACTORY.FONT_SIZE)
	end_turn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_tile_action(camp_shop, "tent")
	_style_tile_action(boss_gate, "crown")
	THEME_FACTORY.style_map_button(movement_die)
	var pressed_face := StyleBoxEmpty.new()
	pressed_face.content_margin_top = 4
	movement_die.add_theme_stylebox_override("pressed", pressed_face)
	_set_dice_count(1)
	spring_hint.add_theme_stylebox_override("normal", THEME_FACTORY.pixel_box(THEME_FACTORY.TOOLTIP_BG, THEME_FACTORY.HEALING, 6))
	spring_hint.add_theme_color_override("font_color", THEME_FACTORY.HEALING)
	var rim := THEME_FACTORY.flat_box(Color.TRANSPARENT, THEME_FACTORY.GOLD_BRIGHT, 2, 0)
	rim.set_corner_radius_all(8)
	rim.shadow_color = Color(THEME_FACTORY.GOLD, 0.5)
	rim.shadow_size = 9
	roll_glow.add_theme_stylebox_override("panel", rim)
	movement_die.visibility_changed.connect(_sync_die_glow)
	THEME_FACTORY.apply_text_shadow(guidance, 2)
	THEME_FACTORY.apply_text_shadow(card_detail, 1)


func _set_dice_count(count: int) -> void:
	var icon := Sprites.movement_dice(count)
	if movement_die.icon == icon:
		return
	movement_die.icon = icon
	var half_width := icon.get_width() * 0.5 + THEME_FACTORY.UNIT
	movement_die.offset_left = -half_width
	movement_die.offset_right = half_width


func _style_tile_action(button: Button, glyph: String) -> void:
	button.icon = Sprites.scaled(glyph, 24)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_constant_override("h_separation", 8)
	for entry: Array in [
		["normal", THEME_FACTORY.WOOD, THEME_FACTORY.GOLD, THEME_FACTORY.WOOD_DARK],
		["hover", THEME_FACTORY.BUTTON_HOVER_BG, THEME_FACTORY.GOLD_BRIGHT, THEME_FACTORY.BUTTON_SHADE],
		["pressed", THEME_FACTORY.BUTTON_PRESSED_BG, THEME_FACTORY.BUTTON_PRESSED_BORDER, THEME_FACTORY.BUTTON_PRESSED_SHADE],
	]:
		var style := THEME_FACTORY.pixel_box(entry[1], entry[2], 6, entry[3])
		style.content_margin_left = 16
		style.content_margin_right = 16
		button.add_theme_stylebox_override(entry[0], style)


## 只让边缘明暗起伏，骰面和点击范围保持不动。
func _sync_die_glow() -> void:
	if _pulse != null:
		_pulse.kill()
		_pulse = null
	if movement_die.is_visible_in_tree():
		roll_glow.self_modulate.a = 1.0
		_pulse = roll_glow.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		_pulse.tween_property(roll_glow, "self_modulate:a", 0.32, 0.68)
		_pulse.tween_property(roll_glow, "self_modulate:a", 1.0, 0.68)


func reset_phase() -> void:
	_phase_key = ""
	_clear_choices()


func presentation_ready(reveal_after_event_id: Variant) -> bool:
	if _playback == null:
		return true
	return Visual.presentation_ready(_playback.queue.current_event(), _playback.queue.pending_events(), reveal_after_event_id)


func set_game_state(state: Dictionary, viewer: String, playback: Playback = null, defer_layout := false) -> void:
	_playback = playback
	var playing := playback != null and playback.is_playing()
	var phase: Dictionary = state.get("phase", {})
	var kind: String = phase.get("kind", "")
	var active: String = state.get("activePlayerId", "")
	if kind == "springRoll":
		active = state.get("landingPlayerId", active)
	var turn: int = state.get("turn", 0)
	var players: Dictionary = state.get("players", {})
	var choice: Dictionary = phase.get("choice", {})
	var key: Array = [kind]
	var actions: Array[Dictionary] = []
	var labels: Array[String] = []
	message.text = playback.dock_message(state) if playback != null else state.get("message", {}).get("text", "")
	guidance.text = PHASE_GUIDANCE.get(kind, kind)
	if phase.get("movementRollBlocked", false):
		guidance.text = "猎踪靴 · 继续出牌或结束回合"
	if playing:
		var event := playback.queue.current_event()
		# 泉水旁白期间保留实际恢复量。满血时掷骰后直接播旁白。
		if event.get("type") == "narration":
			var preceding := playback.queue.previous_event()
			if preceding.get("reason") == "spring":
				event = preceding
			elif preceding.get("type") == "springRolled":
				guidance.text = "泉水 · 生命已满"
		match event.get("type"):
			"gameStarted":
				guidance.text = "先攻顺序"
			"movementRolled":
				guidance.text = "掷移动骰"
			"springRolled":
				guidance.text = "掷泉水骰"
			"coinRainRolled":
				guidance.text = "金钱雨 · 掷骰"
			"mapEventRolled":
				guidance.text = "事件检定 · 掷骰"
			"playerMoved", "playerRetreated":
				guidance.text = "棋盘移动"
			"turnStarted":
				guidance.text = "交接回合"
			"playerHpChanged":
				guidance.text = "恢复生命" if event.get("to", 0) > event.get("from", 0) else "损失生命"
				if event.get("reason") == "spring":
					guidance.text = "泉水 · 生命 +%d" % (event.to - event.from)
			"goldChanged":
				guidance.text = "获得金币" if event.get("to", 0) > event.get("from", 0) else "扣除金币"
			"maxHpChanged", "baseStatChanged":
				guidance.text = "属性变化"
	guidance.tooltip_text = ""
	_has_turn_action = kind in ["awaitingRoll", "turnComplete"] or (kind == "springRoll" and viewer == active)
	var can_act := not playing and viewer == active
	_roll_action = "rollSpring" if kind == "springRoll" else "rollMovement"
	_choose_movement = kind == "awaitingRoll" and phase.has("movementChoice")
	spring_hint.visible = kind == "springRoll" or _choose_movement
	# 自选移动的提示放在骰子上方，给下方的首领入口留出空间。
	spring_hint.anchor_top = 0.0 if _choose_movement else 1.0
	spring_hint.anchor_bottom = spring_hint.anchor_top
	spring_hint.grow_vertical = GROW_DIRECTION_BEGIN if _choose_movement else GROW_DIRECTION_END
	spring_hint.offset_top = -10 if _choose_movement else 10
	spring_hint.offset_bottom = spring_hint.offset_top
	movement_die.disabled = not can_act or kind not in ["awaitingRoll", "springRoll"] or phase.get("movementRollBlocked", false)
	end_turn.disabled = not can_act or kind != "turnComplete"
	var can_use_tile := can_act and kind in ["awaitingRoll", "turnComplete"]
	_can_open_gate = can_use_tile and state.get("canOpenBossGate", false)
	_can_visit_camp = can_use_tile and state.get("canUseCampShop", false)
	_tile_decision = kind in ["bossGateChoice", "shop", "casino", "forge"]

	match kind:
		"springRoll":
			_set_dice_count(1)
			var spring: Dictionary = RulesData.load_rules().limits.springHealing
			var player: Dictionary = players[active]
			spring_hint.text = "泉水 · 掷骰恢复 %d～%d 点生命" % [1 + spring.bonus, spring.sides + spring.bonus]
			if player.hp >= player.maxHp:
				spring_hint.text = "泉水 · 生命已满，掷骰继续"
			movement_die.accessibility_name = "掷泉水骰 · D%d + %d" % [spring.sides, spring.bonus]
			if viewer != active and not playing:
				message.text = "等待%s掷泉水骰。" % player.name
		"awaitingRoll", "turnComplete":
			key.append_array([turn, active])
			if kind == "awaitingRoll":
				var dice: Dictionary = state.playerDerived[active]
				var forced: bool = players[active].has("forcedMovementRoll")
				var count := 1 if forced else int(dice.movementDiceCount)
				_set_dice_count(count)
				if _choose_movement:
					var bounds: Dictionary = phase.movementChoice
					var steps := "%d～%d 步" % [bounds.minSteps, bounds.maxSteps] if bounds.minSteps != bounds.maxSteps else "%d 步" % bounds.minSteps
					spring_hint.text = "%s · 选择落点（%s）" % [RulesData.load_rules().blessings.steadyAdvance.name, steps]
					movement_die.accessibility_name = spring_hint.text
				elif forced:
					movement_die.accessibility_name = "掷移动骰 · 固定 %d 格" % players[active].forcedMovementRoll
				else:
					var count_text := str(count) if count > 1 else ""
					movement_die.accessibility_name = "掷移动骰 · %sD%d" % [count_text, dice.movementSides]
		"scrollTargetChoice":
			var ids: Array = choice.get("candidateIds", [])
			key.append_array([turn, choice.get("playerId"), choice.get("scrollKind"), choice.get("effectIndex"), choice.get("resume"), ids])
			if choice.get("playerId") == viewer:
				for id: String in ids:
					actions.append({"type": "chooseScrollTarget", "targetId": id})
					labels.append("自己" if id == viewer else players.get(id, {}).get("name", id))
			else:
				guidance.text += " · 等待出牌者选择"
		"encounterChoice":
			var ids: Array = choice.get("opponentIds", [])
			key.append_array([turn, choice.get("tileIndex"), choice.get("challengerId"), ids])
			if choice.get("challengerId") == viewer:
				for id: String in ids:
					actions.append({"type": "chooseEncounterOpponent", "opponentId": id})
					labels.append("接近 %s" % players.get(id, {}).get("name", id))
			else:
				guidance.text += " · 等待行动者选择"
		"encounterDecision":
			var encounter: Dictionary = phase.get("encounter", {})
			key.append_array([turn, encounter.get("tileIndex"), encounter.get("aPlayerId"), encounter.get("bPlayerId")])
			var side := ""
			if encounter.get("aPlayerId") == viewer:
				side = "a"
			elif encounter.get("bPlayerId") == viewer:
				side = "b"
			var own_choice: Dictionary = encounter.get("choice" + side.to_upper(), {})
			if not side.is_empty() and own_choice.get("status") == "pending":
				for intent: String in INTENTS:
					actions.append({"type": "chooseEncounterIntent", "side": side, "intent": intent})
					labels.append(INTENTS[intent])
			else:
				guidance.text += " · 等待相遇双方决定"
		"waitingForPlayers", "battle", "pveReward", "equipmentChoice", "pvpPenalty", "tradeOffer", "scrollDiscardChoice", "handOverflow", "statGrowthChoice", "gameOver", \
		"bossGateChoice", "blessingChoice", "blessingReward", "treasureReward", "shop", "casino", "forge", \
		"mapEventNotice", "mapEventScrollChoice", "mapEventEquipmentChoice", "mapEventTravelChoice", "mapEventHarmonyChoice":
			pass # The mounted modal owns these actions.
		_:
			guidance.text += " · 当前版本仅展示此阶段"

	_sync_choices(JSON.stringify(key), actions, labels, players)
	choices.visible = not actions.is_empty() and not playing and (playback == null or playback.lingering_battle.is_empty())
	if not defer_layout:
		sync_info()


func sync_info(covered := false, preview := false, picking := false) -> void:
	var pending := not _has_turn_action and not restore.visible
	var playing := _playback != null and _playback.is_playing() and (not restore.visible or _playback.lingering_battle.is_empty())
	var show_tile := not covered and not preview
	end_turn.visible = not end_turn.disabled and not picking
	boss_gate.visible = _can_open_gate and show_tile
	camp_shop.visible = _can_visit_camp and show_tile
	# 格名下留出一行操作。骰子更高，入口下移以避开金边。
	tile_actions.offset_top = 40 if not movement_die.disabled else 28
	tile_actions.offset_bottom = tile_actions.offset_top + 36
	# 暂时隐藏的商栈、赌场和首领入口仍在原格下方打开。阅读手记时把恢复入口让到右下角。
	var restore_parent: BoxContainer = tile_actions if restore.visible and _tile_decision and show_tile else extras
	if restore.get_parent() != restore_parent:
		restore.reparent(restore_parent, false)
	tile_actions.visible = boss_gate.visible or camp_shop.visible or restore_parent == tile_actions
	# 等待玩家选择时，手牌悬停和键盘焦点都不能盖住问题。
	card_detail.visible = not card_detail.text.is_empty() and not choices.visible
	message.visible = not card_detail.visible
	guidance.visible = not card_detail.visible
	info.visible = not covered and (playing or pending or card_detail.visible or choices.visible) \
		and not (playing and _playback.queue.is_dealing())
	movement_die.visible = not movement_die.disabled and not covered and not preview and not info.visible


func _sync_choices(key: String, actions: Array[Dictionary], labels: Array[String], players: Dictionary) -> void:
	if key != _phase_key or actions != _choice_actions:
		_clear_choices()
		_phase_key = key
		_choice_actions = actions
		for action in actions:
			var button := THEME_FACTORY.CenteredIconButton.new() if action.type == "chooseScrollTarget" else Button.new()
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.clip_text = true
			button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			if action.type == "chooseEncounterIntent":
				button.custom_minimum_size = Vector2(100, 28)
				if action.intent == "battle":
					button.add_theme_color_override("font_color", THEME_FACTORY.HOSTILE_CHOICE_TEXT)
			button.pressed.connect(_on_choice_pressed.bind(action))
			choices.add_child(button)
	for index in labels.size():
		var button: Button = choices.get_child(index)
		button.text = labels[index]
		button.tooltip_text = labels[index]
		if actions[index].type == "chooseScrollTarget":
			# 按目标 ID 取棋盘上多人同格时的小棋子，先攻顺序不代表席位。
			var id: String = actions[index].targetId
			var player: Dictionary = players.get(id, {})
			var color := Color.from_string(player.get("color", ""), THEME_FACTORY.PIECE_FALLBACK)
			button.icon = Sprites.traveler(color, 16)
			button.tooltip_text = "选择%s · %s 席" % [player.get("name", id), id.trim_prefix("player")]
			button.accessibility_name = button.tooltip_text


func _clear_choices() -> void:
	for child in choices.get_children():
		choices.remove_child(child)
		child.queue_free()
	_choice_actions = []
	choices.hide()


func _on_choice_pressed(action: Dictionary) -> void:
	if choices.visible and action in _choice_actions:
		dispatch_action(action)


func _on_primary_pressed(button: Button, action: String) -> void:
	if button.is_visible_in_tree() and not button.disabled:
		if button == movement_die and _choose_movement:
			movement_pick_requested.emit()
		else:
			dispatch_action({"type": action})


func dispatch_action(action: Dictionary) -> void:
	if action.type == "returnLobby":
		return_to_lobby_requested.emit()
	else:
		dispatch_callable.call(action)


## 看某张手牌时，用它的说明顶替旁白；传空串恢复旁白。
func show_card_detail(detail: String) -> void:
	card_detail.text = detail
