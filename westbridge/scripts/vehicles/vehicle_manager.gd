class_name VehicleManager
extends Node
## Where vehicles live and which ones exist right now.
##  - spots: parked cars along every city street (both kerbs, right-hand traffic),
##    the player's own car near home, service vehicles at their buildings,
##    boats at the marina / river / docks, planes + helicopter at Fort Calder.
##  - streaming: vehicles near the player are instanced; far ones are freed and
##    their last position / damage-free state kept in the spot.
##  Savable ("vehicles"): where you left your own car and the cars you moved.

const SPAWN_R := 135.0
const DESPAWN_R := 200.0
const MAX_ACTIVE := 22

var world: Node
var spots: Array = []                 ## {key, vid, pos, yaw, paint, owner, node, moved}
var _by_key: Dictionary = {}
var _timer: float = 0.0
var rng := RandomNumberGenerator.new()


func setup(p_world: Node) -> void:
	world = p_world
	name = "Vehicles"
	add_to_group("savable")
	rng.seed = 4711
	_street_spots()
	_special_spots()


func save_key() -> String:
	return "vehicles"


func _add(key: String, vid: String, pos: Vector3, yaw: float, owner_tag: String = "", paint: Variant = null) -> Dictionary:
	var s := {"key": key, "vid": vid, "pos": pos, "yaw": yaw, "owner": owner_tag, "node": null, "moved": false,
		"paint": paint if paint != null else VehicleDB.paint_for(vid, rng)}
	spots.append(s)
	_by_key[key] = s
	return s


# ------------------------------------------------------------------ spots
func _street_spots() -> void:
	for a in range(CityMap.GI_MIN, CityMap.GI_MAX + 2):
		for b in range(CityMap.GJ_MIN, CityMap.GJ_MAX + 1):
			if CityMap.vedge(a, b) == "street":
				var p0 := CityMap.intersection(a, b)
				var p1 := CityMap.intersection(a, b + 1)
				_edge_spots("v_%d_%d" % [a, b], p0, p1)
	for a in range(CityMap.GI_MIN, CityMap.GI_MAX + 1):
		for b in range(CityMap.GJ_MIN, CityMap.GJ_MAX + 2):
			if CityMap.hedge(a, b) == "street":
				var q0 := CityMap.intersection(a, b)
				var q1 := CityMap.intersection(a + 1, b)
				_edge_spots("h_%d_%d" % [a, b], q0, q1)


## One kerb-side parking spot per side of a street, sometimes.
func _edge_spots(key: String, p0: Vector3, p1: Vector3) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(key)
	var along := (p1 - p0)
	along.y = 0.0
	var dirn := along.normalized()
	var right := Vector3(-dirn.z, 0, dirn.x)        # right of travel direction p0 -> p1
	for side in [1.0, -1.0]:
		if r.randf() > 0.42:
			continue
		var t := r.randf_range(0.28, 0.72)
		var p: Vector3 = p0 + along * t + right * side * 3.95
		# parked in the direction of traffic on that side
		var face: Vector3 = dirn * side
		var yaw := atan2(-face.x, -face.z)
		var vid := VehicleDB.random_street_car(r)
		_add("%s_%d" % [key, int(side)], vid, p, yaw, "", VehicleDB.PAINTS[r.randi() % VehicleDB.PAINTS.size()])


func _nearest_street_spot(pos: Vector3, free_only: bool = true) -> Dictionary:
	var best: Dictionary = {}
	var bd := INF
	for s in spots:
		if free_only and String(s.owner) != "":
			continue
		if not String(s.key).begins_with("v_") and not String(s.key).begins_with("h_"):
			continue
		var d := (s.pos as Vector3).distance_to(pos)
		if d < bd:
			bd = d
			best = s
	return best


func _special_spots() -> void:
	var city: CityBuilder = world.city
	# the player's own car: the closest kerb to home
	if city.player_home:
		var s := _nearest_street_spot(city.player_home.entry_pos)
		if not s.is_empty():
			s.vid = "sedan"
			s.owner = "player"
			s.paint = Color(0.12, 0.32, 0.62)
		else:
			_add("player_car", "sedan", city.player_home.entry_pos + Vector3(4, 0, 0), 0.0, "player", Color(0.12, 0.32, 0.62))
	# service vehicles parked near their buildings
	var service := {"police_station": "police", "police": "police", "hospital": "ambulance", "transit": "bus", "military": "jeep", "fire_station": "van"}
	var used: Dictionary = {}
	for p in city.places:
		var pl := p as Place
		if service.has(pl.type) and not used.has(pl.type + pl.district):
			var s2 := _nearest_street_spot(pl.entry_pos)
			if s2.is_empty() or (s2.pos as Vector3).distance_to(pl.entry_pos) > 60.0:
				continue
			used[pl.type + pl.district] = true
			s2.vid = service[pl.type]
			s2.owner = "service"
			s2.paint = VehicleDB.paint_for(s2.vid, rng)
	# airfield: a plane at the west end of the runway, a second one and a helicopter on the apron
	var rw := CityMap.cell_center(-7, -5)
	_add("plane_1", "plane", Vector3(rw.x - 12.0, CityMap.ground_y(rw.x - 12.0, rw.z) + 0.05, rw.z), -PI * 0.5)
	var ap := CityMap.cell_center(-5, -5) + Vector3(0, 0, 15.5)
	_add("plane_2", "plane", Vector3(ap.x, CityMap.ground_y(ap.x, ap.z) + 0.05, ap.z), PI, "", Color(0.85, 0.2, 0.15))
	var hp := CityMap.cell_center(-7, -5) + Vector3(6.0, 0, 15.5)
	_add("heli_1", "heli", Vector3(hp.x, CityMap.ground_y(hp.x, hp.z) + 0.05, hp.z), 0.0)
	var jp := CityMap.cell_center(-6, -5) + Vector3(0, 0, 15.5)
	_add("jet_1", "jet", Vector3(jp.x, CityMap.ground_y(jp.x, jp.z) + 0.05, jp.z), PI, "", Color(0.55, 0.58, 0.62))
	# boats: marina, river, harbour
	_boat_near("boat_marina_1", CityMap.cell_center(7, 5), "speedboat")
	_boat_near("boat_marina_2", CityMap.cell_center(7, 5) + Vector3(-14, 0, 6), "fishing")
	_boat_near("boat_marina_3", CityMap.cell_center(6, 5) + Vector3(8, 0, 10), "jetski")
	_boat_near("boat_river_1", Vector3(CityMap.RIVER_X, 0, 25.0), "jetski")
	_boat_near("boat_river_2", Vector3(CityMap.RIVER_X, 0, 70.0), "speedboat")
	_boat_near("boat_docks_1", CityMap.cell_center(-1, 5) + Vector3(0, 0, 20), "fishing")
	# Ardent Island: Harbor Point pier, the east shore, the north tip
	_boat_near("boat_harbor_1", CityMap.cell_center(10, 5) + Vector3(8, 0, 48), "speedboat")
	_boat_near("yacht_1", CityMap.cell_center(8, 5) + Vector3(0, 0, 60), "yacht")
	_boat_near("boat_harbor_2", CityMap.cell_center(12, 5) + Vector3(22, 0, 30), "fishing")
	_boat_near("boat_east_1", Vector3(CityMap.HIGHWAY_X1 + 22.0, 0, -300.0), "jetski")
	_boat_near("boat_north_1", CityMap.cell_center(9, -11) + Vector3(0, 0, -60), "speedboat")


## Finds open water near `around` (deep enough, not under a bridge deck) for a boat.
func _boat_near(key: String, around: Vector3, vid: String) -> void:
	var best := Vector3.INF
	for r in range(0, 60, 4):
		for k in 16:
			var a := k * TAU / 16.0
			var p := around + Vector3(cos(a), 0, sin(a)) * r
			if not CityMap.is_water(p.x, p.z):
				continue
			var lvl := CityMap.water_level_at(p.x, p.z)
			if lvl - CityMap.height_at(p.x, p.z) < 1.4:
				continue
			if _under_bridge(p):
				continue
			var clear := true
			for s in spots:
				if (s.pos as Vector3).distance_to(Vector3(p.x, lvl, p.z)) < 9.0:
					clear = false
			if clear:
				best = Vector3(p.x, lvl, p.z)
				break
		if best != Vector3.INF:
			break
	if best != Vector3.INF:
		_add(key, vid, best + Vector3(0, 0.2, 0), rng.randf() * TAU)


func _under_bridge(p: Vector3) -> bool:
	if absf(p.z - CityMap.HIGHWAY_Z) < 16.0:
		return true
	for b in CityMap.BRIDGE_LINES:
		if absf(p.z - CityMap.intersection(0, b).z) < 10.0:
			return true
	return false


# ------------------------------------------------------------------ streaming
func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or world == null or world.stream_focus == null:
		return
	_timer = 0.5
	update(world.stream_focus.global_position)


func update(focus: Vector3) -> void:
	var active := 0
	for s in spots:
		if s.node != null and is_instance_valid(s.node):
			active += 1
	for s in spots:
		var node: Node3D = s.node if s.node != null and is_instance_valid(s.node) else null
		var d := Vector2(focus.x - s.pos.x, focus.z - s.pos.z).length()
		if node:
			var nd := Vector2(focus.x - node.global_position.x, focus.z - node.global_position.z).length()
			if nd > DESPAWN_R and node.get("driver") == null:
				_store(s, node)
				node.queue_free()
				s.node = null
				active -= 1
		elif d < SPAWN_R and active < MAX_ACTIVE and _ground_ready(s.pos):
			spawn(s)
			active += 1


func _ground_ready(p: Vector3) -> bool:
	var c := CityMap.cell_of(p)
	return not world.city.cells.has(c) or world.city.is_loaded(c)


func _store(s: Dictionary, node: Node3D) -> void:
	var core: VehicleCore = node.get("core")
	if core and core.wrecked:
		return            # wrecks are towed away: the spot gets a fresh vehicle
	if node.global_position.distance_to(s.pos) > 2.0:
		s.moved = true
	s.pos = node.global_position
	s.yaw = node.rotation.y


func spawn(s: Dictionary) -> Node3D:
	var vid: String = s.vid
	var node: Node3D
	match VehicleDB.category(vid):
		"water":
			var bt := Boat.new()
			bt.setup(vid, s.paint)
			node = bt
		"air":
			var ac := Aircraft.new()
			ac.setup(vid, s.paint)
			node = ac
		_:
			var car: Car = Bike.new() if VehicleDB.get_def(vid).get("class", "") == "bike" else Car.new()
			car.setup(vid, s.paint)
			node = car
	node.set("owner_tag", s.owner)
	node.set("spot_key", s.key)
	var p: Vector3 = s.pos
	if VehicleDB.category(vid) == "land":
		# never below the road / ground (moved cars may sit higher, e.g. on a bridge)
		p.y = maxf(p.y if s.moved else -INF, maxf(CityMap.ground_y(p.x, p.z), CityMap.road_height_at(p.x, p.z)) + 0.15)
	world.add_child(node)
	node.global_position = p
	node.rotation = Vector3(0, s.yaw, 0)
	if node is RigidBody3D:
		(node as RigidBody3D).sleeping = VehicleDB.category(vid) != "water"
	var entry := VehicleEntry.new()
	entry.vehicle = node
	entry.name = "Entry"
	node.add_child(entry)
	s.node = node
	return node


## Vehicle the player could get into from `pos`.
func nearest_enterable(pos: Vector3, radius: float = 4.2) -> Node3D:
	var best: Node3D = null
	var bd := radius
	for v in get_tree().get_nodes_in_group("vehicle"):
		var n := v as Node3D
		if n == null or (n.get("driver") != null and not (n.get("driver") is TrafficDriver)) or not n.call("is_usable"):
			continue
		var d := n.global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = n
	return best


func spawned_count() -> int:
	var n := 0
	for s in spots:
		if s.node != null and is_instance_valid(s.node):
			n += 1
	return n


func spot(key: String) -> Dictionary:
	return _by_key.get(key, {})


func player_car_spot() -> Dictionary:
	for s in spots:
		if String(s.owner) == "player":
			return s
	return {}


# ------------------------------------------------------------------ save
func save_state() -> Dictionary:
	var moved: Array = []
	for s in spots:
		var node: Node3D = s.node if s.node != null and is_instance_valid(s.node) else null
		if node:
			_store(s, node)
		if s.moved or String(s.owner) == "player":
			var p: Vector3 = s.pos
			moved.append({"key": s.key, "pos": [p.x, p.y, p.z], "yaw": s.yaw})
	return {"moved": moved}


func load_state(d: Dictionary) -> void:
	for m in d.get("moved", []):
		var s: Dictionary = _by_key.get(String(m.key), {})
		if s.is_empty():
			continue
		var node: Node3D = s.node if s.node != null and is_instance_valid(s.node) else null
		if node and node.get("driver") == null:
			node.queue_free()
			s.node = null
		var p: Array = m.pos
		s.pos = Vector3(p[0], p[1], p[2])
		s.yaw = float(m.yaw)
		s.moved = true
