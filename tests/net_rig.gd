extends RefCounted
## A room and any number of clients on a simulated network, for the net* suites.

const P = preload("res://net/protocol.gd")
const Room = preload("res://net/room.gd")
const Client = preload("res://net/client.gd")
const Course = preload("res://net/course.gd")
const Loop = preload("res://tests/net_loop.gd")
const Sim = preload("res://vehicles/vehicle_sim.gd")
const DT := 1.0 / 60.0

var roads
var net: Loop
var room: Room
var clients: Array[Client] = []
## Per client: Callable(client) -> controls, or null for a parked car.
var drivers := {}


func setup(seed_value: int = 1) -> void:
	net = Loop.new(seed_value)
	room = Room.new()
	room.setup(roads, net.server())
	clients.clear()
	drivers.clear()


func join(name: String, look: Dictionary = P.default_look(), password: String = "", key := PackedByteArray(), address := "127.0.0.1") -> Client:
	var client := Client.new(roads, net.client(address))
	client.open("test", P.PORT, name, look, password, false, key)
	clients.append(client)
	drivers[client] = follow
	return client


func run_for(seconds: float) -> void:
	for i in roundi(seconds / DT):
		net.now += DT
		room.step(DT)
		for client in clients:
			client.poll(DT)
			var driver: Callable = drivers[client]
			if driver.is_valid():
				client.drive(driver.call(client))


## Steers along the course, or straight up the road in free roam. Brakes for corners.
func follow(client: Client) -> Dictionary:
	if client.sim == null:
		return {}
	var course := client.course
	if course == null:
		return {"gas": 0.5, "steer": 0.0}
	var s := course.project(client.sim.pos, 0.0, course.length)
	# On a loop, prefer the part of the lap the server says we are on.
	for entry in client.standings:
		if entry.id == client.id:
			var gate: int = entry.next % course.gates.size()
			s = course.project(client.sim.pos, course.gates[gate - 1] - 60.0 if gate > 0 else 0.0, course.gates[gate])
	var aim := course.at(minf(s + 9.0 + client.sim.speed * 0.13, course.length + 40.0))
	var wanted := (aim - client.sim.pos).angle_to(client.sim.forward())
	var bend := absf(course.forward(s + 4.0).angle_to(course.forward(minf(s + 26.0 + client.sim.speed * 0.36, course.length + 30.0))))
	var top := 175.0 if bend < 0.2 else 58.0
	return {"gas": 1.0 if client.sim.speed < top else 0.0, "brake": 0.8 if client.sim.speed > top + 12.0 else 0.0, "steer": clampf(-wanted * 2.2, -1.0, 1.0)}
