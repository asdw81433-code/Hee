class_name EventDirector
extends Node
## Random street events near the player every couple of minutes (not during
## missions): police chasing a getaway car, a crash at a junction, a car fire.

var world: Node
var rng := RandomNumberGenerator.new()
var _t: float = 60.0
var _alive: Array = []
var last_event: String = ""


func setup(p_world: Node) -> void:
	world = p_world
	name = "Events"
	rng.randomize()


func _process(delta: float) -> void:
	_t -= delta
	_alive = _alive.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	if _t > 0.0:
		return
	_t = rng.randf_range(70.0, 140.0)
	if world.missions.active != "" or world.missions.job != "" or world.wanted.stars > 0:
		return
	for n in _alive:
		if (n as Node3D).global_position.distance_to(world.player.global_position) > 250.0:
			(n as Node).queue_free()
	trigger(["police_chase", "crash", "car_fire"][rng.randi() % 3])


func trigger(kind: String) -> void:
	last_event = kind
	match kind:
		"police_chase":
			_police_chase()
		"crash":
			_crash()
		"car_fire":
			_car_fire()


func _police_chase() -> void:
	var mm: MissionManager = world.missions
	var at := mm.curb_near(world.player.global_position, 90.0)
	if at.is_empty():
		return
	var crook := world.vehicles.spawn({"key": "ev_crook_%d" % Time.get_ticks_msec(), "vid": "sports", "pos": at.pos, "yaw": at.yaw, "owner": "event", "node": null, "moved": true, "paint": Color(0.1, 0.1, 0.1)}) as Car
	var fd := RouteDriver.new()
	fd.car = crook
	fd.traffic = world.traffic
	fd.mode = "flee"
	fd.top_speed = 22.0
	fd.world = world
	crook.driver = fd
	crook.add_child(fd)
	var behind := {"pos": crook.global_position + crook.global_basis.z * 12.0, "yaw": at.yaw}
	var cop := world.vehicles.spawn({"key": "ev_cop_%d" % Time.get_ticks_msec(), "vid": "police", "pos": behind.pos, "yaw": behind.yaw, "owner": "event", "node": null, "moved": true, "paint": Color(0.12, 0.13, 0.16)}) as Car
	var cd := RouteDriver.new()
	cd.car = cop
	cd.traffic = world.traffic
	cd.mode = "chase"
	cd.target = crook
	cd.top_speed = 24.0
	cd.world = world
	cop.driver = cd
	cop.add_child(cd)
	cop.core.siren = true
	cop.core.lights_on = true
	_alive.append_array([crook, cop])
	_expire([crook, cop], 75.0)


func _crash() -> void:
	var tr: Traffic = world.traffic
	var pp: Vector3 = world.player.global_position
	for attempt in 120:
		var k: Vector2i = tr.nodes.keys()[rng.randi() % tr.nodes.size()]
		var n: Vector3 = tr.nodes[k]
		var d := n.distance_to(pp)
		if d < 40.0 or d > 200.0 or (tr.adj[k] as Array).size() < 3 or k.y == 9999:
			continue
		var a: Dictionary = tr.adj[k][0]
		var b: Dictionary = tr.adj[k][1]
		var cars: Array = []
		for e in [a, b]:
			var from: Vector2i = e.to
			var p := tr.lane_point(from, k, 0.55, e.kind)
			var dir := (n - p).normalized()
			var car := world.vehicles.spawn({"key": "ev_crash_%d_%d" % [Time.get_ticks_msec(), cars.size()], "vid": VehicleDB.random_street_car(rng), "pos": p, "yaw": atan2(-dir.x, -dir.z), "owner": "event", "node": null, "moved": true, "paint": VehicleDB.PAINTS[rng.randi() % 10]}) as Car
			car.sleeping = false
			car.linear_velocity = dir * 13.0
			car.reset_motion_tracking()
			cars.append(car)
		_alive.append_array(cars)
		_expire(cars, 120.0)
		return


func _car_fire() -> void:
	for v in get_tree().get_nodes_in_group("vehicle"):
		var n := v as Node3D
		var d := n.global_position.distance_to(world.player.global_position)
		if d > 30.0 and d < 110.0 and n.get("driver") == null and String(n.get("owner_tag")) == "":
			(n.get("core") as VehicleCore).apply_health_damage(200.0)
			EventBus.world_event.emit({"type": "explosion", "position": n.global_position, "radius": 40.0, "severity": 0.6, "time": GameTime.total_minutes})
			return


func _expire(nodes: Array, secs: float) -> void:
	get_tree().create_timer(secs, false).timeout.connect(func() -> void:
		for n in nodes:
			if is_instance_valid(n) and (n as Node) != world.player.vehicle:
				(n as Node).queue_free())
