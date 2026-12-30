extends SceneTree
## One player for scripts/check-server.py: joins over real UDP, drives, and prints what it saw.
## Arguments: port name seconds password

const P = preload("res://net/protocol.gd")
const Client = preload("res://net/client.gd")
const Link = preload("res://net/enet_client.gd")

var client: Client
var seconds := 0.0
var clock := 0.0
var carry := 0.0
var seen := 0
var far := 0.0
var from := Vector2.INF
var joins := 0
var was := false


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	Engine.max_fps = 120
	seconds = a[2].to_float()
	var roads = load("res://roads.gd").new()
	root.add_child(roads)
	roads.setup()
	client = Client.new(roads, Link.new())
	client.closed.connect(func(reason: String) -> void: print("BOT ", a[1], " closed: ", reason))
	client.open("127.0.0.1", a[0].to_int(), a[1], P.default_look(), a[3] if a.size() > 3 else "")


func _process(dt: float) -> bool:
	clock += dt
	carry = minf(carry + dt, 0.2)
	while carry >= P.TICK:
		carry -= P.TICK
		client.poll(P.TICK)
		client.drive({"gas": 0.5, "steer": 0.0})
	if client.online() and not was: joins += 1
	was = client.online()
	seen = maxi(seen, client.remotes.size())
	if client.sim:
		if not from.is_finite(): from = client.sim.pos
		far = maxf(far, client.sim.pos.distance_to(from))
	if clock < seconds and client.state != Client.OFF:
		return false
	print("BOT ", JSON.stringify({"online": client.online(), "joins": joins, "seen": seen, "meters": roundi(far), "corrections": client.stats.corrections,
		"resyncs": client.stats.resyncs, "rtt": roundi(client.rtt * 1000.0), "snapshots": client.stats.snapshots}))
	client.close()
	return true
