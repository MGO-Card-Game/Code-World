extends RefCounted

const Host = preload("res://scripts/client/session/local_host.gd")


static func run(check: Callable) -> void:
	var host := Host.new(Host.Game.new(3))
	for seat: String in host._game.member_seats():
		host.bind_peer("local/" + seat, seat)
	var action := {"type":"restart", "seed":108}
	check.call(not host.submit("local/player2", "retry", action), "本机二席不能直接向房主发起重开")
	check.call(host.submit("local/player1", "retry", action), "房主允许重开")
	var after := host._game.snapshot()
	check.call(host.submit("local/player1", "retry", action) and host._game.snapshot() == after,
		"房主重试同一请求不会重新结算或再次递增事件号")
	check.call(not host.submit("local/player1", "retry", {"type":"restart", "seed":1})
		and host._game.snapshot() == after, "相同请求号不能覆盖已经接受的重开")
