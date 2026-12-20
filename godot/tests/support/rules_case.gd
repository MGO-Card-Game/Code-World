extends "res://tests/support/catalog_fixture.gd"

const Game = preload("res://scripts/shared/session/local_game.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Resources = Pve.Resources
const A := "player1"
const B := "player2"


## 无效操作不能扣费、消耗随机数或丢失待办。比较完整快照，避免各组只检查部分字段。
func _reject(game: Game, seat: String, action: Dictionary, label := "") -> void:
	var before := game.snapshot()
	var reason := label if not label.is_empty() else "拒绝 %s 的操作 %s" % [seat, action]
	check.call(not game.submit(seat, action) and game.snapshot() == before, reason + "，完整状态不变")
