class_name InspectOverlay
extends PanelContainer

signal action_requested(action: Dictionary)
signal close_requested
signal restore_requested

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const Scenery = preload("res://scripts/ui/battle_scenery.gd")
const Catalog = preload("res://scripts/data/content_catalog.gd")
const Inventory = preload("res://scripts/ui/inspect_inventory.gd")
const MapUse = preload("res://scripts/ui/map_scroll_use.gd")
const Playback = preload("res://scripts/anim/playback_controller.gd")
const Visual = preload("res://scripts/anim/visual_state.gd")
const StageProgress = preload("res://scripts/ui/stage_progress.gd")

@onready var inventory: Inventory = %Inventory
@onready var portrait: TextureRect = %Portrait
@onready var kicker: Label = %Kicker
@onready var title: Label = %Title
@onready var details: Label = %Details
@onready var parameter: SpinBox = %Parameter
@onready var preview: Label = %Preview
@onready var use_card: Button = %UseCard
@onready var close_button: Button = %Close
@onready var restore: Button = %Restore

var _attack := Label.new()
var _defense := Label.new()
var _movement := Label.new()
var _gold := Label.new()
var _state: Dictionary
var _viewer := ""
var _playback: Playback
var _page := ""
var _player_id := ""
var _enemy_id := ""
var _enemy_info: Dictionary
var _region_id := ""
var _selected_id := ""
var _configured_id := ""
var _config := ""
var _blessing_slots: Array = []
var _entry_key: Array = []


func _ready() -> void:
	add_theme_stylebox_override("panel", Palette.pixel_box(Palette.PANEL, Palette.BORDER_WARM, 12))
	for frame: PanelContainer in [%Shelf, %ProfileStats, %IntelFrame]:
		frame.add_theme_stylebox_override("panel", Palette.flat_box(Palette.FIELD_BG, Palette.PANEL_RAISED, 2, 8))
	for block: PanelContainer in [%StatBlock, %DiceBlock]:
		block.add_theme_stylebox_override("panel", Palette.flat_box(Palette.PANEL_RAISED, Palette.BORDER, 0, 6))
	%DetailFrame.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.PANEL_RAISED, Palette.BORDER_WARM, 8))
	%Heart.texture = Sprites.scaled("heart", 12)
	for entry: Array in [["sword", _attack], ["shield", _defense], ["d6", _movement], ["coin", _gold]]:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = SIZE_EXPAND_FILL
		%Attrs.add_child(row)
		row.add_child(Sprites.icon(Sprites.scaled(entry[0], 12)))
		var label: Label = entry[1]
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(label)
	_gold.add_theme_color_override("font_color", Palette.GOLD)
	%Landscape.resized.connect(_resize_landscape)
	%Center.draw.connect(_draw_portrait_shadow)
	Palette.style_ghost_button(close_button)
	Palette.style_primary_button(use_card, Palette.FONT_SIZE)
	close_button.pressed.connect(close_requested.emit)
	restore.pressed.connect(restore_requested.emit)
	inventory.selected.connect(_select_item)
	parameter.value_changed.connect(func(_value: float) -> void: _update_preview())
	use_card.pressed.connect(_use_selected)


func open_resources(player_id: String, selected_id := "") -> void:
	_player_id = player_id
	_selected_id = selected_id
	_configured_id = ""
	%DetailScroll.scroll_vertical = 0
	%BlessingScroll.scroll_vertical = 0
	inventory.reset_scroll()
	_open("resources")
	if inventory.scroll_buttons.has(selected_id):
		_reveal_selected_scroll.call_deferred(selected_id)


func _reveal_selected_scroll(id: String) -> void:
	if _page == "resources" and id == _selected_id and inventory.scroll_buttons.has(id):
		%HandScroll.ensure_control_visible(inventory.scroll_buttons[id])


func open_enemy(enemy: Dictionary, enemy_id := "") -> void:
	var battle := _playback.lingering_battle if _playback != null else {}
	_enemy_info = enemy
	_enemy_id = enemy_id if not enemy_id.is_empty() else enemy.get("id", battle.get("enemyId", ""))
	if _enemy_id.is_empty():
		var kind = Catalog.load_catalog().enemies.find_key(enemy)
		if kind != null:
			_enemy_id = kind
	var player: Dictionary = _state.get("players", {}).get(battle.get("aPlayerId", _viewer), {})
	var tile := _tile_at(int(battle.get("tileIndex", player.get("position", -1))))
	_region_id = battle.get("stageId", tile.get("region", ""))
	_open("enemy")


func open_boss(region_id: String) -> void:
	_region_id = region_id
	var region := _region()
	if region.is_empty():
		return
	_enemy_id = region.bossEnemyId
	_enemy_info = Catalog.enemy_info(_enemy_id)
	_open("boss")


func _open(page: String) -> void:
	_page = page
	var resources := page == "resources"
	inventory.visible = resources
	%ProfileStats.visible = resources
	%BlessingHeading.visible = resources
	%BlessingScroll.visible = resources
	%IntelFrame.visible = not resources
	%PortraitFrame.size_flags_vertical = SIZE_FILL if resources else SIZE_EXPAND_FILL
	%IntelScroll.scroll_vertical = 0
	show()
	_render()


func has_scroll_selection() -> bool:
	return not _configured_id.is_empty() or inventory.scroll_buttons.has(_selected_id)


func dismiss() -> void:
	hide()
	_page = ""
	_selected_id = ""
	_configured_id = ""
	_config = ""
	inventory.clear_items()


func sync(state: Dictionary, viewer: String, playback: Playback, can_restore: bool) -> void:
	_state = state
	_viewer = viewer
	_playback = playback
	restore.visible = can_restore
	restore.text = "返回战斗奖励" if state.get("phase", {}).get("kind") == "pveReward" else "返回当前决策"
	if visible:
		_render()


func _render() -> void:
	if _page == "resources":
		_show_resources()
	elif _page in ["enemy", "boss"]:
		_show_enemy()


func _show_resources() -> void:
	var player: Dictionary = _state.players[_player_id]
	var derived: Dictionary = _state.playerDerived[_player_id]
	var mine := _player_id == _viewer
	var pending := _playback.queue.pending_events()
	var color := Color.from_string(player.get("color", ""), Palette.ROSTER_PLAYER_FALLBACK)
	var shown_position := Visual.visual_position(player, pending)
	var tile := _tile_at(shown_position)
	_region_id = tile.get("region", "")
	var region := _region(shown_position)
	_region_id = region.get("id", _region_id)
	title.text = player.name
	kicker.text = "旅者档案 · 我的背包" if mine else "旅者档案 · 对手"
	%Emblem.texture = Sprites.scaled("bag", 24)
	_show_portrait(Sprites.traveler_portrait(color), color, "%s · %02d %s" % [
		region.get("name", "—"), shown_position, tile.get("label", "—")])

	var hp := Visual.visual_hp(player, pending, _playback.lingering_battle)
	var maximum := Visual.visual_max_hp(player, pending)
	%HPBar.max_value = maxi(1, maximum)
	%HPBar.value = hp
	%HP.text = "%d/%d" % [hp, maximum]
	_gold.text = "金币 %d" % Visual.visual_gold(player, pending)
	_attack.text = _combat_stat("攻击", derived.attack, player.baseAttack)
	_defense.text = _combat_stat("防御", derived.defense, player.baseDefense)
	_movement.text = "移动 %dD%d" % [derived.movementDiceCount, derived.movementSides]
	_show_blessings(player.blessings, derived.blessingCapacity, pending)
	var selection := inventory.show_items(player, mine, pending, _selected_id)
	if selection.is_empty():
		_selected_id = ""
		_show_details({})
	elif selection.scroll:
		_show_scroll(selection.info, player, region)
	else:
		_show_details(selection.info)


static func _combat_stat(label: String, effective: int, base: int) -> String:
	return "%s %d" % [label, effective] + ("（基础 %d）" % base if effective != base else "")


func _show_portrait(texture: Texture2D, edge: Color, location: String) -> void:
	if portrait.texture != texture:
		portrait.texture = texture
		_resize_landscape()
	%Landscape.texture = Scenery.LANDSCAPES.get(_region_id, Scenery.LANDSCAPES.foothill)
	var frame: PanelContainer = %PortraitFrame
	var border := frame.get_theme_stylebox("panel") as StyleBoxFlat
	if border == null or border.border_color != edge:
		frame.add_theme_stylebox_override("panel", Palette.flat_box(Palette.FIELD_BG, edge, 2, 4))
	%Location.text = location


func _resize_landscape() -> void:
	%Landscape.material.set_shader_parameter("canvas_size", %Landscape.size)
	if portrait.texture != null:
		var foot_y := floorf((%Landscape.size.y + portrait.texture.get_height()) * 0.5) - 3
		%Landscape.material.set_shader_parameter("platform_y", foot_y - 16)
		%Center.queue_redraw()


func _draw_portrait_shadow() -> void:
	if portrait.texture == null:
		return
	var center: CenterContainer = %Center
	var radius := clampi(portrait.texture.get_width() / 3, 4, 23)
	var x := floori(center.size.x * 0.5)
	var y := floori((center.size.y + portrait.texture.get_height()) * 0.5) - 3
	center.draw_rect(Rect2i(x - radius, y, radius * 2, 2), Palette.LOBBY_SHADOW)
	center.draw_rect(Rect2i(x - radius + 3, y + 2, radius * 2 - 6, 1), Palette.LOBBY_SHADOW)


func _show_blessings(blessings: Array, capacity: int, pending: Array) -> void:
	var kinds := []
	for item: Dictionary in blessings:
		if Visual.is_revealed(item.instanceId, pending):
			kinds.append(item.kind)
	%BlessingHeading.text = "赐福 · %d/%d" % [kinds.size(), capacity]
	if _blessing_slots == [kinds, capacity]:
		return
	_blessing_slots = [kinds, capacity]
	_clear_entries(%Blessings)
	for kind: String in kinds:
		var info := Catalog.blessing_info(kind)
		_add_entry(%Blessings, info.name, info.description, Palette.HEALING, Sprites.scaled("star", 12))
	if capacity > kinds.size() or kinds.is_empty():
		_add_label(%Blessings, "空赐福槽 · %d" % (capacity - kinds.size()) if capacity > kinds.size() else "暂无赐福槽", Palette.MUTED)


func _select_item(id: String) -> void:
	_selected_id = "" if _selected_id == id else id
	_configured_id = ""
	%DetailScroll.scroll_vertical = 0
	_show_resources()


func _show_details(info: Dictionary) -> void:
	_config = ""
	_configured_id = ""
	_scroll_controls(false, false, "")
	if info.is_empty():
		%DetailTitle.text = "物品详情"
		%DetailType.text = ""
		details.text = "选择装备查看效果。" if _viewer != _player_id else "选择装备或卷轴查看效果。"
	else:
		_item_text(info)


func _item_text(info: Dictionary) -> void:
	%DetailTitle.text = info.name
	%DetailType.text = "%s · %s" % [Inventory.category_label(info), info.rarity]
	%DetailType.add_theme_color_override("font_color", Palette.RARITY_LINE[info.rarity])
	details.text = _effect(info)


func _show_scroll(info: Dictionary, player: Dictionary, region: Dictionary) -> void:
	_item_text(info)
	var reason := MapUse.disabled_reason(_state, _viewer, _selected_id, info, _playback.is_playing())
	_config = info.mapConfig
	var configurable := reason.is_empty() and _config != "none"
	_scroll_controls(true, configurable, reason)
	use_card.text = "确认使用" if configurable else "立即使用"
	if not configurable:
		return
	var low := 1
	var high: int
	match _config:
		"chooseMovement":
			high = _state.playerDerived[_viewer].movementSides
		"teleport":
			high = info.teleportMaxDistance
		"teleportAnywhere":
			low = region.startIndex
			high = region.endIndex
	var initial: int = player.position if _config == "teleportAnywhere" else high
	var value := int(parameter.value) if _configured_id == _selected_id else initial
	# Avoid rewriting the LineEdit during a broadcast while a target is being typed.
	parameter.set_block_signals(true)
	if parameter.min_value != low:
		parameter.min_value = low
	if parameter.max_value != high:
		parameter.max_value = high
	var next_value := clampi(value, low, high)
	if parameter.value != next_value:
		parameter.value = next_value
	parameter.set_block_signals(false)
	var prefix := "目标格" if _config == "teleportAnywhere" else "移动格数"
	if parameter.prefix != prefix:
		parameter.prefix = prefix
	_configured_id = _selected_id
	_update_preview()


func _scroll_controls(selected: bool, configuring: bool, reason: String) -> void:
	%Actions.visible = selected
	use_card.visible = selected
	use_card.disabled = not selected or not reason.is_empty()
	parameter.visible = configuring
	preview.visible = configuring
	if not configuring:
		preview.text = ""
	%Reason.text = reason
	%Reason.visible = not reason.is_empty()


func _tile_at(position_id: int) -> Dictionary:
	for tile: Dictionary in _state.get("map", {}).get("tiles", []):
		if int(tile.id) == position_id:
			return tile
	return {}


func _region(position_id := -1) -> Dictionary:
	for region: Dictionary in _state.get("map", {}).get("regions", []):
		if region.id == _region_id:
			return region
		if _region_id.is_empty() and region.startIndex <= position_id and position_id <= region.endIndex:
			return region
	return {}


func _update_preview() -> void:
	if not parameter.visible:
		return
	var target := int(parameter.value)
	if _config != "teleportAnywhere":
		var player: Dictionary = _state.players[_viewer]
		var region := _region()
		target = wrapi(int(player.position) + target, int(region.startIndex), int(region.endIndex) + 1)
	preview.text = "预计落点 · %02d · %s" % [target, _tile_at(target).get("label", "—")]


func _use_selected() -> void:
	if not use_card.is_visible_in_tree() or use_card.disabled or _player_id != _viewer:
		return
	var action := {"type": "useMapScroll", "instanceId": _selected_id}
	if _config != "none":
		action["targetPosition" if _config == "teleportAnywhere" else "distance"] = int(parameter.value)
		close_requested.emit()
	action_requested.emit(action)


func _show_enemy() -> void:
	var boss := _page == "boss"
	var region := _region()
	var enemy := _enemy_info
	var battle := _playback.lingering_battle if _playback != null else {}
	var fighting: bool = battle.get("enemyId") == _enemy_id
	var affix: Dictionary = enemy.get("affix", {})
	if fighting:
		enemy = enemy.merged(_playback.lingering_battle_enemy, true)
		if battle.has("enemyAffix"):
			affix = Catalog.affix_info(battle.enemyAffix)
	title.text = enemy.get("name", "对手")
	kicker.text = "精英敌人" if enemy.get("tier") == "elite" else "山路敌人"
	if boss:
		kicker.text = "%s · 首领情报" % region.name
	%Emblem.texture = Sprites.scaled("crown" if boss else "sword", 24)
	var edge: Color = Palette.REGION_PALETTES.get(_region_id, Palette.REGION_PALETTES.foothill)[2]
	_show_portrait(Sprites.boss(_enemy_id) if boss else Sprites.enemy_portrait(_enemy_id), edge, region.get("name", "山路遭遇"))
	var life := _stat(enemy, "maxHp")
	if fighting and battle.has("hpB"):
		life = "%d/%s" % [Visual.visual_battle_hp(battle, "b", _playback.queue.pending_events()), life]
	%EnemyStats.text = "生命 %s · 攻击 %s · 防御 %s" % [life, _stat(enemy, "attack"), _stat(enemy, "defense")]
	%EnemyDice.text = "攻击骰 %s · 防御骰 %s" % [_dice(enemy, "attack"), _dice(enemy, "defense")]
	var conditions := StageProgress.new(region, _state.players[_viewer]).conditions if boss else ""
	var key := [_page, _enemy_id, affix, enemy.get("abilities", []), conditions]
	if _entry_key == key:
		return
	_entry_key = key
	_clear_entries(%EnemyEntries)
	if boss:
		_add_entry(%EnemyEntries, "挑战条件", conditions, Palette.GOLD, Sprites.scaled("key", 12))
	if not affix.is_empty():
		_add_label(%EnemyEntries, "精英词条", Palette.GOLD)
		var icon := Sprites.affix_icon(battle.get("enemyAffix", "") if fighting else "")
		_add_entry(%EnemyEntries, "%s · %s" % [affix.name, affix.rarity], _effect(affix), Palette.RARITY_LINE[affix.rarity], icon, true)
	_add_label(%EnemyEntries, "特殊能力", Palette.GOLD)
	for ability: Dictionary in enemy.get("abilities", []):
		_add_entry(%EnemyEntries, ability.name, _effect(ability), Palette.MUTED)
	if enemy.get("abilities", []).is_empty():
		_add_label(%EnemyEntries, "无特殊能力", Palette.MUTED)
	if boss:
		var victory := "胜利即赢得本局。" if region.id == "summit" else "胜利后进入下一阶段。"
		_add_entry(%EnemyEntries, "挑战结果", victory + "战败后恢复至半血并返回本阶段检查点。", Palette.ENEMY_NAME)


static func _stat(enemy: Dictionary, key: String) -> String:
	return str(int(enemy[key])) if enemy.has(key) else "—"


static func _dice(enemy: Dictionary, role: String) -> String:
	if not enemy.has(role + "Dice") or not enemy.has(role + "Sides"):
		return "—"
	var count := int(enemy[role + "Dice"])
	var sides := int(enemy[role + "Sides"])
	return "%d×D%d" % [count, sides] if count > 1 else "D%d" % sides


static func _effect(info: Dictionary) -> String:
	var lines := PackedStringArray([info.description])
	for keyword: String in info.get("keywords", []):
		var rule := Catalog.keyword_info(keyword)
		lines.append("【%s】%s" % [rule.label, rule.rule])
	return "\n".join(lines)


static func _clear_entries(list: VBoxContainer) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()


static func _add_label(parent: Container, caption: String, tint: Color) -> void:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)


static func _add_entry(list: VBoxContainer, heading: String, effect: String, edge: Color, icon: Texture2D = null, outlined := false) -> void:
	var frame := PanelContainer.new()
	var style := Palette.flat_box(Palette.PANEL_RAISED, edge, Palette.UNIT if outlined else 0, 6)
	style.border_width_left = Palette.UNIT
	frame.add_theme_stylebox_override("panel", style)
	list.add_child(frame)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 2)
	frame.add_child(content)
	var row := HBoxContainer.new()
	content.add_child(row)
	if icon != null:
		row.add_child(Sprites.icon(icon))
	_add_label(row, heading, edge)
	_add_label(content, effect, Palette.TEXT)
