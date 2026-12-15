class_name TradeOverlay
extends "res://scripts/client/ui/common/phase_modal.gd"

const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const TradeSide = preload("res://scripts/client/ui/trade/trade_side.gd")
const ResourceChoices = preload("res://scripts/client/ui/common/item_choices.gd")

var details := Label.new()
var error_label := Label.new()
var waiting := Label.new()
var left := TradeSide.new(false)
var right := TradeSide.new(true)
var editor := VBoxContainer.new()
var gold_label := Label.new()
var gold := SpinBox.new()
var scrolls := ResourceChoices.new("卷轴")
var equipment := ResourceChoices.new("装备")
var footer := HBoxContainer.new()
var draft := Label.new()
var primary := Button.new()
var cancel := Button.new()
var _description := Label.new()
var _previewed: Button
var _side := ""
var _own_status := ""


func _ready() -> void:
	get_parent_control().resized.connect(_fit_panel)
	_fit_panel()
	emblem.texture = Sprites.scaled("rival", 24)
	title.reparent(header, false)
	header.move_child(title, 1)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	kicker.size_flags_horizontal = SIZE_FILL
	details.size_flags_horizontal = SIZE_EXPAND_FILL
	details.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	details.add_theme_color_override("font_color", Palette.MUTED)
	header.add_child(details)
	header.move_child(minimize, -1)
	divider.hide()
	var panes := HBoxContainer.new()
	panes.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(panes)
	panes.add_child(left)
	var arrows := Control.new()
	arrows.custom_minimum_size.x = 38
	arrows.draw.connect(_draw_exchange.bind(arrows))
	panes.add_child(arrows)
	panes.add_child(right)
	_build_editor()
	_build_footer()


## 960×540 留出顶部菜单。较高的画布可多放一排物品，操作区仍靠近清单。
func _fit_panel() -> void:
	var half := ((get_parent_control().size - Vector2(60, 92)) / 2).floor().min(Vector2(500, 256))
	offset_left = -half.x
	offset_right = half.x
	offset_top = -half.y
	offset_bottom = half.y


func _draw_exchange(arrows: Control) -> void:
	var mid := (arrows.size * 0.5).floor()
	for dir: int in [1, -1]:
		var y := mid.y - dir * 6
		arrows.draw_rect(Rect2(mid.x - 12, y - 2, 24, 4), Palette.GOLD)
		for i in 4:
			arrows.draw_rect(Rect2(mid.x + dir * (8 + i * 2) - 1, y - 8 + i * 2, 2, 16 - 4 * i), Palette.GOLD_BRIGHT)
		var start := mid.y + dir * 24
		arrows.draw_line(Vector2(mid.x, start), Vector2(mid.x, mid.y + dir * (mid.y - 16)), Palette.BORDER, 1)
		arrows.draw_rect(Rect2(mid.x - 2, start - 2, 4, 4), Palette.BORDER_WARM)


func _build_editor() -> void:
	editor.size_flags_vertical = SIZE_EXPAND_FILL
	editor.add_theme_constant_override("separation", 8)
	left.column.add_child(editor)
	var wallet := HBoxContainer.new()
	wallet.add_theme_constant_override("separation", 8)
	editor.add_child(wallet)
	wallet.add_child(Sprites.icon(Sprites.scaled("coin", 24)))
	gold_label.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	wallet.add_child(gold_label)
	gold.min_value = 0
	gold.step = 1
	gold.rounded = true
	gold.update_on_text_changed = true
	gold.size_flags_horizontal = SIZE_EXPAND_FILL
	gold.accessibility_name = "交出的金币"
	wallet.add_child(gold)
	body_scroll.reparent(editor, false)
	body_scroll.get_v_scroll_bar().value_changed.connect(_scrolled, CONNECT_DEFERRED)
	gold.value_changed.connect(func(_value: float) -> void: _update_submit())
	for group: ResourceChoices in [scrolls, equipment]:
		body.add_child(group)
		group.selection_changed.connect(_update_submit)
		group.preview.connect(_preview)
	_description.custom_minimum_size.y = 48
	_description.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.max_lines_visible = 2
	_description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_description.add_theme_stylebox_override("normal", Palette.flat_box(Palette.FIELD_BG, Palette.PANEL_RAISED, 2, 8))
	column.add_child(_description)


func _build_footer() -> void:
	column.add_child(footer)
	footer.custom_minimum_size.y = 36
	footer.add_theme_constant_override("separation", 10)
	for label: Label in [draft, error_label, waiting]:
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		footer.add_child(label)
	draft.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	error_label.add_theme_color_override("font_color", Palette.DANGER)
	waiting.add_theme_color_override("font_color", Palette.MUTED)
	cancel.text = "取消交易"
	Palette.style_primary_button(primary, Palette.FONT_SIZE)
	Palette.style_ghost_button(cancel)
	for button: Button in [cancel, primary]:
		button.custom_minimum_size = Vector2(136, 34)
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		footer.add_child(button)
	primary.pressed.connect(_on_primary)
	cancel.pressed.connect(_on_cancel)


func _scrolled(_amount: float) -> void:
	if not editor.is_visible_in_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and body.is_ancestor_of(focus) and not body_scroll.get_global_rect().intersects(focus.get_global_rect()):
		focus.release_focus()
	if is_instance_valid(_previewed) and not body_scroll.get_global_rect().intersects(_previewed.get_global_rect()):
		_preview(null)


func _preview(button: Button) -> void:
	_previewed = button
	if button != null:
		_description.text = "%s    ·    %s" % [button.accessibility_name, button.accessibility_description.replace("\n", "")]
		_description.add_theme_color_override("font_color", Palette.TEXT)
		return
	var selected := scrolls.selected_names() + equipment.selected_names()
	_description.text = "悬停或按 Tab 查看物品效果，点击或按 Enter 选择，再次选择即可移除。" if selected.is_empty() \
		else "已选物品    ·    " + "、".join(selected)
	_description.add_theme_color_override("font_color", Palette.MUTED if selected.is_empty() else Palette.TEXT)


func set_game_state(state: Dictionary, viewer: String, playback: Playback) -> void:
	var kind: String = "" if state.is_empty() else state.phase.kind
	if kind not in ["tradeOffer", "tradeConfirmation"]:
		_set_phase_key([])
		hide()
		return
	var trade: Dictionary = state.phase.trade
	_set_phase_key([kind, state.turn, trade.tileIndex, trade.aPlayerId, trade.bPlayerId, viewer])
	if viewer == trade.aPlayerId:
		_side = "a"
	elif viewer == trade.bPlayerId:
		_side = "b"
	visible = playback.lingering_battle.is_empty() and not playback.is_playing()
	var confirming := kind == "tradeConfirmation"
	_show_actions(trade, confirming)
	# 参与者始终在左，旁观者按相遇顺序排列。
	_show_side(left, "b" if _side == "b" else "a", state, trade, confirming)
	_show_side(right, "a" if _side == "b" else "b", state, trade, confirming)


func _set_phase_key(key: Array) -> void:
	if key == phase_key:
		return
	phase_key = key
	_side = ""
	_own_status = ""
	_reset_draft()
	left.clear_offer()
	right.clear_offer()
	error_label.text = ""


func _reset_draft() -> void:
	gold.value = 0
	scrolls.set_cards([])
	equipment.set_cards([])
	body_scroll.scroll_vertical = 0
	draft.text = ""
	_preview(null)


func _show_actions(trade: Dictionary, confirming: bool) -> void:
	var observer := _side.is_empty()
	kicker.text = "最终确认" if confirming else "秘密报价"
	title.text = "核对双方报价" if confirming else ("交易报价" if observer else "准备你的交易报价")
	details.text = "双方确认后交换物品和金币" if confirming else "双方提交后才能查看彼此的报价"
	if observer:
		details.text = "旁观交易    ·    卷轴只显示张数" if confirming else "旁观交易    ·    报价尚未公开"
	error_label.text = trade.get("error", "")
	error_label.visible = not error_label.text.is_empty()
	var status := ""
	if not observer:
		status = trade["confirmation" + _side.to_upper()] if confirming else trade["offer" + _side.to_upper()].status
	if status == "pending" and not _own_status.is_empty() and _own_status != "pending":
		_reset_draft()
	_own_status = status
	editor.visible = not confirming and status == "pending"
	_description.visible = editor.visible
	primary.text = "确认交易" if confirming else "提交报价"
	primary.visible = status == "pending"
	primary.disabled = false
	cancel.visible = primary.visible if confirming else not observer
	waiting.visible = not primary.visible and not error_label.visible
	waiting.text = "等待尚未确认的一方……" if confirming else (
		"等待交易双方提交报价……" if observer else "报价已提交，等待对方……")
	draft.visible = primary.visible and not error_label.visible
	if confirming:
		draft.text = "请核对双方清单，取消交易可保留原有物品。"


func _show_side(pane: TradeSide, side: String, state: Dictionary, trade: Dictionary, confirming: bool) -> void:
	var player: Dictionary = state.players[trade[side + "PlayerId"]]
	var mine := side == _side
	var offer: Dictionary = trade["offer" + side.to_upper()]
	var prefix := "" if _side.is_empty() else ("我方" if mine else "对方")
	if confirming or (mine and offer.status == "offered"):
		prefix += "交出"
	if not prefix.is_empty():
		prefix += "  ·  "
	if confirming:
		var accepted: bool = trade["confirmation" + side.to_upper()] == "accepted"
		pane.set_player(player, prefix, "已确认" if accepted else "待确认", accepted)
		pane.show_offer(player, offer, trade.offerB if side == "a" else trade.offerA, _side.is_empty())
		return
	var submitted: bool = offer.status != "pending"
	pane.set_player(player, prefix, "已提交" if submitted else "报价中", submitted)
	if not mine:
		pane.conceal(submitted)
	elif submitted:
		pane.show_offer(player, offer.offer, {}, false)
	else:
		pane.clear_offer()
		gold_label.text = "金币（持有 %d）" % player.gold
		gold.max_value = player.gold
		scrolls.set_cards(player.scrolls)
		equipment.set_cards(player.equipment)
		_update_submit()


func _update_submit() -> void:
	var cards := scrolls.selected_ids.size()
	var gear := equipment.selected_ids.size()
	primary.disabled = gold.value == 0 and cards == 0 and gear == 0
	draft.text = "我将交出    %d 金币    ·    %d 张卷轴    ·    %d 件装备" % [gold.value, cards, gear]
	if not is_instance_valid(_previewed) or not _previewed.is_inside_tree():
		_preview(null)


func _on_primary() -> void:
	if not primary.is_visible_in_tree() or primary.disabled:
		return
	if phase_key[0] == "tradeOffer":
		action_requested.emit({"type": "submitTradeOffer", "side": _side, "gold": int(gold.value),
			"scrollInstanceIds": scrolls.selected_ids.duplicate(), "equipmentInstanceIds": equipment.selected_ids.duplicate()})
	else:
		action_requested.emit({"type": "confirmTrade", "side": _side, "accept": true})


func _on_cancel() -> void:
	if not cancel.is_visible_in_tree():
		return
	if phase_key[0] == "tradeOffer":
		action_requested.emit({"type": "cancelTrade", "side": _side})
	else:
		action_requested.emit({"type": "confirmTrade", "side": _side, "accept": false})
