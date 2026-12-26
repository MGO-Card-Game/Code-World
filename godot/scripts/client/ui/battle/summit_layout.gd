extends RefCounted

## 峰顶采用左下对右上的斜向构图。以战场 Field 为原点，前爪抓住平台的远沿。
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
## 巨龙上身、上臂和前爪共用双倍分辨率。关节与爪痕按战场格数定位。
const DRAGON_DENSITY := 2.0
## 贴图中的接触点，按原图像素标记。受击闪光和突刺落点共用下颌坐标。
const JAW := Vector2(50, 275)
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
var step: float
var rim: float


func _init(field: Vector2) -> void:
	var unit := Giants.unit(field)
	hero_scale = unit
	# 窄高画布以场宽限制上身与前爪的共同倍率，让肩部保持在画面内。
	var height_step := clampi(ceili(field.y / 232.0), unit, unit + 1)
	step = clampf(field.x / 451.0, 2.0, height_step)
	dragon_scale = step / DRAGON_DENSITY
	# 上身在探身和后仰时仍需越过画面的上缘和右缘。
	rim = floorf(minf(field.y * 0.79, 160 * step))
	head = Vector2(floorf(maxf(field.x * 0.35, field.x - 600 * dragon_scale)), rim - roundf(344 * dragon_scale))
	jaw = head + JAW * dragon_scale
	# 前肢以躯干为锚点，保证肘部在不同宽高比下也能留在画面内。
	claw = head + (Vector2(306, 194) * dragon_scale).round()
	# 胸口前方预留原有的攻防骰空间。
	var lane_end := floorf(maxf(field.x * 0.645, field.x - 174 * step))
	var reach := field.x * 0.25 + 145 * unit
	# 旅者上步后，剑尖和龙头之间仍能亮出一张卷轴。
	var tip := Giants.SUMMIT_HERO.get_width() * hero_scale * 0.5 + 10
	var home := maxf(field.x * 0.165, lane_end - reach)
	hero = Vector2(floorf(minf(home, head.x - tip - 128)), Giants.feet(field))
	var sword := hero.x + tip
	exchange = Vector2(floorf((sword + lane_end) * 0.5), rim + 3 * unit)
	dice_width = maxf(0, floorf(exchange.x - sword) - 9 * unit)
	verdict = Vector2(floorf(lerpf(hero.x, head.x, 0.49)), floorf(rim * 0.61))
