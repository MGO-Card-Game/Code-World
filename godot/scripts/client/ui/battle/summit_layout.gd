extends RefCounted

## 峰顶采用左下对右上的斜向构图。以战场 Field 为原点，前爪抓住平台的远沿。
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
## 头颈与前爪共用双倍分辨率。战场布局、肘部与爪痕仍按原来的格数定位。
const DRAGON_DENSITY := 2.0
## 贴图中的接触点，按原图像素标记。受击闪光和突刺落点共用下颌坐标。
const JAW := Vector2(78, 266)
const SWORD_TIP := Vector2(87, 3)
const BLADE := Vector2(60, 11)

var hero: Vector2
var hero_scale: int
var dragon_scale: float
var head: Vector2
var jaw: Vector2
var claw: Vector2
var exchange: Vector2
var verdict: Vector2
var dice_width: float
var step: int
var rim: float


func _init(field: Vector2) -> void:
	var unit := Giants.unit(field)
	hero_scale = unit
	# 窄高画布最多把龙放大一档，保留龙眼与近侧前爪之间的空间。
	step = clampi(ceili(field.y / 232.0), unit, unit + 1)
	dragon_scale = step / DRAGON_DENSITY
	rim = floorf(minf(field.y * 0.79, step * 172.0))
	claw = Vector2(floorf(maxf(field.x * 0.645, field.x - 174 * step)), rim - 97 * step)
	head = Vector2(floorf(maxf(field.x * 0.36, claw.x - 105 * step)), rim - 176 * step)
	jaw = head + JAW * dragon_scale
	# 宽屏让双方多拉开一点距离，保留旅者身后和长剑前方的空间。
	var reach := field.x * 0.25 + 145 * unit
	hero = Vector2(floorf(maxf(field.x * 0.165, claw.x - reach)), Giants.feet(field))
	var sword := hero.x + Giants.SUMMIT_HERO.get_width() * hero_scale * 0.5 + 10
	exchange = Vector2(floorf((sword + claw.x) * 0.5), rim + 3 * unit)
	dice_width = maxf(0, floorf(exchange.x - sword) - 9 * unit)
	verdict = Vector2(floorf(lerpf(hero.x, head.x, 0.49)), floorf(rim * 0.61))
