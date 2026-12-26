extends RefCounted

## 两场巨型首领共用的贴图、落脚线和缩放。峰顶的斜向构图见 summit_layout.gd。
const PORTRAITS := {
	"frostFang": preload("res://assets/battle/giants/frostFang.png"),
	"dragon": preload("res://assets/battle/giants/dragon.png"),
}
const FLOORS := {
	"frostFang": preload("res://assets/battle/giants/ice_shelf.png"),
	"dragon": preload("res://assets/battle/giants/cloud_altar.png"),
}
const BACK := preload("res://assets/battle/giants/traveler_back.png")
const SUMMIT_HERO := preload("res://assets/battle/giants/traveler_summit.png")
const THRUST := preload("res://assets/battle/giants/traveler_thrust.png")
const DRAGON_UPPER_ARM := preload("res://assets/battle/giants/dragon_upper_arm.png")
const DRAGON_CLAW := preload("res://assets/battle/giants/dragon_claw.png")
const DIE_SIZE := 12
## 只替换兜帽与披风的三档蓝色，皮带、靴子、金属和轮廓共用底图。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Values = preload("res://scripts/shared/data/description_values.gd")
const CLOTH := [
	[Color("70313a"), Color("e46742"), Color("ffb774")],
	[Color("184770"), Color("3391c3"), Color("8ae9ed")],
	[Color("364a3d"), Color("8fc58a"), Color("c5efa3")],
	[Color("683687"), Color("bb76df"), Color("f1c3ff")],
]
static var _traveler_textures: Dictionary[Texture2D, Dictionary] = {}


static func frost_threshold(max_hp: int) -> int:
	var frost := Values.Encounter.enemy(Rules.load_rules(), "frostFang", "beforeRoll")
	return floori(float(max_hp) / frost.divisor)


static func health_marks(enemy_id: String, max_hp: int) -> Array[int]:
	if enemy_id == "frostFang":
		return [frost_threshold(max_hp)]
	if enemy_id == "dragon":
		var dragon := Values.Encounter.enemy(Rules.load_rules(), enemy_id, "beforeRoll")
		return [int(dragon.strikeHp), int(dragon.rageHp)]
	return []


## 霜锋之牙在半血时已失效，巨龙的两个阶段都要低于刻度才触发。
static func threshold_passed(enemy_id: String, hp: float, mark: int) -> bool:
	return hp <= mark if enemy_id == "frostFang" else hp < mark


static func unit(field: Vector2) -> int:
	return clampi(floori(minf(field.x / 392, field.y / 178)), 2, 4)


static func edge(field: Vector2) -> float:
	# 爪尖略低于冰沿。长画布也要裁去上缘，避免首领漂在半空。
	return minf(floorf(field.y * 0.40), unit(field) * 90.0)


static func feet(field: Vector2) -> float:
	return floorf(field.y - 27.0)


static func midpoint(field: Vector2) -> float:
	var chin := edge(field) + 5 * unit(field)
	var hood := feet(field) - BACK.get_height() * unit(field)
	return floorf((chin + hood) * 0.5)


static func dice_offset(field: Vector2) -> float:
	return clampf(floorf((midpoint(field) - edge(field) - unit(field) * 5) * 0.58), 27, 60)


static func traveler(color: Color, pose: Texture2D = BACK) -> Texture2D:
	var seat := maxi(0, Palette.SEAT_COLORS.find(color))
	if not _traveler_textures.has(pose):
		_traveler_textures[pose] = {}
	var cached := _traveler_textures[pose]
	if cached.has(seat):
		return cached[seat]
	# 无窗口渲染器会复用同一个 Image，换色只能修改副本。
	var image := pose.get_image().duplicate() as Image
	# 峰顶亮蓝 #55bde8 的绿色通道为 189，沿用背身图的高光阈值会丢掉亮边。
	var highlight := 190 if pose == BACK else 180
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.a == 0 or c.g8 - c.r8 <= 12 or c.b8 - c.r8 <= 36:
				continue
			var shade := 2 if c.g8 > highlight else (1 if c.g8 > 94 else 0)
			image.set_pixel(x, y, CLOTH[seat][shade])
	cached[seat] = ImageTexture.create_from_image(image)
	return cached[seat]
