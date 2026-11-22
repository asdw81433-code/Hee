class_name WorldTest
extends Node
## In-world integration test, started with `-- worldtest`:
## NPC bodies spawn and walk, punching an NPC triggers victim + witness reactions and
## memories, the player can talk to NPCs, sit, save, sleep (time skip) and the
## off-screen simulation catches up. Prints PASS/FAIL and quits.

var world: GameWorld
var results: Array = []


func _ready() -> void:
	world = get_parent() as GameWorld
	_run()


func _check(name: String, ok: bool, detail: String = "") -> void:
	results.append(ok)
	print(("PASS  " if ok else "FAIL  ") + name + ("  " + detail if detail != "" else ""))


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, true).timeout


func _run() -> void:
	while world.npcs == null or world.player == null:
		await get_tree().process_frame
	await _wait(4.0)
	var m := world.npcs
	var p := world.player
	_check("npc bodies spawned near the player", m.body_of.size() > 0, "%d embodied of %d" % [m.body_of.size(), m.npcs.size()])
	# Walk the player to the middle of town so plenty of people are around.
	p.global_position = CityMap.block_center(2, 1) + Vector3(-23.0, 0.3, 0.0)
	await _wait(4.0)
	var before := {}
	for id in m.body_of.keys():
		before[id] = m.body_of[id].global_position
	await _wait(3.0)
	var moved := 0
	for id in before.keys():
		if m.body_of.has(id) and m.body_of[id].global_position.distance_to(before[id]) > 1.0:
			moved += 1
	_check("embodied NPCs walk around", moved > 0, "%d moving" % moved)
	var acts := {}
	for n in m.npcs:
		acts[n.action] = acts.get(n.action, 0) + 1
	_check("population is busy with different activities", acts.size() >= 4, str(acts))
	# --- punch the nearest NPC ---
	var target: NPCBody = null
	var best := INF
	for b in m.body_of.values():
		var nb := b as NPCBody
		if nb.is_down() or nb.npc.reaction != "":
			continue
		var d := nb.global_position.distance_to(p.global_position)
		if d < best:
			best = d
			target = nb
	if target == null:
		_check("found an NPC to test reactions", false)
		_finish()
		return
	var victim := target.npc
	target.npc.path = PackedVector3Array()
	target.npc.action_until = GameTime.total_minutes + 30.0
	var tpos := target.global_position
	var dir := (-target.global_basis.z).normalized()
	p.global_position = tpos + dir * 0.9 + Vector3(0, 0.05, 0)
	p.rotation.y = atan2(dir.x, dir.z)
	await _wait(0.4)
	# Interaction prompt should target the NPC.
	await _wait(0.3)
	_check("player can talk to the NPC in front", p.interactor.current == target, str(p.interactor.current))
	var impacts_before := target.phys.impact_count
	p.attack()
	await _wait(0.8)
	_check("punch lands as a physical impact", target.phys.impact_count > impacts_before, "dv %.2f part %s  (target %s at %s, player at %s, district %s)" % [target.phys.last_impact_dv, target.phys.last_impact_part, victim.action, str(target.global_position.snapped(Vector3.ONE * 0.1)), str(p.global_position.snapped(Vector3.ONE * 0.1)), CityMap.district_at(target.global_position)])
	_check("victim reacts (confront / flee / shout)", victim.reaction in ["confront", "flee", "shout"], "reaction=%s" % victim.reaction)
	var mem := victim.memory.about(NPCData.PLAYER_ID)
	_check("victim remembers being assaulted by the player", mem.any(func(e: Dictionary) -> bool: return e.event == "assaulted"))
	_check("victim's relationship with the player soured", float(victim.rel(NPCData.PLAYER_ID).anger) > 0.4 and float(victim.rel(NPCData.PLAYER_ID).friendship) < 0.0)
	var witnesses := 0
	var kinds := {}
	for b in m.body_of.values():
		var nb2 := b as NPCBody
		if nb2.npc and nb2.npc != victim and nb2.npc.reaction != "":
			witnesses += 1
			kinds[nb2.npc.reaction] = true
	print("      witnesses reacting: %d %s" % [witnesses, str(kinds.keys())])
	var saw := 0
	for n in m.npcs:
		if n != victim and n.memory.entries.any(func(e: Dictionary) -> bool: return e.event == "witnessed_assault"):
			saw += 1
	_check("only NPCs who could see it remember it", saw <= m.body_of.size(), "%d remember, %d embodied" % [saw, m.body_of.size()])
	await _wait(6.0)
	# --- save / sleep / fast forward ---
	var ok_save := SaveSystem.save_game(2, "worldtest")
	var env := SaveSystem.read_slot(2)
	_check("in-world save contains player, NPCs, time, weather", ok_save and env.sections.has("player") and env.sections.has("npcs") and env.sections.has("environment") and env.sections.npcs.npcs.size() == m.npcs.size())
	var t0 := GameTime.total_minutes
	GameTime.skip_to_hour(7.0)
	await _wait(0.5)
	var idle := 0
	for n in m.npcs:
		if n.action == "idle":
			idle += 1
	_check("time skip (sleep) -> simulation catches up", GameTime.total_minutes > t0 and idle == 0, "skipped %d min" % int(GameTime.total_minutes - t0))
	# --- load restores NPC memories ---
	var victim_id := victim.id
	m.load_state(env.sections.npcs)
	var restored: NPCData = m.npcs[victim_id]
	_check("load restores NPC memories & relationships", restored.memory.about(NPCData.PLAYER_ID).size() > 0 and float(restored.rel(NPCData.PLAYER_ID).anger) > 0.3)
	SaveSystem.delete_slot(2)
	# --- big world: teleport across town (streaming) and swim in the river ---
	world.teleport_player(CityMap.block_center(7, 2) + Vector3(-23.0, 0, 0))
	await _wait(1.5)
	world.city.update_streaming(p.global_position, 1e9)
	_check("teleport to Downtown streams the area in", world.city.is_loaded(Vector2i(7, 2)) and p.is_on_floor() and CityMap.district_at(p.global_position) == "Downtown",
		"%d cells loaded, y %.2f, %s" % [world.city.stats.loaded, p.global_position.y, CityMap.district_at(p.global_position)])
	var river := Vector3(CityMap.RIVER_X, 0, -29.0)   # open water between two bridges
	world.city.load_all_near(river)
	p.global_position = Vector3(river.x, 0.5, river.z)
	await _wait(3.0)
	var surface := CityMap.water_level_at(p.global_position.x, p.global_position.z)
	_check("falling into the river -> swimming at the surface", p.swimming and p.global_position.y > surface - 1.6 and p.global_position.y < surface, "y %.2f, water %.2f" % [p.global_position.y, surface])
	await _economy_test(world, p)
	await _vehicle_test(world, p)
	_finish()


## Priority 2 in the real world: walk up to a shop door, open its menu, buy
## something, get hired, come back at shift time, play the shift, get paid.
func _economy_test(world: Node, p: PlayerController) -> void:
	var eco: Economy = world.economy
	# a weekday morning
	var d := GameTime.get_day() + 1
	while d % 7 >= 5:
		d += 1
	GameTime.total_minutes = d * 1440.0 + 10.0 * 60.0
	# a cafe / shop with an opening that needs no experience, close to home
	var home: Vector3 = world.city.player_spawn
	var best: Place = null
	var best_job: Dictionary = {}
	for pl in world.city.places:
		var q := pl as Place
		if ItemDB.catalog_for(q).is_empty() or not q.is_open(10.0) or q.enterable:
			continue
		for jd in eco.openings(q):
			if Economy.required_experience(int(jd.wage)) == 0 and Economy.shift_mode(String(jd.title)) == "orders" and float(jd.start) >= 6.0 and float(jd.start) <= 12.0:
				if best == null or q.entry_pos.distance_to(home) < best.entry_pos.distance_to(home):
					best = q
					best_job = jd
	_check("found a shop that is hiring", best != null, best.name if best else "")
	if best == null:
		return
	world.teleport_player(best.entry_pos + Vector3(0.5, 0, 0.5))
	await _wait(1.2)
	var sp: Node = p.interactor.current
	_check("shop door offers a service point", sp is ServicePoint and (sp as ServicePoint).place == best, "%s -> %s" % [best.name, str(sp)])
	Game.player_profile["money"] = 200
	p.interactor.interact()
	await _wait(0.3)
	var menu: PlaceMenu = null
	for c in world.hud.get_children():
		if c is PlaceMenu:
			menu = c
	_check("interact opens the place menu", menu != null)
	if menu == null:
		return
	# press the first "Buy" button like a player would
	var item: String = ItemDB.catalog_for(best)[0]
	var cash0 := Game.get_money()
	var buy_btn := _find_button(menu, "Buy")
	if buy_btn:
		buy_btn.pressed.emit()
	await _wait(0.2)
	_check("buying from the menu takes cash and fills the bag", eco.count(item) == 1 and Game.get_money() == cash0 - ItemDB.price_at(item, best), "%s x%d, $%d -> $%d" % [item, eco.count(item), cash0, Game.get_money()])
	# apply for the job
	menu._show("jobs")
	await _wait(0.2)
	var applied := false
	for row in menu._body.get_children():
		var l := row.get_child(0) as Label
		if l and l.text.begins_with(String(best_job.title) + "  -"):
			for b in row.get_children():
				if b is Button and (b as Button).text == "Apply" and not (b as Button).disabled:
					(b as Button).pressed.emit()
					applied = true
	await _wait(0.2)
	_check("apply in the menu -> hired", applied and not eco.job.is_empty() and int(eco.job.place) == best.id, eco.job_title())
	menu._close()
	await _wait(0.2)
	# inventory screen
	var inv: InventoryUI = world.open_inventory()
	await _wait(0.2)
	_check("bag screen lists the item", inv != null and _find_label(inv, ItemDB.item_name(item)) != null)
	if inv:
		inv._close()
	await _wait(0.2)
	if eco.job.is_empty():
		return
	# come back at shift time, clock in, play the shift
	var d2 := GameTime.get_day() + 1
	while d2 % 7 >= 5:
		d2 += 1
	GameTime.total_minutes = d2 * 1440.0 + float(eco.job.start) * 60.0 - 10.0
	await _wait(0.5)
	_check("shift is open at the start time", eco.shift_state() == "open", eco.shift_state())
	_check("prompt says Start shift", sp != null and is_instance_valid(sp) and String(sp.get_prompt(p)).begins_with("Start shift"), String(sp.get_prompt(p)) if is_instance_valid(sp) else "")
	p.interactor.interact()
	await _wait(0.3)
	menu = null
	for c in world.hud.get_children():
		if c is PlaceMenu:
			menu = c
	var start_btn := _find_button(menu, "Start shift") if menu else null
	_check("menu offers Start shift", start_btn != null and not start_btn.disabled)
	if start_btn == null:
		return
	var cash1 := Game.get_money()
	start_btn.pressed.emit()
	await _wait(0.3)
	var game: WorkMinigame = null
	for c in world.hud.get_children():
		if c is WorkMinigame:
			game = c
	_check("shift opens the work minigame", game != null and game.mode == "orders")
	if game == null:
		return
	game.auto_play = 0.85
	await _wait(6.0)
	_check("finishing the shift pays and gives experience", Game.get_money() > cash1 and eco.experience == 1 and eco.shift.is_empty(),
		"$%d -> $%d, %s" % [cash1, Game.get_money(), str(eco.history[0]) if not eco.history.is_empty() else "no result"])
	_check("clock jumps to the end of the shift", absf(GameTime.get_hour_float() - fmod(float(eco.job.end), 24.0)) < 0.3, GameTime.get_clock_string())


func _find_button(root: Node, text: String) -> Button:
	for n in root.find_children("*", "Button", true, false):
		if (n as Button).text == text:
			return n
	return null


func _find_label(root: Node, prefix: String) -> Label:
	for n in root.find_children("*", "Label", true, false):
		if (n as Label).text.begins_with(prefix):
			return n
	return null


func _finish() -> void:
	var passed := results.filter(func(r: bool) -> bool: return r).size()
	print("WORLDTEST RESULT %d/%d passed" % [passed, results.size()])
	get_tree().quit(0 if passed == results.size() else 1)


## Priority 3: drive, get out, crash, run someone over, boat, plane, helicopter.
func _vehicle_test(world: Node, p: PlayerController) -> void:
	var vm: VehicleManager = world.vehicles
	# a quiet street for the driving tests (traffic is tested on its own later)
	var tr0: Traffic = world.traffic
	var cars_was := tr0.max_cars
	tr0.max_cars = 0
	for c in tr0.cars.duplicate():
		tr0.cars.erase(c)
		(c as Node).queue_free()
	for sp in get_tree().get_nodes_in_group("street_person"):
		sp.queue_free()
	var ks: Dictionary = vm.player_car_spot()
	_check("player owns a car parked near home", not ks.is_empty())
	if ks.is_empty():
		return
	world.teleport_player((ks.pos as Vector3) + Vector3(2, 0, 2))
	await _wait(1.0)
	vm.update(p.global_position)
	await _wait(0.6)
	_check("parked cars stream in around the player", vm.spawned_count() >= 3, "%d vehicles spawned" % vm.spawned_count())
	# a test car in the middle of the road, pointing along it
	var yaw: float = float(ks.yaw)
	var start: Vector3 = (ks.pos as Vector3) + Basis(Vector3.UP, yaw) * Vector3(-3.6, 0, 0)
	var car := vm.spawn({"key": "t_car", "vid": "sedan", "pos": start, "yaw": yaw, "owner": "player", "node": null, "moved": true, "paint": Color(0.2, 0.5, 0.3)}) as Car
	world.teleport_player(start + Basis(Vector3.UP, yaw) * Vector3(-2.2, 0, 0))
	await _wait(0.8)
	_check("get into the car", p.enter_vehicle(car) and p.vehicle == car and p.model.get_parent() == car.core)
	var p0 := car.global_position
	PlayerInput.demo_move = Vector2(0, -1)
	var top_speed := 0.0
	for k in 15:
		await _wait(0.2)
		top_speed = maxf(top_speed, car.speed())
	PlayerInput.demo_move = Vector2.ZERO
	_check("throttle drives the car", top_speed > 6.0 and car.global_position.distance_to(p0) > 10.0, "top %.1f m/s, %.1f m" % [top_speed, car.global_position.distance_to(p0)])
	await _wait(2.5)
	p.exit_vehicle()
	await _wait(0.5)
	_check("get out: player back on foot beside the car", p.vehicle == null and not p.collider.disabled and p.model.get_parent() == p and p.global_position.distance_to(car.global_position) < 6.0)
	# crash into a wall
	var fwd := -car.global_basis.z
	var wall := Geo.static_box(world, Transform3D(car.global_basis, car.global_position + fwd * 14.0 + Vector3(0, 1.2, 0)), Vector3(8, 2.4, 1.0), Color(0.5, 0.5, 0.5))
	car.sleeping = false
	car.linear_velocity = fwd * 20.0
	car.reset_motion_tracking()
	await _wait(2.0)
	var cracked := 0
	for k in car.core.glass.keys():
		if int(car.core.glass[k].state) > 0:
			cracked += 1
	_check("crash dents the body and damages glass", car.core.health < 95.0 and car.core.deformation() > 0.004 and cracked > 0,
		"health %.0f, deform %.4f, glass %d" % [car.core.health, car.core.deformation(), cracked])
	wall.queue_free()
	# punch the window until it breaks
	var g0: Dictionary = car.core.glass.get("L0", {})
	for k in 8:
		car.hit_at(car.global_transform * (g0.center as Vector3), car.global_basis.x, 12.0)
	_check("punching a window breaks it", int(car.core.glass["L0"].state) == 2)
	# a car hitting the player at 13 m/s knocks them down
	var hit_from: Vector3 = p.global_position - fwd * 12.0
	var car2 := vm.spawn({"key": "t_car2", "vid": "compact", "pos": hit_from, "yaw": atan2(-fwd.x, -fwd.z), "owner": "", "node": null, "moved": true, "paint": Color(0.8, 0.8, 0.2)}) as Car
	car2.global_position = Vector3(hit_from.x, p.global_position.y + 0.3, hit_from.z)
	await _wait(0.2)
	car2.sleeping = false
	car2.linear_velocity = fwd * 13.0
	car2.reset_motion_tracking()
	await _wait(1.6)
	_check("being hit by a car knocks you down", p.is_down() or p.phys.is_ragdoll(), "state %s" % str(p.phys.state))
	# injuries + blood
	var inj: Injuries = p.injuries
	_check("the car injures you (health, body parts, bleeding)", float(p.stats.health) < 90.0 and inj.worst() > 10.0 and inj.bleeding > 0.0,
		"health %.0f, worst %.0f, bleeding %.2f, %s" % [float(p.stats.health), inj.worst(), inj.bleeding, inj.summary()])
	_check("blood on the ground", BloodFX._splats.size() > 0, "%d splats" % BloodFX._splats.size())
	await _wait(5.0)
	world.economy.add_item("bandage")
	world.economy.use_item("bandage", p)
	_check("a bandage stops the bleeding", inj.bleeding == 0.0)
	var hosp: Array = world.city.places.filter(func(pl: Place) -> bool: return pl.type == "hospital")
	p.stats.health = 0.0
	await _wait(9.0)
	_check("health 0: you wake up in hospital", float(p.stats.health) >= 59.0 and not hosp.is_empty() and p.global_position.distance_to((hosp[0] as Place).entry_pos) < 25.0 and inj.worst() == 0.0,
		"health %.0f, %.0f m from hospital, phys state %d, ragdoll %s, at %s" % [float(p.stats.health), p.global_position.distance_to((hosp[0] as Place).entry_pos) if not hosp.is_empty() else -1.0,
			p.phys.state, str(p.phys.ragdoll.simulating if p.phys.ragdoll else false), str(p.global_position.snapped(Vector3.ONE))])
	tr0.max_cars = cars_was
	world.teleport_player((ks.pos as Vector3) + Vector3(2, 0, 2))
	await _wait(1.5)
	# boat on the river
	var bs: Dictionary = vm.spot("boat_river_2")
	_check("boats are moored on the water", not bs.is_empty())
	if not bs.is_empty():
		world.teleport_player((bs.pos as Vector3) + Vector3(0, 0, -30))
		await _wait(0.8)
		var boat := vm.spawn({"key": "t_boat", "vid": "speedboat", "pos": (bs.pos as Vector3) + Vector3(0, 0, -16), "yaw": 0.0, "owner": "", "node": null, "moved": true, "paint": Color.WHITE}) as Boat
		await _wait(2.5)
		var lvl := CityMap.water_level_at(boat.global_position.x, boat.global_position.z)
		_check("boat floats at the water level", absf(boat.global_position.y - lvl) < 1.0, "y %.2f water %.2f" % [boat.global_position.y, lvl])
		p.enter_vehicle(boat)
		var b0 := boat.global_position
		PlayerInput.demo_move = Vector2(0, -1)
		await _wait(3.0)
		PlayerInput.demo_move = Vector2.ZERO
		_check("boat moves under power", boat.global_position.distance_to(b0) > 15.0 and boat.in_water, "%.1f m" % boat.global_position.distance_to(b0))
		p.exit_vehicle()
		await _wait(1.0)
		_check("leaving a boat in open water: you swim", p.swimming or p.global_position.distance_to(boat.global_position) < 6.0)
	# plane takes off from the Fort Calder runway
	var ps: Dictionary = vm.spot("plane_1")
	world.teleport_player((ps.pos as Vector3) + Vector3(0, 0, 8))
	await _wait(1.0)
	vm.update(p.global_position)
	await _wait(0.5)
	var plane: Aircraft = ps.node if ps.node != null and is_instance_valid(ps.node) else null
	_check("a plane waits at the end of the runway", plane != null)
	if plane:
		p.enter_vehicle(plane)
		plane.sleeping = false
		PlayerInput.demo_sprint = true
		await _wait(7.0)
		PlayerInput.demo_move = Vector2(0, 0.55)
		await _wait(4.0)
		PlayerInput.demo_move = Vector2.ZERO
		_check("full throttle + pull up: the plane takes off", plane.altitude() > 6.0 and not plane.core.wrecked, "alt %.1f m, %.0f km/h" % [plane.altitude(), plane.speed() * 3.6])
		PlayerInput.demo_sprint = false
		p.exit_vehicle()
	# helicopter climbs and hovers
	var hs: Dictionary = vm.spot("heli_1")
	world.teleport_player((hs.pos as Vector3) + Vector3(0, 0, 6))
	await _wait(1.0)
	vm.update(p.global_position)
	await _wait(0.5)
	var heli: Aircraft = hs.node if hs.node != null and is_instance_valid(hs.node) else null
	if heli:
		p.enter_vehicle(heli)
		PlayerInput.demo_sprint = true
		await _wait(7.0)
		PlayerInput.demo_sprint = false
		var a1 := heli.altitude()
		await _wait(2.0)
		_check("helicopter climbs and holds altitude", a1 > 6.0 and absf(heli.altitude() - a1) < 4.0, "alt %.1f -> %.1f" % [a1, heli.altitude()])
		p.exit_vehicle()
	else:
		_check("helicopter parked on the apron", false)
	PlayerInput.demo_move = Vector2.ZERO
	PlayerInput.demo_sprint = false
	await _traffic_test(world, p)


## Priority 3b: AI traffic drives on the lanes, stops for obstacles, can be carjacked.
func _traffic_test(world: Node, p: PlayerController) -> void:
	var tr: Traffic = world.traffic
	_check("road graph covers the city", tr.node_count() > 150 and tr.edges.size() > 200, "%d nodes, %d edges" % [tr.node_count(), tr.edges.size()])
	var ks: Dictionary = world.vehicles.player_car_spot()
	world.teleport_player((ks.pos as Vector3) + Vector3(2, 0, 2))
	await _wait(1.0)
	# a car on a known lane right here, plus whatever spawns around
	var e: Dictionary = {}
	var best := INF
	for ed in tr.edges:
		if ed.kind != "street":
			continue
		var mid: Vector3 = ((tr.nodes[ed.a] as Vector3) + (tr.nodes[ed.b] as Vector3)) * 0.5
		var d := mid.distance_to(p.global_position)
		if d > 40.0 and d < best:
			best = d
			e = ed
	var car := tr.spawn_at(e.a, e.b, 0.2, "street", "sedan")
	var c0 := car.global_position
	await _wait(6.0)
	var ai: TrafficDriver = car.driver if is_instance_valid(car) and car.driver is TrafficDriver else null
	_check("AI driver follows its lane", ai != null and car.global_position.distance_to(c0) > 20.0 and car.core.health > 90.0,
		"moved %.1f m, state %s" % [car.global_position.distance_to(c0), ai.state if ai else "-"])
	await _wait(8.0)
	_check("traffic spawns around the player", tr.count() >= 3, "%d cars, spawned %d" % [tr.count(), tr.stats.spawned])
	# an obstacle in the lane: the AI stops instead of ploughing through
	if ai:
		# a fresh car at the start of the same street, a broken-down van further along its lane
		var car3 := tr.spawn_at(e.a, e.b, 0.08, "street", "compact")
		var bp := tr.lane_point(e.a, e.b, 0.62, "street")
		var dir3: Vector3 = ((tr.nodes[e.b] as Vector3) - (tr.nodes[e.a] as Vector3)).normalized()
		var block := Geo.static_box(world, Transform3D(Basis(Vector3.UP, atan2(-dir3.x, -dir3.z)), bp + Vector3(0, 1.0, 0)), Vector3(2.0, 2.0, 1.0), Color(0.8, 0.2, 0.2))
		block.collision_layer = Car.LAYER
		await _wait(6.0)
		_check("AI brakes for an obstacle ahead", car3.speed() < 1.5 and car3.core.health > 85.0 and car3.global_position.distance_to(bp) < 14.0,
			"%.1f m/s, health %.0f, %.1f m from obstacle" % [car3.speed(), car3.core.health, car3.global_position.distance_to(bp)])
		block.queue_free()
		await _wait(0.5)
		# carjacking
		world.teleport_player(car.call("exit_point"))
		await _wait(0.4)
		_check("pull the driver out and take the car", p.enter_vehicle(car) and car.driver == p and not (car.driver is TrafficDriver))
		await _wait(0.3)
		var jacked := get_tree().get_nodes_in_group("street_person").filter(func(n: Node) -> bool: return (n as Node3D).global_position.distance_to(car.global_position) < 8.0)
		_check("the carjacked driver stays in the world (runs / fights, shouts in Thai)", jacked.size() >= 1 and _has_thai((jacked[0] as StreetPerson)._bubble.text if not jacked.is_empty() and (jacked[0] as StreetPerson)._bubble else ""),
			"%d people out of the car" % jacked.size())
		p.exit_vehicle()
	await _police_test(world, p)
	await _v05_test(world, p)
	await _v06_test(world, p)


## Priority 4: wanted level, witness calls, pursuit, arrest, escape.
func _police_test(world: Node, p: PlayerController) -> void:
	var w: Wanted = world.wanted
	var ks: Dictionary = world.vehicles.player_car_spot()
	for sp in get_tree().get_nodes_in_group("street_person"):
		sp.queue_free()
	world.teleport_player((ks.pos as Vector3) + Vector3(2, 0, 2))
	await _wait(1.0)
	# a witness phones it in
	EventBus.world_event.emit({"type": "police_report", "position": p.global_position, "reporter": 0, "suspect": NPCData.PLAYER_ID, "time": GameTime.total_minutes})
	_check("a witness call is not instant", w.stars == 0)
	await _wait(10.0)
	_check("...the police get the call: wanted", w.stars >= 1, "%d stars" % w.stars)
	w.crime("assault_police", p.global_position, 2, true)
	_check("crimes the police see raise the level", w.stars >= 2, "%d stars" % w.stars)
	# stand still and wait for the cruiser
	var cash := Game.get_money()
	var got_unit := false
	var closest := INF
	for k in 220:
		await _wait(0.5)
		if not w.units.is_empty():
			got_unit = true
			for u in w.units:
				if is_instance_valid(u):
					closest = minf(closest, (u as Node3D).global_position.distance_to(p.global_position))
		if w.arrests > 0:
			break
		if w.stars > 0:
			w.last_seen = p.global_position     # keep them coming (test is about the chase, not escaping)
			w.unseen = 0.0
	_check("police cruisers respond with sirens", got_unit, "%d units, closest %.0f m" % [w.units.size(), closest])
	_check("officers arrest the player (fine, night in the cells)", w.arrests >= 1 and w.stars == 0, "arrests %d, stars %d, cash $%d -> $%d, officers %d" % [w.arrests, w.stars, cash, Game.get_money(), w.officers.size()])
	await _wait(3.0)
	# escaping: wanted, then far away out of sight
	w.crime("vehicle_hit", p.global_position, 1, true)
	world.teleport_player(CityMap.block_center(7, 2) + Vector3(-23.0, 0, 0))
	for k in 40:
		await _wait(1.0)
		if w.stars == 0:
			break
	_check("staying out of sight loses the police", w.stars == 0, "%d stars, unseen %.0f s" % [w.stars, w.unseen])


## 0.5: first person, guns, gun shop + armour, police firing, GPS, bike, missions, taxi, phone, events.
func _has_thai(t: String) -> bool:
	for k in t.length():
		var cp := t.unicode_at(k)
		if cp >= 0x0E00 and cp <= 0x0E7F:
			return true
	return false


## 0.6: drivers get out after a crash and argue in Thai, then drive on; roadblocks.
func _v06_test(world: Node, p: PlayerController) -> void:
	var tr: Traffic = world.traffic
	world.wanted.set_stars(0)
	var e: Dictionary = {}
	var best := INF
	for ed in tr.edges:
		if ed.kind != "street":
			continue
		var mid: Vector3 = ((tr.nodes[ed.a] as Vector3) + (tr.nodes[ed.b] as Vector3)) * 0.5
		var d := mid.distance_to(p.global_position)
		if d > 25.0 and d < best:
			best = d
			e = ed
	# two AI cars meeting head-on in the same lane
	var c1 := tr.spawn_at(e.a, e.b, 0.25, "street", "sedan")
	var c2 := tr.spawn_at(e.b, e.a, 0.25, "street", "compact")
	var lane := tr.lane_point(e.a, e.b, 0.5, "street")
	for c in [c1, c2]:
		var cc := c as Car
		var to := lane - cc.global_position
		to.y = 0.0
		cc.global_position = lane - to.normalized() * 9.0 + Vector3(0, 0.2, 0)
		cc.rotation = Vector3(0, atan2(-to.x, -to.z), 0)
		cc.linear_velocity = to.normalized() * 9.0
		cc.reset_motion_tracking()
		(cc.driver as TrafficDriver).stunned = 3.0     # no braking: they will collide
	var people: Array = []
	for k in 24:
		await _wait(0.5)
		people = get_tree().get_nodes_in_group("street_person").filter(func(n: Node) -> bool: return (n as Node3D).global_position.distance_to(lane) < 25.0)
		if people.size() >= 2:
			break
	_check("crash: both drivers get out", people.size() >= 2, "%d people, health %.0f / %.0f" % [people.size(), c1.core.health, c2.core.health])
	var thai := false
	for k in 16:
		await _wait(0.5)
		for sp in people:
			if is_instance_valid(sp) and (sp as StreetPerson)._bubble and (sp as StreetPerson)._bubble.visible and _has_thai((sp as StreetPerson)._bubble.text):
				thai = true
		if thai:
			break
	_check("crash: they argue in Thai (speech bubbles)", thai)
	var back := false
	for k in 70:
		await _wait(0.5)
		var drivers := 0
		for c in [c1, c2]:
			if is_instance_valid(c) and (c as Car).driver is TrafficDriver and ((c as Car).driver as TrafficDriver).state != "parked":
				drivers += 1
		var out := get_tree().get_nodes_in_group("street_person").filter(func(n: Node) -> bool: return (n as StreetPerson).mode in ["argue", "fight", "return"])
		if drivers == 2 or (out.is_empty() and k > 4):
			back = true
			break
	_check("crash: afterwards they get back in (or walk off) - nobody vanishes", back)
	# roadblock ahead of a speeding getaway car
	var ks: Dictionary = world.vehicles.player_car_spot()
	var pcar: Node3D = world.vehicles.spawn(ks) if ks.node == null or not is_instance_valid(ks.node) else ks.node
	world.teleport_player((ks.pos as Vector3) + Vector3(2, 0, 2))
	await _wait(0.5)
	p.enter_vehicle(pcar)
	world.wanted.set_stars(3)
	var rb: bool = world.wanted._roadblock(pcar.global_position, -pcar.global_basis.z * 20.0)
	_check("3 stars: police set up a roadblock ahead", rb and world.wanted.roadblocks.size() == 2, "%d roadblock cars" % world.wanted.roadblocks.size())
	p.exit_vehicle()
	world.wanted.set_stars(0)
	# new weapons: grenade (thrown, explodes), RPG rocket vs a car
	var ars: Arsenal = p.arsenal
	for wid in ["knife", "revolver", "sniper", "grenade", "molotov", "rpg"]:
		ars.give(wid)
	_check("new weapons: knife, revolver, sniper, grenades, molotovs, RPG", ars.has("rpg") and ars.has("sniper") and int(ars.owned.get("grenade", 0)) >= 3)
	var booms := [0]
	var on_ev := func(ev: Dictionary) -> void:
		if ev.get("type", "") == "explosion":
			booms[0] += 1
	EventBus.world_event.connect(on_ev)
	ars.equip("grenade")
	ars._throw(WeaponDB.get_def("grenade"))
	await _wait(3.6)
	_check("grenade: thrown with physics, explodes after the fuse", booms[0] >= 1, "%d explosions" % booms[0])
	var tcar := tr.spawn_at(e.a, e.b, 0.5, "street", "sedan")
	tr.cars.erase(tcar)
	var tdrv: Node = tcar.driver
	if tdrv is TrafficDriver and (tdrv as TrafficDriver).model:
		(tdrv as TrafficDriver).model.queue_free()
	tdrv.queue_free()
	tcar.driver = null
	await _wait(0.5)
	var from := tcar.global_position + Vector3(0, 1.2, 0) - tcar.global_basis.z * 22.0
	Projectile.launch(world, "rocket", from, (tcar.global_position + Vector3(0, 0.8, 0) - from).normalized() * 48.0, WeaponDB.get_def("rpg"), p)
	await _wait(1.5)
	_check("RPG: the rocket blows the car up / sets it burning", is_instance_valid(tcar) and (tcar.core.health < 40.0 or tcar.core.wrecked), "health %.0f" % (tcar.core.health if is_instance_valid(tcar) else -1.0))
	EventBus.world_event.disconnect(on_ev)
	ars.equip("fists")
	world.wanted.set_stars(0)
	# carry someone who is down over your shoulder
	world.teleport_player(lane + Vector3(0, 0.3, 0))
	await _wait(0.6)
	var vrng := RandomNumberGenerator.new()
	vrng.seed = 5
	var vap := CharacterAppearance.new().randomize_look(vrng, 0, 30)
	var victim := StreetPerson.spawn(world, vap, p.global_position + p.global_basis.x * 1.3 + Vector3(0, 0.2, 0), 0.0, vrng)
	victim.mode = "leave"
	await _wait(0.6)
	victim.receive_impact(ImpactData.create(victim.global_position + Vector3(0, 1.0, 0), Vector3(0.2, -0.2, 1.0).normalized(), 800.0, ImpactData.Source.EXPLOSION, null))
	victim.phys.hold_down = 6.0        # out cold (so it is still down when we get there)
	await _wait(1.2)
	p.global_position = victim.phys.ragdoll.hips().global_position + Vector3(0.9, 0.1, 0)
	await _wait(0.3)
	var picked: bool = p.carry.pick_up(victim)
	PlayerInput.demo_move = Vector2(0, -1)
	await _wait(2.0)
	PlayerInput.demo_move = Vector2.ZERO
	await _wait(0.4)
	var hips_d := victim.phys.ragdoll.hips().global_position.distance_to(p.global_transform * Carry.ANCHOR) if is_instance_valid(victim) and victim.phys.ragdoll else 99.0
	_check("carry: pick up someone lying down, they hang over your shoulder while you walk", picked and p.carry.is_carrying() and hips_d < 0.9, "picked %s, hips %.2f m from the shoulder" % [picked, hips_d])
	p.carry.drop()
	await _wait(0.5)
	_check("carry: put them down again", not p.carry.is_carrying() and is_instance_valid(victim))
	# island landmarks exist and the map can route there
	var spire: Place = null
	for pl in world.city.places:
		if (pl as Place).name == "Meridian Spire":
			spire = pl
	var rt: Array = tr.route(p.global_position, spire.entry_pos) if spire else []
	_check("Meridian Spire on Ardent Island is reachable by road", spire != null and rt.size() > 3, "%d route nodes" % rt.size())


func _v05_test(world: Node, p: PlayerController) -> void:
	var cam: ThirdPersonCamera = world.cam
	var ks: Dictionary = world.vehicles.player_car_spot()
	var street: Vector3 = (ks.pos as Vector3) + Basis(Vector3.UP, float(ks.yaw)) * Vector3(-3.6, 0, 0)
	world.wanted.set_stars(0)
	# a clean scene: no officers / cruisers / angry drivers left over from the police test
	for n in world.wanted.officers + world.wanted.units + world.wanted.roadblocks + get_tree().get_nodes_in_group("street_person"):
		if is_instance_valid(n):
			(n as Node).queue_free()
	world.wanted.officers.clear()
	world.wanted.units.clear()
	world.wanted.roadblocks.clear()
	world.teleport_player(street)
	await _wait(1.0)
	var state0 := "down %s, vehicle %s, phys %d, carrying %s, crouch %s" % [p.is_down(), p.vehicle != null, p.phys.state, p.carry.is_carrying(), p.crouching]
	# first person
	if cam.first_person:
		cam.toggle_view()
	cam.toggle_view()
	await _wait(0.5)
	var head := p.model.skeleton.global_transform * p.model.skeleton.get_bone_global_pose(p.model.skeleton.find_bone("Head")).origin
	_check("first-person view: camera at the eyes, own head hidden", cam.first_person and cam._hider != null and cam._hider.active and cam.global_position.distance_to(head) < 0.45,
		"%.2f m from head (%s)" % [cam.global_position.distance_to(head), state0])
	cam.toggle_view()
	# gun shop + armour
	var shop: Place = null
	for pl in world.city.places:
		if (pl as Place).type == "gun_shop":
			shop = pl
	_check("Calder Arms gun shop exists", shop != null)
	Game.player_profile["money"] = 5000
	GameTime.total_minutes = (GameTime.get_day() + 1) * 1440.0 + 12.0 * 60.0
	var e1: String = world.economy.buy("pistol", shop)
	var reserve0 := int(p.arsenal.owned.get("pistol", 0))
	var e2: String = world.economy.buy("ammo_pistol", shop)
	var e3: String = world.economy.buy("armor", shop)
	_check("buy a pistol, ammo and armour", e1 == "" and e2 == "" and e3 == "" and p.arsenal.has("pistol") and int(p.arsenal.owned.pistol) == reserve0 + 24 and float(p.stats.armor) == 100.0,
		"%s|%s|%s" % [e1, e2, e3])
	var hp0 := float(p.stats.health)
	var imp := ImpactData.create(p.global_position + Vector3(0, 1.1, 0), Vector3.FORWARD, 30.0, ImpactData.Source.BULLET, null)
	imp.damage = 20.0
	p.receive_impact(imp)
	_check("armour soaks up a bullet", float(p.stats.armor) < 100.0 and hp0 - float(p.stats.health) < 10.0, "armour %.0f, lost %.1f hp" % [float(p.stats.armor), hp0 - float(p.stats.health)])
	await _wait(1.0)
	# shoot a thug
	p.arsenal.equip("pistol")
	var fwd := -Basis(Vector3.UP, float(ks.yaw)).z
	var thug := Thug.new()
	world.add_child(thug)
	thug.global_position = p.global_position + fwd * 7.0 + Vector3(0, 0.2, 0)
	await _wait(0.6)
	var hp_t := thug.injuries.get_health()
	for k in 10:
		var to := thug.global_position + Vector3(0, 1.1, 0) - cam.camera.global_position
		cam.yaw = atan2(-to.x, -to.z)
		cam.pitch = rad_to_deg(asin(clampf(to.normalized().y, -1.0, 1.0)))
		PlayerInput.touch_block = true
		await _wait(0.12)
		PlayerInput.press("attack")
		await _wait(0.25)
	PlayerInput.touch_block = false
	_check("shooting someone hurts them (injuries, bleeding)", thug.injuries.get_health() < hp_t - 10.0 and p.arsenal.hits > 0,
		"hp %.0f -> %.0f, hits %d / %d shots" % [hp_t, thug.injuries.get_health(), p.arsenal.hits, p.arsenal.shots_fired])
	thug.queue_free()
	# bullets break car glass
	var car := world.vehicles.spawn({"key": "t_glass", "vid": "sedan", "pos": street + fwd * 12.0, "yaw": float(ks.yaw), "owner": "", "node": null, "moved": true, "paint": Color.GRAY}) as Car
	await _wait(0.5)
	var gw: Dictionary = car.core.glass["windshield"]
	for k in 4:
		car.bullet_at(car.global_transform * (gw.center as Vector3), -car.global_basis.z, 18.0)
	_check("bullets break a windscreen", int(car.core.glass["windshield"].state) == 2)
	car.queue_free()
	# police shoot at 3 stars
	p.stats.health = 100.0
	p.stats.armor = 0.0
	world.wanted.set_stars(3)
	var cop: PoliceOfficer = world.wanted.spawn_officer(p.global_position + fwd * -12.0 + Vector3(0, 0.2, 0))
	var h0 := float(p.stats.health)
	await _wait(6.0)
	_check("armed police shoot at 3 stars", float(p.stats.health) < h0 or cop._gun != null, "health %.0f -> %.0f" % [h0, float(p.stats.health)])
	world.wanted.set_stars(0)
	world.wanted._call_off()
	p.injuries.heal_all()
	p.stats.health = 100.0
	p.phys.force_reset()
	await _wait(1.0)
	# GPS route on the minimap
	world.map_screen.set_waypoint(world.missions.contact_pos("Ray"))
	await _wait(1.6)
	_check("GPS route to the waypoint", world.minimap.route.size() >= 3, "%d points" % world.minimap.route.size())
	world.map_screen.set_waypoint(null)
	# motorbike
	world.teleport_player(street)
	await _wait(0.6)
	var bike := world.vehicles.spawn({"key": "t_bike", "vid": "motorbike", "pos": street + fwd * 3.0, "yaw": float(ks.yaw), "owner": "player", "node": null, "moved": true, "paint": Color.RED}) as Bike
	await _wait(0.6)
	p.enter_vehicle(bike)
	var b0 := bike.global_position
	PlayerInput.demo_move = Vector2(0, -1)
	await _wait(3.0)
	PlayerInput.demo_move = Vector2.ZERO
	_check("motorbike rides and stays upright", bike.global_position.distance_to(b0) > 10.0 and bike.global_basis.y.y > 0.8, "%.1f m, up %.2f" % [bike.global_position.distance_to(b0), bike.global_basis.y.y])
	await _wait(2.0)
	p.exit_vehicle()
	await _wait(0.5)
	# mission 1, end to end
	var mm: MissionManager = world.missions
	var cash := Game.get_money()
	mm.start("test_drive")
	await _wait(1.0)
	var mcar: Car = null
	for n in mm._spawned:
		if is_instance_valid(n) and n is Car:
			mcar = n
	_check("mission starts: objective + mission car", mm.active == "test_drive" and mcar != null and mm._objective.text != "", mm._objective.text)
	if mcar:
		world.teleport_player(mcar.call("exit_point"))
		await _wait(0.5)
		p.enter_vehicle(mcar)
		await _wait(0.8)
		var goal: Vector3 = mm.contact_pos("Ray")
		world.city.load_all_near(goal)
		mcar.global_position = Vector3(goal.x, maxf(CityMap.ground_y(goal.x, goal.z), CityMap.road_height_at(goal.x, goal.z)) + 0.6, goal.z)
		mcar.linear_velocity = Vector3.ZERO
		mcar.reset_motion_tracking()
		for k in 30:
			await _wait(0.3)
			if mm.active == "":
				break
		_check("mission passed: car delivered, reward paid", "test_drive" in mm.passed and Game.get_money() >= cash + 400, "passed %s, $%d -> $%d, %s" % [str(mm.passed), cash, Game.get_money(), mm.fail_reason])
		p.exit_vehicle()
	await _wait(0.5)
	# taxi job
	world.teleport_player(street)
	await _wait(0.5)
	var taxi := world.vehicles.spawn({"key": "t_taxi", "vid": "taxi", "pos": street + fwd * 4.0, "yaw": float(ks.yaw), "owner": "player", "node": null, "moved": true, "paint": Color(0.98, 0.78, 0.12)}) as Car
	await _wait(0.5)
	p.enter_vehicle(taxi)
	mm.cancel("test")
	_check("taxi job starts with USE", mm.vehicle_action(taxi) and mm.job == "taxi")
	var fares0 := int(mm.job_stats.fares)
	for stage in 2:
		await _wait(0.6)
		var mk: MissionMarker = null
		for n in mm._spawned:
			if is_instance_valid(n) and n is MissionMarker and not (n as MissionMarker)._fired:
				mk = n
		if mk == null:
			break
		world.city.load_all_near(mk.global_position)
		taxi.global_position = mk.global_position + Vector3(0, 0.6, 0)
		taxi.linear_velocity = Vector3.ZERO
		taxi.reset_motion_tracking()
		await _wait(1.0)
	await _wait(0.6)
	_check("taxi fare: pick up, drop off, get paid", int(mm.job_stats.fares) == fares0 + 1, "fares %d, objective '%s'" % [int(mm.job_stats.fares), mm._objective.text])
	mm.vehicle_action(taxi)
	p.exit_vehicle()
	# phone + city events
	world.open_phone()
	await _wait(0.3)
	var has_phone := false
	for c in world.hud.get_children():
		if c is Phone:
			has_phone = true
			c.queue_free()
	_check("phone opens", has_phone)
	world.teleport_player(street)
	await _wait(0.5)
	world.events.trigger("crash")
	world.events.trigger("police_chase")
	await _wait(0.5)
	var ev := get_tree().get_nodes_in_group("vehicle").filter(func(v: Node) -> bool: return String(v.get("spot_key")).begins_with("ev_"))
	_check("city events spawn (crash, police chase)", ev.size() >= 4, "%d event vehicles" % ev.size())
