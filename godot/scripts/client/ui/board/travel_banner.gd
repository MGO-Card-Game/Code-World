extends PanelContainer

const Route = preload("res://scripts/client/playback/movement_route.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Face = preload("res://scripts/client/ui/common/roll_face.gd")

const TERRAIN := {"start": "营地", "gate": "守关门", "battle": "战斗格", "elite": "精英格",
	"treasure": "宝箱格", "event": "事件格", "shop": "商店", "spring": "泉水", "blessing": "赐福格",
	"tunnel": "地道", "boss": "首领格", "forge": "铁匠铺"}

var dice := HBoxContainer.new()
var lines := VBoxContainer.new()
var title := Label.new()
var route := Label.new()


func _init() -> void:
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	z_index = 3
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	dice.add_theme_constant_override("separation", Palette.MAP_DIE_GAP)
	row.add_child(dice)
	row.add_child(lines)
	title.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.custom_minimum_size.x = 352
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	route.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	route.clip_text = true
	route.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	Palette.apply_text_shadow(title, 2)
	lines.add_child(title)
	lines.add_child(route)
	hide()


## 骰子落定前后都只画骰面。双骰各自落在对局下发的点数上。
func show_roll(event: Dictionary, progress: float) -> void:
	show()
	lines.hide()
	dice.show()
	var faces: Array = event.get("dice", [])
	var count := maxi(1, faces.size())
	for index in maxi(count, dice.get_child_count()):
		if index == dice.get_child_count():
			var face := Face.new()
			face.art_size = Palette.MAP_DIE_SIZE
			face.custom_minimum_size = Vector2(Palette.MAP_DIE_SLOT)
			dice.add_child(face)
		var die: Face = dice.get_child(index)
		die.visible = index < count
		if die.visible:
			var value := int(event.get("value", 0)) if faces.is_empty() else int(faces[index])
			die.present(value, int(event.get("sides", 6)), progress, index)


func show_route(player_name: String, motion: Route) -> void:
	var origin := motion.origin
	var destination := motion.destination
	var arrived := motion.trip >= 1.0
	var action := "步行 %d 格" % motion.steps if motion.steps > 0 else "后退 %d 格" % absi(motion.steps)
	if motion.steps == 0:
		action = {"retreat": "撤回", "teleport": "传送", "tunnel": "穿越地道"}[motion.jump]
	show()
	dice.hide()
	lines.show()
	var caption := "抵达" if arrived else action
	route.text = "%d %s  →  %d %s" % [int(origin.id), origin.label, int(destination.id), destination.label]
	if arrived:
		var kind: String = destination.get("type", "")
		if TERRAIN.has(kind):
			caption += " · " + TERRAIN[kind]
	Palette.fit_player_name(title, "", player_name, " · " + caption, title.custom_minimum_size.x)
