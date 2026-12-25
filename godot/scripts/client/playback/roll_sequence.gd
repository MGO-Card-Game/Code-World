extends RefCounted

## 双掷仍是一个攻防事件。骰面、落地音、战报和总值共用队列进度，跳过时无需清理计时器。
const Visual = preload("res://scripts/client/playback/visual_state.gd")

const SPIN_MS := 200.0
const SECOND_MS := 380.0
const CHOOSE_MS := 680.0
const PAIR_MS := 1160
const GROUP_MS := 870
const COMPARE_MS := 560
const RESULT_MS := 420

var elapsed: float
var remaining: float
var group := -1
var pair_time: float


## 预言叠加逐颗取值时，每组缩短到 GROUP_MS。最后复用两组结果，不再落骰。
func _init(event: Dictionary, progress: float) -> void:
	var duration := duration_ms(event)
	# 归一化进度还原到微秒，避免 435 ms 等边界因浮点误差推迟一帧。
	elapsed = snappedf(progress * duration, 0.001)
	remaining = duration - RESULT_MS - elapsed
	pair_time = elapsed
	if nested(event):
		group = mini(2, floori(elapsed / GROUP_MS))
		if group == 2:
			pair_time = PAIR_MS - remaining
		else:
			pair_time = (elapsed - group * GROUP_MS) * PAIR_MS / GROUP_MS


func landing_step() -> int:
	if group == 2:
		return 4
	return maxi(0, group) * 2 + int(pair_time >= SPIN_MS) + int(pair_time >= SECOND_MS + SPIN_MS)


static func active(event: Dictionary) -> bool:
	return event.get("type") in ["attackRolled", "defenseRolled"] and not event.get("hidden", false) \
		and (event.has("perDie") or event.has("prophecy"))


static func nested(event: Dictionary) -> bool:
	return event.has("prophecy") and event.prophecy.attempts[0].has("perDie")


static func duration_ms(event: Dictionary) -> int:
	return (2 * GROUP_MS + COMPARE_MS if nested(event) else PAIR_MS) + RESULT_MS


static func reveal_at(event: Dictionary) -> float:
	if not active(event):
		return Visual.ROLL_LAND_AT
	return 1.0 - float(RESULT_MS) / duration_ms(event)


static func comparing(event: Dictionary, progress: float) -> bool:
	return active(event) and progress < reveal_at(event)
