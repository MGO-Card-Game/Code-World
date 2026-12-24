extends RefCounted

## 每名角色复用一个采样器。跳播、换边或下一个事件都从中性姿态重新计算。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Summit = preload("res://scripts/client/ui/battle/summit_layout.gd")
const Impact = preload("res://scripts/client/ui/battle/battle_impact.gd")
const STANCE_STEP := 5
const FLASH_END := (2.0 / 60.0) / 0.56

var offset := Vector2.ZERO
var tint := Color.WHITE
var flashing := false


func sample(side: String, event: Dictionary, progress: float, paired_hit: bool, defeated: bool, giant: bool, summit: Summit) -> void:
	offset = Vector2.ZERO
	tint = Color.WHITE
	flashing = false
	var kind: String = event.get("type", "")
	if kind == "battleRoundAdvanced":
		offset.y = -roundi(STANCE_STEP * sin(PI * progress))
	elif kind == "battleDamage":
		var direction := 1 if side == "a" else -1
		var pulse := sin(PI * minf(progress * 2, 1.0))
		if paired_hit and event.get("targetSide") != side:
			if summit:
				if side == "b":
					offset = Vector2(-roundi(17 * pulse * summit.hero_scale), roundi(5 * pulse * summit.hero_scale))
			elif giant:
				offset.y = -direction * roundi(14 * pulse)
			else:
				offset = Vector2(direction * roundi(20 * pulse), -roundi(4 * pulse))
		elif event.get("targetSide") == side and int(event.get("amount", 0)) > 0:
			if summit:
				offset = Vector2(-direction * roundi(8 * pulse * summit.hero_scale), -roundi(3 * pulse * summit.hero_scale))
			elif giant:
				offset.y = direction * roundi(8 * pulse)
			else:
				offset.x = -direction * roundi(12 * pulse)
			var strength := Impact.power(event)
			tint = Color.WHITE.lerp(Palette.DANGER, pulse * (0.36 + strength * 0.12))
			flashing = progress < FLASH_END * (1.0 if strength == 1 else 1.5)
	elif kind == "battleHealed" and event.get("targetSide") == side and int(event.get("amount", 0)) > 0:
		tint = Color.WHITE.lerp(Palette.HEALING, sin(PI * progress) * 0.4)
	elif kind == "battleEnded" and defeated:
		offset.y = roundi(8 * progress)
		if progress < 0.75 and floori(progress * 8) % 2 == 1:
			tint.a = 0.25
	if summit and side == "b":
		tint *= Color(0.88, 0.84, 0.95)
	if defeated and kind != "battleDamage":
		tint = tint.darkened(0.4)
