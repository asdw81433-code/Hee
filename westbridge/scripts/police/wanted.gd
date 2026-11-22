class_name Wanted
extends Node
## Wanted level (0-5 stars) and the police response (Priority 4).
##  Crimes raise it when the police see them directly or a witness phones them in
##  (police_report from NPC reactions): assault, hitting people with a car,
##  carjacking / car theft, explosions, attacking officers, knocking someone out.
##  Units: police cruisers (1 per star, max 4) chase over the road network; at 4+
##  stars a helicopter follows overhead. Escape: stay out of sight for a while
##  (longer per star). Arrest: officers on foot catch you -> fine, night in a cell.

signal changed(stars: int)

const MAX := 5
var world: Node
var stars: int = 0
var last_seen: Vector3 = Vector3.ZERO
var unseen: float = 0.0
var seen_now: bool = false
var units: Array = []               ## police cars
var officers: Array = []            ## PoliceOfficer bodies
var heli: Aircraft = null
var _cool: Dictionary = {}          ## crime type -> last time (spam guard)
var _timer: float = 0.0
var _pending: Array = []            ## witness calls: {at, stars, pos}
var rng := RandomNumberGenerator.new()
var arrests: int = 0
var _moved: Dictionary = {}         ## unit -> [last position, time it was there]
var roadblocks: Array = []          ## parked cruisers across the road (3+ stars)
var _rb_timer: float = 6.0
var _clock: float = 0.0             ## game time (pauses / slow frames don't break the police)


func setup(p_world: Node) -> void:
	world = p_world
	name = "Wanted"
	add_to_group("savable")
	EventBus.world_event.connect(_on_event)
	rng.randomize()


func save_key() -> String:
	return "wanted"


func save_state() -> Dictionary:
	return {"stars": stars, "arrests": arrests}


func load_state(d: Dictionary) -> void:
	set_stars(int(d.get("stars", 0)))
	arrests = int(d.get("arrests", 0))


func set_stars(n: int) -> void:
	n = clampi(n, 0, MAX)
	if n == stars:
		return
	var up := n > stars
	stars = n
	unseen = 0.0
	changed.emit(stars)
	if up:
		EventBus.toast.emit("WANTED: %s" % "★".repeat(stars))
	elif stars == 0:
		EventBus.toast.emit("You lost the police")
		_call_off()


## A crime by the player. `seen`: the police saw it themselves (instant).
func crime(kind: String, pos: Vector3, level: int, seen: bool) -> void:
	var now := _clock
	if now - float(_cool.get(kind, -100.0)) < 4.0:
		return
	_cool[kind] = now
	var target := clampi(maxi(stars + 1, level), 1, MAX) if stars > 0 else level
	if seen or _police_near(pos, 45.0):
		last_seen = pos
		set_stars(maxi(stars, target))
	else:
		# a witness calls it in a few seconds later
		_pending.append({"at": now + rng.randf_range(4.0, 9.0), "stars": target, "pos": pos})


func _on_event(ev: Dictionary) -> void:
	var inst: Variant = ev.get("instigator")
	var t: String = String(ev.get("type", ""))
	if t == "police_report":
		if int(ev.get("suspect", -2)) == NPCData.PLAYER_ID:
			crime("report", ev.position, 1, false)
		return
	if not (inst is PlayerController):
		return
	var pos: Vector3 = ev.get("position", Vector3.ZERO)
	var victim: Variant = ev.get("victim")
	var on_cop := victim is PoliceOfficer
	match t:
		"assault":
			var lvl := 2 if float(ev.get("severity", 0.5)) >= 1.0 else 1
			if on_cop:
				crime("assault_police", pos, lvl + 1, true)
			elif _police_near(pos, 40.0):
				crime("assault", pos, lvl, true)
		"gunfire":
			if _police_near(pos, 60.0):
				crime("gunfire", pos, 2, true)
		"vehicle_hit":
			crime("vehicle_hit", pos, 2 if on_cop else 1, _police_near(pos, 50.0))
		"carjacking":
			crime("carjacking", pos, 1, _police_near(pos, 50.0) or _any_witness(pos, 20.0))
		"vehicle_theft":
			if _police_near(pos, 35.0) or _any_witness(pos, 12.0):
				crime("theft", pos, 1, _police_near(pos, 35.0))
		"explosion":
			crime("explosion", pos, 2, _police_near(pos, 80.0))


func _any_witness(pos: Vector3, r: float) -> bool:
	if world == null or world.npcs == null:
		return false
	for b in world.npcs.body_of.values():
		if (b as Node3D).global_position.distance_to(pos) < r:
			return true
	return false


func _police_near(pos: Vector3, r: float) -> bool:
	for u in units + officers:
		if is_instance_valid(u) and (u as Node3D).global_position.distance_to(pos) < r:
			return true
	return false


# ------------------------------------------------------------------ response
func _process(delta: float) -> void:
	_clock += delta
	var now := _clock
	for c in _pending.duplicate():
		if now >= float(c.at):
			_pending.erase(c)
			last_seen = c.pos
			set_stars(maxi(stars, int(c.stars)))
	units = units.filter(func(u: Variant) -> bool: return is_instance_valid(u))
	officers = officers.filter(func(o: Variant) -> bool: return is_instance_valid(o))
	if world == null or world.player == null:
		return
	var pp: Vector3 = world.player.global_position
	# do the police see the player?
	seen_now = false
	for u in units + officers:
		var n := u as Node3D
		if n.global_position.distance_to(pp) < 70.0 and _line_of_sight(n.global_position + Vector3(0, 1.5, 0), pp + Vector3(0, 1.2, 0)):
			seen_now = true
			break
	if heli and is_instance_valid(heli) and heli.global_position.distance_to(pp) < 140.0:
		seen_now = true
	if stars > 0:
		if seen_now:
			last_seen = pp
			unseen = 0.0
		else:
			unseen += delta
			if unseen > 12.0 + stars * 6.0:
				set_stars(stars - 1)
	_timer -= delta
	if _timer <= 0.0:
		_timer = 1.0
		_dispatch(pp)


func _line_of_sight(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _dispatch(pp: Vector3) -> void:
	var want := mini(stars, 4)
	# remove extra / lost units when calm
	if stars == 0:
		for u in units.duplicate():
			if (u as Node3D).global_position.distance_to(pp) > 90.0 and (u as Car).driver is PoliceDriver:
				units.erase(u)
				(u as Node).queue_free()
		for o in officers.duplicate():
			if (o as Node3D).global_position.distance_to(pp) > 50.0:
				officers.erase(o)
				(o as Node).queue_free()
	elif units.size() < want and world.get("traffic"):
		_spawn_cruiser(pp, 60.0, 130.0)
	# a cruiser wedged somewhere for 8 s is replaced by a fresh one
	var now := _clock
	for u in units.duplicate():
		var n := u as Node3D
		var rec: Array = _moved.get(n, [n.global_position, now])
		if n.global_position.distance_to(rec[0]) > 3.0:
			_moved[n] = [n.global_position, now]
		elif now - float(rec[1]) > 8.0 and n.global_position.distance_to(pp) > 25.0:
			units.erase(n)
			_moved.erase(n)
			n.queue_free()
		else:
			_moved[n] = rec
	# Roadblocks ahead of a fleeing driver (3+ stars), cleared when it's over.
	roadblocks = roadblocks.filter(func(r: Variant) -> bool: return is_instance_valid(r))
	_rb_timer -= 1.0
	var pv: Node3D = world.player.vehicle
	if stars >= 3 and pv != null and _rb_timer <= 0.0 and roadblocks.size() < 4 and world.get("traffic"):
		_rb_timer = 25.0 if _roadblock(pp, (pv as RigidBody3D).linear_velocity if pv is RigidBody3D else Vector3.ZERO) else 4.0
	for r in roadblocks.duplicate():
		var rn := r as Node3D
		if (stars == 0 or rn.global_position.distance_to(pp) > 260.0) and not Game.in_view(rn.global_position, 200.0):
			roadblocks.erase(rn)
			rn.queue_free()
	if stars >= 4 and (heli == null or not is_instance_valid(heli)):
		_spawn_heli(pp)
	elif stars < 3 and heli and is_instance_valid(heli):
		heli.queue_free()
		heli = null


func _spawn_cruiser(pp: Vector3, dmin: float = 80.0, dmax: float = 160.0) -> Car:
	var tr: Traffic = world.traffic
	for attempt in 40:
		var e: Dictionary = tr.edges[rng.randi() % tr.edges.size()]
		var p := tr.lane_point(e.a, e.b, 0.5, e.kind)
		var d := p.distance_to(pp)
		if d < dmin or d > dmax or not world.city.is_loaded(CityMap.cell_of(p)):
			continue
		var car := tr.spawn_at(e.a, e.b, 0.5, e.kind, "police")
		tr.cars.erase(car)          # not ordinary traffic
		var old: Node = car.driver
		var pd := PoliceDriver.new()
		pd.wanted = self
		pd.car = car
		pd.traffic = tr
		pd.model = (old as TrafficDriver).model
		(old as TrafficDriver).model = null
		if pd.model:
			var cop := CharacterAppearance.new()
			cop.randomize_look(rng, rng.randi() % 2, rng.randi_range(25, 50), "police")
			pd.model.build(cop, 1)
			pd.model.animator.set_state("sit")
		old.queue_free()
		car.driver = pd
		car.owner_tag = "police"
		car.add_child(pd)
		car.core.siren = true
		car.core.lights_on = true
		units.append(car)
		return car
	return null


func _spawn_heli(pp: Vector3) -> void:
	var h := Aircraft.new()
	h.setup("heli", Color(0.12, 0.13, 0.16))
	world.add_child(h)
	h.global_position = pp + Vector3(rng.randf_range(-80, 80), 70.0, rng.randf_range(-80, 80))
	h.core.spin_speed = 1.0
	h.reset_motion_tracking()
	h.driver = self          # flown by the dispatcher
	h.owner_tag = "police"
	heli = h


## Simple chase pilot for the police helicopter: hover 35 m above and behind the player.
func _physics_process(delta: float) -> void:
	if heli == null or not is_instance_valid(heli) or world == null or world.player == null:
		return
	var pp: Vector3 = world.player.global_position
	var to := (pp + Vector3(0, 35.0, 0)) - heli.global_position
	var flat := Vector3(to.x, 0, to.z)
	var local := heli.global_transform.basis.inverse() * flat
	heli.controls.roll = clampf(atan2(local.x, -local.z) * 0.8, -1.0, 1.0)
	heli.controls.pitch = -clampf(flat.length() / 40.0, 0.0, 1.0) if absf(atan2(local.x, -local.z)) < 0.6 else 0.0
	heli.controls.lift = clampf(to.y * 0.15, -1.0, 1.0)


## Two cruisers parked across the road the player is speeding along, officers behind them.
func _roadblock(pp: Vector3, vel: Vector3) -> bool:
	var dir := Vector3(vel.x, 0, vel.z)
	if dir.length() < 6.0:
		return false
	dir = dir.normalized()
	var tr: Traffic = world.traffic
	var best: Dictionary = {}
	var best_score := -INF
	for e: Dictionary in tr.edges:
		if e.kind == "dirt":
			continue
		var mid: Vector3 = ((tr.nodes[e.a] as Vector3) + (tr.nodes[e.b] as Vector3)) * 0.5
		if e.a.y == 9999:
			mid.z = CityMap.HIGHWAY_Z
		var to := mid - pp
		to.y = 0.0
		var d := to.length()
		if d < 90.0 or d > 180.0:
			continue
		var align := to.normalized().dot(dir)
		if align < 0.82 or not world.city.is_loaded(CityMap.cell_of(mid)) or Game.in_view(mid, 85.0):
			continue
		var sc := align - absf(d - 125.0) / 250.0
		if sc > best_score:
			best_score = sc
			best = e
	if best.is_empty():
		return false
	var pa: Vector3 = tr.nodes[best.a]
	var pb: Vector3 = tr.nodes[best.b]
	var rd := (pb - pa)
	rd.y = 0.0
	rd = rd.normalized()
	var side := Vector3(-rd.z, 0, rd.x)
	var center := tr.lane_point(best.a, best.b, 0.5, best.kind) - side * (3.0 if best.kind == "highway" else 2.0)
	var toward_player := (pp - center)
	toward_player.y = 0.0
	toward_player = toward_player.normalized()
	for s in [-1.0, 1.0]:
		var car := tr.spawn_at(best.a, best.b, 0.5, best.kind, "police")
		tr.cars.erase(car)
		var old: Node = car.driver
		if old is TrafficDriver and (old as TrafficDriver).model:
			(old as TrafficDriver).model.queue_free()
		old.queue_free()
		car.driver = null
		var at: Vector3 = center + side * s * (2.6 if best.kind != "highway" else 4.2)
		at.y = maxf(CityMap.ground_y(at.x, at.z), CityMap.road_height_at(at.x, at.z)) + 0.25
		car.global_position = at
		car.rotation = Vector3(0, atan2(-rd.x, -rd.z) + PI * 0.5 * s, 0)
		car.linear_velocity = Vector3.ZERO
		car.reset_motion_tracking()
		car.owner_tag = "police"
		car.core.siren = true
		car.core.lights_on = true
		roadblocks.append(car)
	for s in [-1.0, 1.0]:
		var o_at: Vector3 = center - toward_player * 4.5 + side * s * 1.8
		o_at.y = maxf(CityMap.ground_y(o_at.x, o_at.z), CityMap.road_height_at(o_at.x, o_at.z)) + 0.05
		spawn_officer(o_at)
	EventBus.toast.emit("POLICE ROADBLOCK AHEAD!")
	return true


func spawn_officer(at: Vector3) -> PoliceOfficer:
	var o := PoliceOfficer.new()
	o.wanted = self
	world.add_child(o)
	o.global_position = at
	officers.append(o)
	return o


## Officers got the player: fine, a night in the cells, wanted cleared.
func arrest() -> void:
	if world == null:
		return
	var p: PlayerController = world.player
	if p.vehicle:
		p.exit_vehicle()
	if world.get("hud"):
		world.hud.big_banner("ถูกจับ!", Color(0.35, 0.55, 1.0), "ARRESTED  ·  fine paid, a night in the cells")
	arrests += 1
	var fine := mini(Game.get_money(), 100 * maxi(stars, 1) + 50)
	var hq: Array = world.city.places.filter(func(pl: Place) -> bool: return pl.type == "police")
	var stars_was := stars
	set_stars(0)
	_call_off()
	world.fade_sleep(func() -> void:
		if fine > 0:
			Game.spend_money(fine, "police fine")
		GameTime.skip_to_hour(7.0)
		p.phys.force_reset()
		if not hq.is_empty():
			world.teleport_player((hq[0] as Place).entry_pos + Vector3(0, 0, 3))
		EventBus.toast.emit("Arrested (%d stars). Fined $%d, released in the morning." % [stars_was, fine]))


func _call_off() -> void:
	_pending.clear()
	for u in units:
		if is_instance_valid(u):
			(u as Car).core.siren = false
			var pd: Variant = (u as Car).driver
			if pd is PoliceDriver:
				(pd as PoliceDriver).mode = "leave"
	for o in officers:
		if is_instance_valid(o):
			(o as PoliceOfficer).mode = "leave"
	if heli and is_instance_valid(heli):
		heli.queue_free()
	heli = null
