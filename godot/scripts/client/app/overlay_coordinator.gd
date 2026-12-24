extends ColorRect

## 决策和联机观战可以暂时收起。检视可能覆盖战斗或商栈，保留各自的恢复上下文。
signal refresh_requested
signal presentation_changed(is_open: bool, changed: bool)
signal battle_hidden

const Board = preload("res://scripts/client/ui/board/mountain_board.gd")
const Roster = preload("res://scripts/client/ui/board/roster_panel.gd")
const Router = preload("res://scripts/client/ui/overlays/phase_overlay_router.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Battle = preload("res://scripts/client/ui/battle/battle_panel.gd")
const Outcome = preload("res://scripts/client/ui/overlays/outcome_overlay.gd")
const Trade = preload("res://scripts/client/ui/trade/trade_overlay.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const MapEvent = preload("res://scripts/client/ui/map_event/map_event_overlay.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Inspect = preload("res://scripts/client/ui/inspect/inspect_overlay.gd")
const ShopCasino = preload("res://scripts/client/ui/shop/shop_casino_overlay.gd")
const Forge = preload("res://scripts/client/ui/shop/forge_overlay.gd")
const HandOverlay = preload("res://scripts/client/ui/overlays/hand_overlay.gd")
const EquipmentSale = preload("res://scripts/client/ui/overlays/equipment_sale.gd")

@onready var battle_panel: Battle = $BattlePanel
@onready var outcome_overlay: Outcome = $OutcomeOverlay
@onready var trade_overlay: Trade = $TradeOverlay
@onready var shop_casino_overlay: ShopCasino = $ShopCasinoOverlay
@onready var forge_overlay: Forge = $ForgeOverlay
@onready var hand_overlay: HandOverlay = $HandOverlay
@onready var equipment_sale: EquipmentSale = $EquipmentSale
@onready var map_event_overlay: MapEvent = $MapEventOverlay
@onready var inspect_overlay: Inspect = $InspectOverlay
@onready var decision_modals: Array[Modal] = [outcome_overlay, trade_overlay, shop_casino_overlay, forge_overlay, map_event_overlay, hand_overlay, equipment_sale]

## 展示从底层向上绑定，待确认时从最上层的草稿开始，只更新命中的一层。
@onready var _pending_order: Array[Modal] = [
	equipment_sale, trade_overlay, hand_overlay, outcome_overlay, map_event_overlay, shop_casino_overlay, forge_overlay,
]

var _inspect_battle_instance := -1
var _inspect_origin: Button
var _minimized_decision_key := ""
var _inspecting_shop: Array = []
var _inspecting_reward := false
var playback: Playback
var router: Router
var board: Board
var game_panel: Control
var _read_room: Callable
var _pending := false


func bind_game(controller: Playback, actions: Router, map_board: Board, roster: Roster,
		game: Control, read_room: Callable) -> void:
	playback = controller
	router = actions
	board = map_board
	game_panel = game
	_read_room = read_room
	add_child(shop_casino_overlay.scenery)
	move_child(shop_casino_overlay.scenery, 0)
	battle_panel.inspected.connect(_inspect_combatant)
	battle_panel.minimize.pressed.connect(_minimize_battle)
	battle_panel.action_requested.connect(router.dispatch_action)
	for modal: Modal in decision_modals:
		modal.action_requested.connect(router.dispatch_action)
		modal.minimize_requested.connect(_minimize_decision.bind(modal))
	inspect_overlay.action_requested.connect(router.dispatch_action)
	inspect_overlay.close_requested.connect(close_inspect)
	inspect_overlay.restore_requested.connect(_restore_decision)
	router.restore_requested.connect(_restore_decision)
	roster.player_inspected.connect(open_resources)
	roster.trade_requested.connect(_open_trade)
	inspect_overlay.trade_requested.connect(_open_trade)
	trade_overlay.draft_closed.connect(refresh_requested.emit)
	board.boss_inspected.connect(_open_boss)
	router.camp_shop_requested.connect(_set_camp_shop_open.bind(true))
	shop_casino_overlay.camp_exit_requested.connect(_set_camp_shop_open.bind(false))
	shop_casino_overlay.counter.bag.pressed.connect(_inspect_shop_inventory)
	outcome_overlay.victory.bag.pressed.connect(_inspect_reward_inventory)
	_bind_sales_and_exchange()


func _bind_sales_and_exchange() -> void:
	var recycle_buttons: Array[Button] = [shop_casino_overlay.counter.recycle, shop_casino_overlay.receipt_recycle, forge_overlay.recycle]
	for button in recycle_buttons:
		button.pressed.connect(_open_equipment_sale.bind(button))
	equipment_sale.closed.connect(func() -> void:
		refresh_requested.emit()
		for button in recycle_buttons:
			_focus_visible(button))
	shop_casino_overlay.sale_requested.connect(func() -> void:
		hand_overlay.open_sale(shop_casino_overlay.phase_key)
		refresh_requested.emit())
	map_event_overlay.exchange_requested.connect(func(count: int) -> void:
		hand_overlay.open_exchange(count)
		refresh_requested.emit())
	hand_overlay.exchange_closed.connect(func(count: int) -> void:
		refresh_requested.emit()
		var button: Button = map_event_overlay.exchange_amounts.get_child(count - 1)
		_focus_visible(button))
	hand_overlay.sale_closed.connect(func() -> void:
		refresh_requested.emit()
		var button := shop_casino_overlay.receipt_sell if shop_casino_overlay.showing_rewards() else shop_casino_overlay.counter.sell
		_focus_visible(button))


func _open_equipment_sale(button: Button) -> void:
	if button.is_visible_in_tree() and not button.disabled:
		equipment_sale.open_sale()
		refresh_requested.emit()


static func _focus_visible(button: Button) -> void:
	if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled \
			and button.get_focus_mode_with_override() != Control.FOCUS_NONE:
		button.grab_focus()


func change_viewer() -> void:
	_inspect_origin = null
	_inspecting_reward = false
	inspect_overlay.dismiss()
	hand_overlay.clear()
	equipment_sale.clear()
	_minimized_decision_key = ""


func reset_inspection() -> void:
	_inspect_origin = null
	_inspect_battle_instance = -1


func reset_decisions() -> void:
	_inspecting_reward = false
	_minimized_decision_key = ""
	_inspecting_shop = []


func clear_panels(keep_event: bool) -> void:
	inspect_overlay.dismiss()
	router.restore.hide()
	if keep_event:
		# 回座快照不重发 lastEvents。同席同局沿用现有发放记录，新的阶段键仍会清空它。
		map_event_overlay.finish_reveal()
	else:
		map_event_overlay.set_game_state({}, "", playback, router)
	battle_panel.set_game_state({}, "", playback)
	outcome_overlay.set_game_state({}, "", playback, router)
	trade_overlay.set_game_state({}, "", playback)
	shop_casino_overlay.set_game_state({}, "", playback)
	forge_overlay.set_game_state({}, "", playback)
	hand_overlay.clear()
	equipment_sale.clear()
	_set_overlay_visible(false)


func set_request_pending(room: Dictionary, pending: bool) -> void:
	_pending = pending
	for modal in _pending_order:
		if modal == outcome_overlay:
			if outcome_overlay.comparison.visible:
				outcome_overlay.comparison.set_locked(pending or playback.is_playing())
				return
			if outcome_overlay.needs_pending_refresh():
				refresh_requested.emit()
				return
		elif not modal.phase_key.is_empty():
			_present_modal(modal, room.state, room.seat, true)
			_sync_overlay_visibility(room.state, room.seat)
			return


## 覆盖层的请求锁与正常刷新使用相同的展示入口。回收页已盖住商栈或铁匠铺时，
## 仅切换请求锁不能因下层当前隐藏而清掉已选装备。
func _present_modal(modal: Modal, state: Dictionary, viewer: String, lock_only := false) -> void:
	if modal == trade_overlay:
		trade_overlay.set_game_state(state, viewer, playback, _pending)
	elif modal == shop_casino_overlay:
		shop_casino_overlay.set_game_state(state, viewer, playback, _pending)
	elif modal == forge_overlay:
		forge_overlay.set_game_state(state, viewer, playback, _pending)
	elif modal == map_event_overlay:
		map_event_overlay.set_game_state(state, viewer, playback, router, _pending)
	elif modal == hand_overlay:
		hand_overlay.set_game_state(state, viewer, playback, shop_casino_overlay.phase_key, _pending)
	elif modal == equipment_sale:
		var available := lock_only or (not playback.is_playing() and (shop_casino_overlay.visible or forge_overlay.visible))
		equipment_sale.set_game_state(state, viewer, _pending, available)


func present(room: Dictionary, map_view: Dictionary, local: bool, pending: bool) -> void:
	_pending = pending
	var state: Dictionary = room.state
	var viewer: String = room.get("seat", "")
	var had_choices := router.choices.visible
	# 等弹层、手记和地区预览状态都确定后再由 _sync_map_center 排版，避免重复广播时移走焦点。
	router.set_game_state(state, viewer, playback, true)
	if inspect_overlay.visible and router.choices.visible and not had_choices:
		inspect_overlay.dismiss()
	battle_panel.set_game_state(state, viewer, playback, local, pending, _minimized_decision_key == _battle_key())
	outcome_overlay.set_game_state(state, viewer, playback, router, local,
		room.get("enemyKills", {}), pending)
	for modal: Modal in [trade_overlay, shop_casino_overlay, forge_overlay]:
		_present_modal(modal, state, viewer)
	if playback.queue.current_event().has("wheelPrize"):
		outcome_overlay.hide()
	for modal: Modal in [map_event_overlay, hand_overlay, equipment_sale]:
		_present_modal(modal, state, viewer)
	_sync_overlay_visibility(map_view, viewer)


func _sync_overlay_visibility(state: Dictionary, viewer: String) -> void:
	_hide_covered_panels()
	var decision_open := _sync_minimized_panels()
	shop_casino_overlay.sync_scenery(state, viewer, playback, outcome_overlay.visible or hand_overlay.selling(),
		not _inspecting_shop.is_empty(), equipment_sale.visible)
	decision_open = decision_open or shop_casino_overlay.scenery.playing()
	_sync_inspection(state, viewer, decision_open)
	_set_overlay_visible(decision_open or inspect_overlay.visible)


func _hide_covered_panels() -> void:
	if equipment_sale.visible:
		shop_casino_overlay.hide()
		forge_overlay.hide()
	elif hand_overlay.selling():
		shop_casino_overlay.hide()
	elif hand_overlay.exchanging():
		map_event_overlay.hide()
	# 背包在柜台之上。重复广播保留档案，换席或离开当前商店则清除。
	if not _inspecting_shop.is_empty():
		if inspect_overlay.visible and _inspecting_shop == shop_casino_overlay.phase_key:
			shop_casino_overlay.hide()
		else:
			_inspecting_shop = []
			inspect_overlay.dismiss()


func _sync_minimized_panels() -> bool:
	var pending_key := ""
	var restore_label := ""
	var decision_open := battle_panel.visible
	for modal: Modal in decision_modals:
		var label: String = "" if modal.phase_key.is_empty() else Router.RESTORE_LABELS.get(modal.phase_key[0], "")
		modal.set_minimizable(not label.is_empty())
		if not label.is_empty():
			pending_key = JSON.stringify(modal.phase_key)
			if pending_key == _minimized_decision_key:
				if modal.visible:
					restore_label = label
				modal.hide()
		decision_open = decision_open or modal.visible
	# 房主可能已发来结算，但本机仍在播放最后一击，保留这场战斗的恢复入口。
	if battle_panel.spectator_minimized:
		pending_key = _battle_key()
		restore_label = "返回观战"
	if pending_key != _minimized_decision_key:
		_minimized_decision_key = ""
		_inspecting_reward = false
	router.restore.text = restore_label
	router.restore.visible = not restore_label.is_empty()
	return decision_open


func _sync_inspection(state: Dictionary, viewer: String, decision_open: bool) -> void:
	var battle_detail := battle_panel.visible and _inspect_battle_instance == playback.battle_instance
	if inspect_overlay.visible and ((_inspect_battle_instance >= 0 and not battle_detail) or (decision_open and not battle_detail) or state.phase.kind == "scrollTargetChoice"):
		inspect_overlay.dismiss()
	if not inspect_overlay.visible:
		_inspect_battle_instance = -1
	if not battle_panel.visible:
		battle_hidden.emit()
	inspect_overlay.sync(state, viewer, playback, router.restore.visible)


func _battle_key() -> String:
	return "battle/%d" % playback.battle_instance


func _minimize_battle() -> void:
	if battle_panel.minimize.is_visible_in_tree() and not inspect_overlay.visible:
		battle_panel.close_popups()
		_minimized_decision_key = _battle_key()
		refresh_requested.emit()
		_focus_visible(router.restore)


func _minimize_decision(modal: Modal) -> void:
	if modal.minimize.is_visible_in_tree():
		_minimized_decision_key = JSON.stringify(modal.phase_key)
		refresh_requested.emit()
		_focus_visible(router.restore)


func _restore_decision() -> void:
	if _minimized_decision_key.is_empty():
		return
	var restored := _minimized_decision_key
	_minimized_decision_key = ""
	_inspecting_reward = false
	inspect_overlay.dismiss()
	refresh_requested.emit()
	# 只聚焦同一个待办的收起按钮，避免连续回车触发提交、弃置等操作。
	if restored == _battle_key():
		_focus_visible(battle_panel.minimize)
		return
	for modal: Modal in decision_modals:
		if modal.visible and JSON.stringify(modal.phase_key) == restored:
			_focus_visible(modal.minimize)
			return


func _inspect_combatant(side: String) -> void:
	var battle := playback.lingering_battle
	if not battle_panel.is_visible_in_tree() or inspect_overlay.visible or battle.is_empty():
		return
	battle_panel.close_popups()
	var player_id: String = battle.get(side + "PlayerId", "")
	if not player_id.is_empty():
		inspect_overlay.open_resources(player_id)
	elif battle.kind == "boss":
		var region_id: String = battle.get("stageId", "")
		if region_id.is_empty():
			for region: Dictionary in _read_room.call().state.map.regions:
				if region.bossEnemyId == battle.enemyId:
					region_id = region.id
					break
		inspect_overlay.open_boss(region_id)
	else:
		inspect_overlay.open_enemy(Catalog.enemy_info(battle.enemyId), battle.enemyId)
	_inspect_battle_instance = playback.battle_instance
	_focus_inspect()


func animate(event: Dictionary, progress: float) -> void:
	outcome_overlay.animate_receipt(progress)
	shop_casino_overlay.scenery.animate(progress)
	shop_casino_overlay.animate_spin(event, progress)
	forge_overlay.animate(event, progress)
	battle_panel.animate(event, progress)


func finish_reveals(drained: bool) -> void:
	if drained:
		outcome_overlay.loot.finish_reveal()
		shop_casino_overlay.loot.finish_reveal()
		outcome_overlay.victory.finish_reveal()
	if map_event_overlay.visible:
		map_event_overlay.finish_reveal()


func can_finish_playback() -> bool:
	return shop_casino_overlay.scenery.playing() \
		or (playback.is_playing() and forge_overlay.is_visible_in_tree()) \
		or (playback.is_playing() and shop_casino_overlay.wheel.is_visible_in_tree()) \
		or (playback.is_playing() and outcome_overlay.can_finish_playback()) \
		or map_event_overlay.can_finish_playback(playback.is_playing())


func can_inspect() -> bool:
	return game_panel.visible and not visible and not board.movement_picker.visible and not board.rolling_own_die() \
		and _read_room.call().state.phase.kind != "scrollTargetChoice"


func _open_trade(player_id: String, selected_id := "") -> void:
	if _pending or playback.is_playing() or board.movement_picker.visible or not game_panel.visible:
		return
	var room: Dictionary = _read_room.call()
	if room.get("state") is not Dictionary or (visible and not inspect_overlay.visible):
		return
	if trade_overlay.open_draft(room.state, room.seat, player_id, selected_id):
		inspect_overlay.dismiss()
		_sync_overlay_visibility(room.state, room.seat)


func open_resources(player_id: String, selected_id := "") -> void:
	if can_inspect():
		inspect_overlay.open_resources(player_id, selected_id)
		_focus_inspect()


func _inspect_shop_inventory() -> void:
	var button := shop_casino_overlay.counter.bag
	if not button.is_visible_in_tree() or button.disabled:
		return
	_inspecting_shop = shop_casino_overlay.phase_key
	shop_casino_overlay.hide()
	inspect_overlay.open_resources(_read_room.call().seat)
	_focus_inspect()


func _inspect_reward_inventory() -> void:
	var button := outcome_overlay.victory.bag
	if not button.is_visible_in_tree() or button.disabled:
		return
	_inspecting_reward = true
	_minimize_decision(outcome_overlay)
	open_resources(_read_room.call().seat)


func _open_boss(region_id: String) -> void:
	if can_inspect():
		inspect_overlay.open_boss(region_id)
		_focus_inspect()


func _focus_inspect() -> void:
	_inspect_origin = get_viewport().gui_get_focus_owner() as Button
	_set_overlay_visible(true)
	_focus_visible(inspect_overlay.close_button)


func close_inspect() -> void:
	var origin := _inspect_origin
	_inspect_origin = null
	if _inspecting_reward:
		_restore_decision()
		_focus_visible(outcome_overlay.victory.bag)
		return
	var return_to_shop := not _inspecting_shop.is_empty()
	_inspecting_shop = []
	inspect_overlay.dismiss()
	refresh_requested.emit()
	if return_to_shop:
		_focus_visible(shop_casino_overlay.counter.bag)
	elif is_instance_valid(origin):
		_focus_visible(origin)


func _set_camp_shop_open(open: bool) -> void:
	if open:
		shop_casino_overlay.open_camp_shop(_read_room.call().state)
	else:
		shop_casino_overlay.close_camp_shop()
	refresh_requested.emit()


func _set_overlay_visible(is_open: bool) -> void:
	var changed := visible != is_open
	visible = is_open
	presentation_changed.emit(is_open, changed)
	$InspectShade.visible = inspect_overlay.visible and battle_panel.visible
	battle_panel.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if inspect_overlay.visible else Control.MOUSE_BEHAVIOR_INHERITED
	battle_panel.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if inspect_overlay.visible else Control.FOCUS_BEHAVIOR_INHERITED


func sync_focus(margin: Control, menu_open: bool) -> void:
	margin.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if visible else Control.FOCUS_BEHAVIOR_INHERITED
	game_panel.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if visible or menu_open else Control.FOCUS_BEHAVIOR_INHERITED
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if menu_open else Control.FOCUS_BEHAVIOR_INHERITED
