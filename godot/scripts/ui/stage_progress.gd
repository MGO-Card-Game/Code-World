extends RefCounted

## 头像、信息卡和守关门都从已播到的地区进度取值。预览地区时由调用方指定地区。
var target := 0
var laps := 0
var has_key := false
var hint := ""
var short_hint := ""
var conditions := ""


func _init(region: Dictionary, player: Dictionary) -> void:
	if region.is_empty():
		return
	var progress: Dictionary = player.get("stageProgress", {}).get(region.id, {})
	has_key = progress.get("bossKeyPurchased", false)
	var goals := PackedStringArray()
	var steps := PackedStringArray()
	for req: Dictionary in region.get("requirements", []):
		goals.append(req.label)
		if req.type == "laps":
			target = int(req.target)
			laps = clampi(int(progress.get("laps", 0)), 0, target)
			hint = "已绕场 %d/%d 圈" % [laps, target]
			if laps < target:
				steps.append("已完成 %d/%d 圈，再绕 %d 圈" % [laps, target, target - laps])
		elif req.type == "eliteVictories":
			var wins := int(progress.get("eliteVictories", 0))
			hint = "精英胜场 %d/%d" % [wins, req.target]
			if wins < int(req.target):
				steps.append("已击败 %d/%d 名精英，再击败 %d 名" % [wins, req.target, int(req.target) - wins])
	var next: String
	if progress.get("bossDefeated", false):
		hint = "已击败首领"
		next = "本席已击败该地区首领。"
	elif has_key:
		hint = "已获首领钥匙"
		next = "已取得首领钥匙，可在守关门从「首领入口」发起挑战。"
	elif not steps.is_empty():
		next = "，".join(steps) + "即可在守关门购买钥匙。"
	elif goals.is_empty():
		hint = "无需绕场"
		next = "可在守关门购买钥匙，再从「首领入口」发起挑战。"
	else:
		next = "%s，已满足挑战条件，可在守关门购买钥匙。" % hint
	short_hint = "%s  %s" % [region.name, hint]
	hint = "%s · %s" % [region.name, hint]
	conditions = "%s · %s\n%s" % [region.name, "无需阶段任务" if goals.is_empty() else " · ".join(goals), next]
