class_name MissionManager
extends Node
## Story missions, contacts and side jobs (original storyline "Westbridge Hustle").
##  Contacts: Ray (mechanic), Marta (bar owner, Neon Row), Dex (street racer),
##  Detective Hale. Walk into a contact's marker (or call them on the phone) to start.
##  Missions are async step scripts: objective text, markers, waypoint, failure checks
##  (blacked out, arrested, mission vehicle destroyed). Side jobs: taxi fares (in a
##  taxi press USE/E), vigilante (in a police car press USE/E).

signal mission_passed(id: String)
signal mission_failed(id: String, why: String)

const STORY := [
	{"id": "test_drive", "contact": "Ray", "title": "Test Drive", "reward": 400, "needs": []},
	{"id": "debts", "contact": "Marta", "title": "Collections", "reward": 600, "needs": ["test_drive"]},
	{"id": "hot_wheels", "contact": "Ray", "title": "Hot Wheels", "reward": 900, "needs": ["test_drive"]},
	{"id": "night_run", "contact": "Dex", "title": "Night Run", "reward": 750, "needs": ["debts"], "repeat": true},
	{"id": "loose_ends", "contact": "Hale", "title": "Loose Ends", "reward": 1000, "needs": ["hot_wheels", "night_run"]},
]

var world: Node
var passed: Array = []
var active: String = ""
var fail_reason: String = ""
var job: String = ""                    ## "", "taxi", "vigilante"
var job_stats := {"fares": 0, "earned": 0, "takedowns": 0}
var messages: Array = []                ## phone texts [{from, text, time}]
var _token: int = 0
var _spawned: Array = []                ## nodes to clean up
var _starts: Dictionary = {}            ## contact -> MissionMarker
var _ui: CanvasLayer
var _objective: Label
var _banner: Label
var _arrests_at_start: int = 0
var rng := RandomNumberGenerator.new()


func setup(p_world: Node) -> void:
	world = p_world
	name = "Missions"
	add_to_group("savable")
	rng.randomize()
	_ui = CanvasLayer.new()
	_ui.layer = 6
	add_child(_ui)
	_objective = UIKit.label("", 26, Color(1, 1, 1))
	_objective.add_theme_color_override("font_outline_color", Color.BLACK)
	_objective.add_theme_constant_override("outline_size", 8)
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD
	UIKit.anchor(_objective, Control.PRESET_CENTER_BOTTOM, Vector2(-430, -210), Vector2(860, 80))
	_objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_objective)
	_banner = UIKit.label("", 64, Color(1, 0.8, 0.25))
	_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner.add_theme_constant_override("outline_size", 14)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.anchor(_banner, Control.PRESET_CENTER, Vector2(-600, -160), Vector2(1200, 180))
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.modulate.a = 0.0
	_ui.add_child(_banner)
	_refresh_starts.call_deferred()


func save_key() -> String:
	return "missions"


func save_state() -> Dictionary:
	return {"passed": passed.duplicate(), "job_stats": job_stats.duplicate(), "messages": messages.slice(0, 30)}


func load_state(d: Dictionary) -> void:
	passed = (d.get("passed", []) as Array).map(func(x: Variant) -> String: return String(x))
	job_stats = d.get("job_stats", job_stats)
	messages = d.get("messages", [])
	_refresh_starts()


# ------------------------------------------------------------------ places
func place_of(type: String, district: String = "") -> Place:
	for p in world.city.places:
		var pl := p as Place
		if pl.type == type and (district == "" or pl.district == district):
			return pl
	return null


func contact_pos(contact: String) -> Vector3:
	match contact:
		"Ray":
			var g := place_of("garage")
			return g.entry_pos if g else world.city.player_spawn
		"Marta":
			var b := place_of("bar", "Neon Row")
			if b == null:
				b = place_of("bar")
			return b.entry_pos if b else world.city.player_spawn
		"Dex":
			var pk := place_of("parking", "Downtown")
			if pk == null:
				pk = place_of("parking")
			return pk.entry_pos if pk else world.city.player_spawn
		"Hale":
			var hq := place_of("police")
			return hq.entry_pos + Vector3(4, 0, 0) if hq else world.city.player_spawn
	return world.city.player_spawn


## A kerb-side spot (position + yaw along the road) near `pos`.
func curb_near(pos: Vector3, min_d: float = 0.0) -> Dictionary:
	var tr: Traffic = world.traffic
	var best: Dictionary = {}
	var bd := INF
	for e in tr.edges:
		if e.kind == "highway":
			continue
		var p := tr.lane_point(e.a, e.b, 0.5, e.kind)
		var d := p.distance_to(pos)
		if d >= min_d and d < bd:
			bd = d
			var dir: Vector3 = (tr.nodes[e.b] as Vector3) - (tr.nodes[e.a] as Vector3)
			best = {"pos": p, "yaw": atan2(-dir.x, -dir.z), "a": e.a, "b": e.b, "kind": e.kind}
	return best


func available() -> Array:
	var out: Array = []
	for m in STORY:
		var ok := true
		for n in m.needs:
			if not (n in passed):
				ok = false
		if ok and (not (m.id in passed) or m.get("repeat", false)):
			out.append(m)
	return out


func next_for(contact: String) -> Dictionary:
	for m in available():
		if m.contact == contact and not (m.id in passed):
			return m
	for m in available():
		if m.contact == contact:
			return m
	return {}


func _refresh_starts() -> void:
	if world == null or world.city == null:
		return
	for c in ["Ray", "Marta", "Dex", "Hale"]:
		var m := next_for(c)
		var has: bool = _starts.has(c) and is_instance_valid(_starts[c])
		if m.is_empty() or active != "":
			if has:
				(_starts[c] as Node).queue_free()
				_starts.erase(c)
			continue
		if has:
			continue
		var mk := MissionMarker.new()
		mk.world = world
		mk.radius = 1.6
		mk.label = c[0]
		mk.color = Color(1.0, 0.8, 0.2)
		world.add_child(mk)
		var p := contact_pos(c)
		mk.global_position = Vector3(p.x, CityMap.ground_y(p.x, p.z), p.z)
		mk.entered.connect(func() -> void: start(String(next_for(c).get("id", ""))))
		_starts[c] = mk
	_sync_minimap()


func _sync_minimap() -> void:
	if world.minimap == null:
		return
	world.minimap.markers = []
	for c in _starts.keys():
		if is_instance_valid(_starts[c]):
			world.minimap.markers.append({"pos": (_starts[c] as Node3D).global_position, "color": Color(1, 0.8, 0.2)})


# ------------------------------------------------------------------ flow
func start(id: String) -> void:
	if id == "" or active != "" or job != "":
		return
	var def: Dictionary = {}
	for m in STORY:
		if m.id == id:
			def = m
	if def.is_empty():
		return
	active = id
	fail_reason = ""
	_token += 1
	_arrests_at_start = world.wanted.arrests
	_refresh_starts()
	_banner_show(String(def.title).to_upper(), Color(1, 1, 1), 2.2)
	_run(def, _token)


func _run(def: Dictionary, tok: int) -> void:
	var ok: bool = await call("_m_" + String(def.id), tok)
	if tok != _token:
		return
	_cleanup()
	if ok:
		if not (def.id in passed):
			passed.append(def.id)
		Game.add_money(int(def.reward), "mission: %s" % def.title)
		_banner_show("ภารกิจสำเร็จ!\nMISSION PASSED  +$%d" % int(def.reward), Color(1.0, 0.8, 0.25), 4.0)
		mission_passed.emit(def.id)
	else:
		_banner_show("ภารกิจล้มเหลว\nMISSION FAILED: %s" % fail_reason, Color(1.0, 0.35, 0.3), 4.0)
		mission_failed.emit(def.id, fail_reason)
	active = ""
	objective("")
	world.map_screen.set_waypoint(null)
	_refresh_starts()


func cancel(why: String = "Cancelled") -> void:
	if active == "":
		return
	fail_reason = why
	_token += 1
	_cleanup()
	_banner_show("MISSION FAILED\n%s" % why, Color(1.0, 0.35, 0.3), 3.0)
	active = ""
	objective("")
	_refresh_starts()


func _cleanup() -> void:
	for n in _spawned:
		if is_instance_valid(n) and (n as Node) != world.player.vehicle:
			(n as Node).queue_free()
	_spawned.clear()
	if world.minimap:
		world.minimap.markers = []
	_sync_minimap()


func objective(t: String) -> void:
	_objective.text = t


func text(from: String, msg: String) -> void:
	messages.push_front({"from": from, "text": msg, "time": GameTime.get_clock_string()})
	EventBus.toast.emit("%s: %s" % [from, msg])


func _banner_show(t: String, col: Color, secs: float) -> void:
	_banner.text = t
	_banner.add_theme_color_override("font_color", col)
	var tw := create_tween()
	_banner.modulate.a = 0.0
	tw.tween_property(_banner, "modulate:a", 1.0, 0.25)
	tw.tween_interval(secs)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.6)


## Waits until `cond` is true. Fails (returns false) when the player blacks out,
## gets arrested, the mission was cancelled or `bad` returns a reason.
func _until(tok: int, cond: Callable, bad: Callable = Callable(), timeout: float = 0.0) -> bool:
	var t := 0.0
	while true:
		await get_tree().physics_frame
		if tok != _token:
			return false
		if float(world.player.stats.health) <= 0.0:
			fail_reason = "You blacked out"
			return false
		if world.wanted.arrests > _arrests_at_start:
			fail_reason = "You were arrested"
			return false
		if bad.is_valid():
			var why: String = bad.call()
			if why != "":
				fail_reason = why
				return false
		if cond.call():
			return true
		t += get_physics_process_delta_time()
		if timeout > 0.0 and t > timeout:
			fail_reason = "Out of time"
			return false
	return false


func _marker(pos: Vector3, label: String = "", need_vehicle: bool = false, need_stop: bool = false, r: float = 3.0, col: Color = Color(1, 0.8, 0.2)) -> MissionMarker:
	var mk := MissionMarker.new()
	mk.world = world
	mk.radius = r
	mk.label = label
	mk.color = col
	mk.need_vehicle = need_vehicle
	mk.need_stop = need_stop
	world.add_child(mk)
	mk.global_position = Vector3(pos.x, maxf(CityMap.ground_y(pos.x, pos.z), CityMap.road_height_at(pos.x, pos.z)), pos.z)
	_spawned.append(mk)
	world.map_screen.set_waypoint(mk.global_position)
	return mk


func _vehicle(vid: String, at: Dictionary, paint: Color) -> Car:
	var v := world.vehicles.spawn({"key": "mission_%s_%d" % [vid, _token], "vid": vid, "pos": at.pos, "yaw": at.yaw, "owner": "mission", "node": null, "moved": true, "paint": paint}) as Car
	_spawned.append(v)
	return v


func _destroyed(v: Node) -> String:
	if not is_instance_valid(v) or (v.get("core") as VehicleCore).wrecked:
		return "The vehicle was destroyed"
	return ""


# ------------------------------------------------------------------ story
func _m_test_drive(tok: int) -> bool:
	text("Ray", "Heard you need cash. A silver sedan is parked by Central Station. Bring it to my garage - not a scratch.")
	var station := place_of("transit")
	var car := _vehicle("sedan", curb_near(station.entry_pos), Color(0.76, 0.77, 0.8))
	objective("Get in the silver sedan at Central Station")
	world.map_screen.set_waypoint(car.global_position)
	if not await _until(tok, func() -> bool: return world.player.vehicle == car, func() -> String: return _destroyed(car)):
		return false
	objective("Drive it to Ray's Garage. Don't damage it.")
	var mk := _marker(contact_pos("Ray"), "R", true, true)
	if not await _until(tok, func() -> bool: return mk._fired and world.player.vehicle == car, func() -> String: return _destroyed(car)):
		return false
	if car.core.health < 75.0:
		fail_reason = "Ray: \"It's all banged up! The buyer walked.\""
		return false
	text("Ray", "Clean job. Here's your cut. I might have more work for you.")
	return true


func _m_debts(tok: int) -> bool:
	text("Marta", "A guy owes me $600. He's in the park with a friend. Get my money - however you have to.")
	var park := place_of("park", "Old Town")
	if park == null:
		park = place_of("park")
	var spot: Vector3 = park.entry_pos
	objective("Go to the park")
	var mk := _marker(spot, "!", false, false, 6.0)
	if not await _until(tok, func() -> bool: return mk._fired):
		return false
	var thugs: Array = []
	for k in 2:
		var t := Thug.new()
		world.add_child(t)
		t.global_position = spot + Vector3(3.0 + k * 1.5, 0.2, 2.0)
		t.target = world.player
		thugs.append(t)
		_spawned.append(t)
	objective("Deal with the two men")
	if not await _until(tok, func() -> bool: return thugs.all(func(t: Thug) -> bool: return not is_instance_valid(t) or t.down or t.is_down() and t.injuries.unconscious > 0.0)):
		return false
	var pick := _marker(spot + Vector3(4, 0, 2), "$", false, false, 1.5, Color(0.4, 1.0, 0.4))
	objective("Pick up the money")
	if not await _until(tok, func() -> bool: return pick._fired):
		return false
	objective("Bring the money to Marta's bar")
	var bar := _marker(contact_pos("Marta"), "M")
	if not await _until(tok, func() -> bool: return bar._fired):
		return false
	text("Marta", "Hah! I like you. Keep a slice.")
	return true


func _m_hot_wheels(tok: int) -> bool:
	text("Ray", "A client wants a Vexa GT. There's one at the mall car park. The alarm will go off - lose the cops before you bring it.")
	var mall := place_of("mall")
	var car := _vehicle("sports", curb_near(mall.entry_pos), Color(0.85, 0.1, 0.1))
	objective("Steal the red Vexa GT at the mall")
	world.map_screen.set_waypoint(car.global_position)
	if not await _until(tok, func() -> bool: return world.player.vehicle == car, func() -> String: return _destroyed(car)):
		return false
	world.wanted.set_stars(2)
	world.wanted.last_seen = car.global_position
	objective("The alarm went off! Lose the police")
	world.map_screen.set_waypoint(null)
	if not await _until(tok, func() -> bool: return world.wanted.stars == 0, func() -> String: return _destroyed(car)):
		return false
	objective("Bring the Vexa GT to Ray's Garage")
	var mk := _marker(contact_pos("Ray"), "R", true, true)
	if not await _until(tok, func() -> bool: return mk._fired and world.player.vehicle == car, func() -> String: return _destroyed(car)):
		return false
	text("Ray", "Beautiful. My client will be thrilled.")
	return true


func _m_night_run(tok: int) -> bool:
	text("Dex", "So you think you can drive? Beat my crew through the city. Winner takes the pot.")
	var start_spot := curb_near(contact_pos("Dex"))
	objective("Go to the start line")
	var mk := _marker(start_spot.pos, "D", false, false, 4.0)
	if not await _until(tok, func() -> bool: return mk._fired):
		return false
	# the course: a road route ~1 km long through the city
	var tr: Traffic = world.traffic
	var far: Vector3 = start_spot.pos
	var bd := 0.0
	for k in 40:
		var e: Dictionary = tr.edges[rng.randi() % tr.edges.size()]
		var p: Vector3 = tr.nodes[e.a]
		var d := p.distance_to(start_spot.pos)
		if d > bd and d < 700.0 and e.kind != "highway":
			bd = d
			far = p
	var keys := tr.route(start_spot.pos, far)
	var cps: Array = []
	for n in keys.size():
		if n % 2 == 1 or n == keys.size() - 1:
			cps.append(tr.nodes[keys[n]])
	if cps.size() < 3:
		fail_reason = "No course found"
		return false
	# cars on the grid
	var mine := _vehicle("sports", start_spot, Color(0.2, 0.5, 0.95))
	if world.player.vehicle:
		world.player.exit_vehicle()
	world.player.enter_vehicle(mine)
	var rivals: Array = []
	var basis := Basis(Vector3.UP, float(start_spot.yaw))
	for k in 3:
		var at := {"pos": (start_spot.pos as Vector3) + basis * Vector3(-2.6 * ((k % 2) * 2 - 1), 0, 6.0 * (k + 1)), "yaw": start_spot.yaw}
		var rc := _vehicle(["sports", "compact", "sedan"][k], at, VehicleDB.PAINTS[(k * 3) % VehicleDB.PAINTS.size()])
		var rd := RouteDriver.new()
		rd.car = rc
		rd.traffic = tr
		rd.points = cps.duplicate()
		rd.top_speed = [27.0, 23.0, 25.0][k]
		rd.world = world
		rc.driver = rd
		rc.owner_tag = "mission"
		rc.add_child(rd)
		rivals.append(rd)
	objective("3...")
	for n in [2, 1]:
		await get_tree().create_timer(1.0).timeout
		objective("%d..." % n)
	await get_tree().create_timer(1.0).timeout
	objective("GO! Checkpoint 1/%d" % cps.size())
	for k in cps.size():
		var cp := _marker(cps[k], str(k + 1) if k < cps.size() - 1 else "FINISH", true, false, 7.0, Color(1.0, 0.55, 0.1))
		if not await _until(tok, func() -> bool: return cp._fired, func() -> String: return _destroyed(mine), 240.0):
			return false
		cp.queue_free()
		objective("Checkpoint %d/%d" % [mini(k + 2, cps.size()), cps.size()])
	var place := 1
	for rd in rivals:
		if is_instance_valid(rd) and (rd as RouteDriver).index >= cps.size():
			place += 1
	for rd in rivals:
		if is_instance_valid(rd):
			(rd as RouteDriver).finished = true
	if place > 1:
		fail_reason = "You finished %s" % ["", "1st", "2nd", "3rd", "4th"][place]
		return false
	text("Dex", "Not bad... not bad at all. Rematch any time.")
	return true


func _m_loose_ends(tok: int) -> bool:
	text("Hale", "A courier van is carrying evidence that would ruin us both. Stop it before it reaches the highway. I'll keep my boys off you.")
	var pp: Vector3 = world.player.global_position
	var at := curb_near(pp, 110.0)
	var van := _vehicle("van", at, Color(0.92, 0.92, 0.9))
	var fd := RouteDriver.new()
	fd.car = van
	fd.traffic = world.traffic
	fd.mode = "flee"
	fd.top_speed = 21.0
	fd.world = world
	van.driver = fd
	van.add_child(fd)
	objective("Stop the white courier van")
	var still := [0.0]
	if not await _until(tok, func() -> bool:
		if not is_instance_valid(van):
			return true
		if van.speed() < 1.0 and van.global_position.distance_to(world.player.global_position) < 14.0:
			still[0] += get_physics_process_delta_time()
		else:
			still[0] = 0.0
		return van.core.health < 40.0 or still[0] > 3.0, Callable(), 300.0):
		return false
	world.wanted.set_stars(0)
	text("Hale", "Good. As far as anyone knows, this never happened.")
	return true


# ------------------------------------------------------------------ side jobs
## USE / E inside a vehicle: taxi fares in a taxi, vigilante in a police car.
func vehicle_action(v: Node3D) -> bool:
	var vid := String(v.get("vid"))
	if job != "":
		_stop_job("Job ended")
		return true
	if active != "":
		return false
	if vid == "taxi":
		job = "taxi"
		_token += 1
		_taxi(_token)
		return true
	if vid == "police":
		job = "vigilante"
		_token += 1
		_vigilante(_token)
		return true
	return false


func _stop_job(msg: String) -> void:
	job = ""
	_token += 1
	_cleanup()
	objective("")
	world.map_screen.set_waypoint(null)
	EventBus.toast.emit(msg)
	_refresh_starts()


func _random_place(from: Vector3, dmin: float, dmax: float) -> Place:
	for k in 60:
		var p := world.city.places[rng.randi() % world.city.places.size()] as Place
		var d := p.entry_pos.distance_to(from)
		if d > dmin and d < dmax and not (p.type in ["bench", "forest", "field", "beach"]):
			return p
	return null


func _taxi(tok: int) -> void:
	_arrests_at_start = world.wanted.arrests
	var taxi: Node3D = world.player.vehicle
	EventBus.toast.emit("Taxi work: pick up fares (press USE / E again to stop)")
	while tok == _token:
		var pick := _random_place(taxi.global_position, 80.0, 320.0)
		if pick == null:
			break
		objective("Pick up the fare at %s" % pick.name)
		var mk := _marker(curb_near(pick.entry_pos).pos, "", true, true, 4.0, Color(0.4, 0.8, 1.0))
		if not await _until(tok, func() -> bool: return mk._fired, func() -> String: return "" if world.player.vehicle == taxi else "You left the taxi"):
			break
		mk.queue_free()
		# the passenger gets in the back
		var ap := CharacterAppearance.new()
		ap.randomize_look(rng)
		var pm := CharacterModel.new()
		pm.build(ap, 1)
		(taxi.get("core") as Node3D).add_child(pm)
		pm.transform = Transform3D(Basis(Vector3.UP, PI), (taxi.get("core").parts.seat as Vector3) * Vector3(-1, 1, 1) + Vector3(0, -0.46, 0.95))
		pm.animator.set_state("sit")
		_spawned.append(pm)
		var dest := _random_place(taxi.global_position, 200.0, 650.0)
		if dest == null:
			break
		var dist := dest.entry_pos.distance_to(taxi.global_position)
		var limit := dist / 9.0 + 35.0
		var hp0 := float((taxi.get("core") as VehicleCore).health)
		var t0 := Time.get_ticks_msec() / 1000.0
		objective("Take the passenger to %s" % dest.name)
		var mk2 := _marker(curb_near(dest.entry_pos).pos, "", true, true, 4.0, Color(0.4, 0.8, 1.0))
		if not await _until(tok, func() -> bool: return mk2._fired, func() -> String: return "" if world.player.vehicle == taxi else "You left the taxi"):
			break
		mk2.queue_free()
		pm.queue_free()
		var took := Time.get_ticks_msec() / 1000.0 - t0
		var fare := int(6 + dist * 0.045)
		var tip := maxi(0, int((limit - took) * 0.3)) if took < limit else 0
		tip -= int(maxf(0.0, hp0 - float((taxi.get("core") as VehicleCore).health)) * 0.5)
		var pay := maxi(2, fare + maxi(tip, -fare / 2))
		Game.add_money(pay, "taxi fare")
		job_stats.fares = int(job_stats.fares) + 1
		job_stats.earned = int(job_stats.earned) + pay
		EventBus.toast.emit("Fare $%d%s" % [fare, ("  tip $%d" % tip) if tip > 0 else ("  (no tip)" if tip <= 0 else "")])
	if tok == _token:
		_stop_job("Taxi work ended (%s)" % (fail_reason if fail_reason != "" else "done"))


func _vigilante(tok: int) -> void:
	_arrests_at_start = world.wanted.arrests
	var level := 1
	EventBus.toast.emit("Vigilante: stop the suspects (USE / E again to stop)")
	while tok == _token:
		var at := curb_near(world.player.global_position, 120.0)
		var crook := _vehicle(["sedan", "suv", "sports"][mini(level - 1, 2)], at, Color(0.15, 0.15, 0.15))
		var fd := RouteDriver.new()
		fd.car = crook
		fd.traffic = world.traffic
		fd.mode = "flee"
		fd.top_speed = 18.0 + level * 2.0
		fd.world = world
		crook.driver = fd
		crook.add_child(fd)
		objective("Level %d: stop the suspect's car" % level)
		world.map_screen.set_waypoint(crook.global_position)
		var still := [0.0]
		var ok: bool = await _until(tok, func() -> bool:
			if not is_instance_valid(crook):
				return true
			world.map_screen.waypoint = crook.global_position
			if crook.speed() < 1.0 and crook.global_position.distance_to(world.player.global_position) < 14.0:
				still[0] += get_physics_process_delta_time()
			else:
				still[0] = 0.0
			return crook.core.health < 40.0 or still[0] > 3.0, Callable(), 180.0)
		if not ok:
			break
		var reward := 100 * level
		Game.add_money(reward, "vigilante")
		job_stats.takedowns = int(job_stats.takedowns) + 1
		EventBus.toast.emit("Suspect stopped! +$%d" % reward)
		level += 1
	if tok == _token:
		_stop_job("Vigilante ended (%s)" % (fail_reason if fail_reason != "" else "done"))
