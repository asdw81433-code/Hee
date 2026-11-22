class_name Traffic
extends Node
## City traffic (Priority 3b): AI drivers in real physics cars on a lane graph built
## from the map's streets, dirt roads, bridges and Route 9.
##  - right-hand traffic, lane 2 m right of the road centre (3 m on the highway)
##  - random route choice at intersections (no U-turns unless it's a dead end)
##  - traffic-light phases at real crossroads (N-S / E-W, 14 s each)
##  - brake for cars / people ahead (ray), honk when blocked, short stop after a bump
##  - streamed around the player (spawn 70-170 m away, despawn > 230 m or stuck)
##  - a visible driver; the player can pull them out and take the car

const LANE := 2.0
const HW_LANE := 3.0
const PHASE := 14.0

var world: Node
var nodes: Dictionary = {}          ## key (Vector2i, or Vector2i(a, 9999) for highway nodes) -> Vector3
var adj: Dictionary = {}            ## key -> [{to, kind}]
var edges: Array = []               ## [{a, b, kind}]
var cars: Array = []                ## active AI cars
var max_cars: int = 10
var rng := RandomNumberGenerator.new()
var _timer: float = 0.0
var stats := {"spawned": 0, "despawned": 0, "stuck": 0}
var astar := AStar3D.new()
var _ids: Dictionary = {}           ## node key -> astar id
var _keys: Array = []


func setup(p_world: Node) -> void:
	world = p_world
	name = "Traffic"
	rng.seed = 99
	max_cars = [8, 13, 18][clampi(int(Settings.get_value("quality", 1)), 0, 2)]
	_build_graph()


# ------------------------------------------------------------------ lane graph
func _key_pos(k: Vector2i) -> Vector3:
	if k.y == 9999:
		var p := CityMap.intersection(k.x, 0)
		return Vector3(p.x, 0, CityMap.HIGHWAY_Z)
	return CityMap.intersection(k.x, k.y)


func _link(a: Vector2i, b: Vector2i, kind: String) -> void:
	for k in [a, b]:
		if not nodes.has(k):
			nodes[k] = _key_pos(k)
			adj[k] = []
	adj[a].append({"to": b, "kind": kind})
	adj[b].append({"to": a, "kind": kind})
	edges.append({"a": a, "b": b, "kind": kind})


func _build_graph() -> void:
	for a in range(CityMap.GI_MIN, CityMap.GI_MAX + 2):
		for b in range(CityMap.GJ_MIN, CityMap.GJ_MAX + 1):
			var k := CityMap.vedge(a, b)
			if k == "":
				continue
			if k == "crossing":
				# N-S road crossing Route 9: split at the junction
				var h := Vector2i(a, 9999)
				_link(Vector2i(a, b), h, "street")
				_link(h, Vector2i(a, b + 1), "street")
			else:
				_link(Vector2i(a, b), Vector2i(a, b + 1), k)
	for a in range(CityMap.GI_MIN, CityMap.GI_MAX + 1):
		for b in range(CityMap.GJ_MIN, CityMap.GJ_MAX + 2):
			var k2 := CityMap.hedge(a, b)
			if k2 != "":
				_link(Vector2i(a, b), Vector2i(a + 1, b), k2)
	# Route 9 between its junctions
	var js: Array = CityMap.HIGHWAY_JUNCTIONS.duplicate()
	js.sort()
	for n in js.size() - 1:
		_link(Vector2i(js[n], 9999), Vector2i(js[n + 1], 9999), "highway")
	for k in nodes.keys():
		_ids[k] = _keys.size()
		astar.add_point(_keys.size(), nodes[k])
		_keys.append(k)
	for e in edges:
		astar.connect_points(_ids[e.a], _ids[e.b])


func nearest_node(p: Vector3) -> Vector2i:
	return _keys[astar.get_closest_point(Vector3(p.x, 0, p.z))]


## Road route (list of node keys) between two world positions.
func route(from_p: Vector3, to_p: Vector3) -> Array:
	var a := nearest_node(from_p)
	var b := nearest_node(to_p)
	var out: Array = []
	for id in astar.get_id_path(_ids[a], _ids[b]):
		out.append(_keys[id])
	return out


func edge_kind(a: Vector2i, b: Vector2i) -> String:
	for e in adj.get(a, []):
		if e.to == b:
			return e.kind
	return "street"


func node_count() -> int:
	return nodes.size()


## The lane point at fraction t along a -> b (right-hand side of travel).
func lane_point(a: Vector2i, b: Vector2i, t: float, kind: String) -> Vector3:
	var pa: Vector3 = nodes[a]
	var pb: Vector3 = nodes[b]
	var d := (pb - pa)
	d.y = 0.0
	var dn := d.normalized()
	var right := Vector3(-dn.z, 0, dn.x)
	var off := HW_LANE if kind == "highway" else (1.5 if kind == "dirt" else LANE)
	var p := pa + d * t + right * off
	p.y = maxf(CityMap.ground_y(p.x, p.z), CityMap.road_height_at(p.x, p.z))
	return p


func speed_for(kind: String) -> float:
	return {"highway": 24.0, "dirt": 9.0, "bridge": 14.0}.get(kind, 12.0)


## Green for travel along the x axis or along z, alternating; plain corners have no lights.
func is_green(node: Vector2i, moving_along_x: bool) -> bool:
	if (adj.get(node, []) as Array).size() < 3 or node.y == 9999:
		return true
	var t := fmod(Time.get_ticks_msec() / 1000.0 + float(hash(node) % 7), PHASE * 2.0)
	return (t < PHASE) == moving_along_x


# ------------------------------------------------------------------ streaming
func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or world == null or world.player == null:
		return
	_timer = 0.5
	var focus: Vector3 = world.stream_focus.global_position if world.stream_focus else world.player.global_position
	for c in cars.duplicate():
		if not is_instance_valid(c):
			cars.erase(c)
			continue
		var car := c as Car
		var ai: TrafficDriver = car.driver if car.driver is TrafficDriver else null
		var dist := car.global_position.distance_to(focus)
		var far := dist > 230.0
		var stuck := ai != null and ai.stuck_time > 25.0 and ai.state != "parked"
		# cars never vanish in plain sight (unless really far away)
		var seen := Game.in_view(car.global_position, 200.0) and dist < 320.0
		if (far or stuck) and not seen and car.driver != world.player and not car.has_meta("incident"):
			if stuck:
				stats.stuck += 1
			cars.erase(car)
			car.queue_free()
			stats.despawned += 1
	if cars.size() < max_cars:
		_try_spawn(focus)


func _try_spawn(focus: Vector3) -> void:
	for attempt in 8:
		var e: Dictionary = edges[rng.randi() % edges.size()]
		var fwd := rng.randf() < 0.5
		var a: Vector2i = e.a if fwd else e.b
		var b: Vector2i = e.b if fwd else e.a
		var t := rng.randf_range(0.25, 0.65)
		var p := lane_point(a, b, t, e.kind)
		var d := p.distance_to(focus)
		if d < 70.0 or d > 170.0:
			continue
		if not world.city.is_loaded(CityMap.cell_of(p)):
			continue
		var clear := true
		for v in get_tree().get_nodes_in_group("vehicle"):
			if (v as Node3D).global_position.distance_to(p) < 12.0:
				clear = false
				break
		if not clear:
			continue
		spawn_at(a, b, t, e.kind)
		return


func spawn_at(a: Vector2i, b: Vector2i, t: float, kind: String, vid: String = "") -> Car:
	if vid == "":
		vid = VehicleDB.random_street_car(rng) if rng.randf() > 0.06 else "bus"
		if kind == "dirt" and vid in ["bus", "sports"]:
			vid = "pickup"
	var car: Car = Bike.new() if VehicleDB.get_def(vid).get("class", "") == "bike" else Car.new()
	car.setup(vid, VehicleDB.paint_for(vid, rng))
	var p := lane_point(a, b, t, kind)
	var dir: Vector3 = (nodes[b] as Vector3) - (nodes[a] as Vector3)
	world.add_child(car)
	car.global_position = p + Vector3(0, 0.2, 0)
	car.rotation = Vector3(0, atan2(-dir.x, -dir.z), 0)
	car.sleeping = false
	var ai := TrafficDriver.new()
	ai.traffic = self
	ai.car = car
	ai.from = a
	ai.to = b
	ai.kind = kind
	ai.rng.seed = rng.randi()
	car.driver = ai
	car.last_driver = ai
	car.owner_tag = "traffic"
	car.add_child(ai)
	var entry := VehicleEntry.new()
	entry.vehicle = car
	entry.name = "Entry"
	car.add_child(entry)
	car.linear_velocity = -car.global_basis.z * minf(speed_for(kind), 10.0)
	car.reset_motion_tracking()
	cars.append(car)
	stats.spawned += 1
	return car


func count() -> int:
	return cars.size()
