class_name GameWorld
extends Node3D
## Root of the playable world: builds the city, spawns the player, camera, HUD,
## environment and the NPC population, and wires them together.

var city: CityBuilder
var environment: EnvironmentController
var player: PlayerController
var cam: ThirdPersonCamera
var hud: HUD
var npcs: NPCManager
var _fade: ColorRect
var _loading: CanvasLayer
var map_screen: MapScreen
var economy: Economy
var vehicles: VehicleManager
var traffic: Traffic
var wanted: Wanted
var minimap: Minimap
var radio: Radio
var missions: MissionManager
var events: EventDirector
## Point the world streams around (the player; an aerial test camera's target).
var stream_focus: Node3D
var _stream_timer: float = 0.0


func _ready() -> void:
	add_to_group("game_world")
	_show_loading()
	# Let the loading screen render before the (synchronous) city build.
	await get_tree().process_frame
	await get_tree().process_frame
	_build()


func _show_loading() -> void:
	_loading = CanvasLayer.new()
	_loading.layer = 50
	add_child(_loading)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.1, 0.13)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading.add_child(bg)
	var l := UIKit.label("Loading Westbridge...", 40, UIKit.ACCENT)
	UIKit.anchor(l, Control.PRESET_CENTER, Vector2(-220, -30), Vector2(440, 60))
	_loading.add_child(l)


func _build() -> void:
	var t0 := Time.get_ticks_msec()
	environment = EnvironmentController.new()
	environment.name = "Environment"
	add_child(environment)
	economy = Economy.new()
	economy.name = "Economy"
	economy.world = self
	add_child(economy)
	city = CityBuilder.new()
	city.game_world = self
	city.build(self, 1984)
	city.load_all_near(city.player_spawn)
	environment.lamp_positions = city.lamp_positions
	environment.interior_positions = city.interior_light_positions
	player = PlayerController.new()
	player.name = "Player"
	add_child(player)
	player.global_position = city.player_spawn
	player.rotation.y = PI * 0.5
	stream_focus = player
	cam = ThirdPersonCamera.new()
	cam.name = "Camera"
	add_child(cam)
	cam.set_target(player)
	player.camera_rig = cam
	environment.camera_ref = cam.camera
	vehicles = VehicleManager.new()
	add_child(vehicles)
	vehicles.setup(self)
	vehicles.update(player.global_position)
	traffic = Traffic.new()
	add_child(traffic)
	traffic.setup(self)
	wanted = Wanted.new()
	add_child(wanted)
	wanted.setup(self)
	radio = Radio.new()
	add_child(radio)
	radio.setup(self)
	missions = MissionManager.new()
	add_child(missions)
	missions.setup(self)
	events = EventDirector.new()
	add_child(events)
	events.setup(self)
	npcs = NPCManager.new()
	npcs.name = "NPCs"
	add_child(npcs)
	npcs.setup(self, city)
	hud = HUD.new()
	hud.name = "HUD"
	add_child(hud)
	hud.player = player
	hud.extra_info = func() -> String:
		var s := "%s · %s" % [CityMap.district_at(player.global_position), environment.weather.capitalize().replace("_", " ")]
		s += _job_line()
		s += _vehicle_line()
		var inj := player.injuries.summary() if player.injuries else ""
		if inj != "":
			s += "\n" + inj
		if map_screen and map_screen.waypoint != null:
			var to: Vector3 = (map_screen.waypoint as Vector3) - player.global_position
			if Vector2(to.x, to.z).length() < 6.0:
				map_screen.set_waypoint(null)
				EventBus.toast.emit("Waypoint reached")
			else:
				var ang := fposmod(rad_to_deg(atan2(to.x, -to.z)), 360.0)
				var dirs := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
				s += "\n> %dm %s" % [int(Vector2(to.x, to.z).length()), dirs[int(round(ang / 45.0)) % 8]]
		return s
	map_screen = MapScreen.new()
	map_screen.name = "MapScreen"
	map_screen.world = self
	hud.add_map_button(map_screen)
	hud.add_bag_button(func() -> void: open_inventory())
	var mm := Minimap.new()
	mm.name = "Minimap"
	mm.world = self
	hud.root.add_child(mm)
	minimap = mm
	hud.root.add_child(map_screen)     # added last: covers the HUD while open
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.root.add_child(_fade)
	for a in OS.get_cmdline_user_args():
		# Testing aid: aerial=x,y,z,tx,ty,tz places a fixed camera.
		if a.begins_with("aerial="):
			var v := a.substr(7).split_floats(",")
			var ac := Camera3D.new()
			ac.far = 1500.0
			add_child(ac)
			ac.look_at_from_position(Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]))
			ac.current = true
			# Stream around the camera itself (like the player), far areas use the skyline LOD.
			var focus := Node3D.new()
			add_child(focus)
			focus.global_position = Vector3(v[0], 0.0, v[2]).lerp(Vector3(v[3], 0.0, v[5]), 0.35)
			stream_focus = focus
			city.load_all_near(focus.global_position)
			environment.camera_ref = ac
		elif a.begins_with("hour="):
			GameTime.total_minutes = GameTime.get_day() * 1440.0 + float(a.substr(5)) * 60.0
			environment.set_weather(environment.weather, true)
		elif a == "demo_talk":
			get_tree().create_timer(5.0, true, true).timeout.connect(func() -> void:
				var near: NPCBody = null
				for b in npcs.body_of.values():
					if near == null or (b as NPCBody).global_position.distance_to(player.global_position) < near.global_position.distance_to(player.global_position):
						near = b
				if near:
					player.global_position = near.global_position + (-near.global_basis.z) * 1.6
					player.rotation.y = near.rotation.y + PI
					near.interact(player)
					if "inspect" in OS.get_cmdline_user_args():
						get_tree().create_timer(1.0, true, true).timeout.connect(func() -> void:
							for c in hud.get_children():
								if c is NPCDialog:
									(c as NPCDialog)._inspect()))
		elif a.begins_with("weather="):
			environment.set_weather(a.substr(8), true)
		elif a.begins_with("spawn="):
			var sv := a.substr(6).split_floats(",")
			var sp := CityMap.block_center(int(sv[0]), int(sv[1])) + Vector3(sv[2], 0.0, sv[3])
			city.load_all_near(sp)
			sp.y = maxf(CityMap.ground_y(sp.x, sp.z), CityMap.road_height_at(sp.x, sp.z)) + 0.4
			player.global_position = sp
			player.rotation.y = deg_to_rad(sv[4]) if sv.size() > 4 else 0.0
			cam.set_target(player)
		elif a == "perf":
			var timer := Timer.new()
			timer.wait_time = 2.0
			timer.autostart = true
			add_child(timer)
			timer.timeout.connect(func() -> void:
				print("PERF fps %d | process %.2f ms | physics %.2f ms | draw calls %d | primitives %d | objects %d | npc bodies %d | npc ticks/s %d" % [
					Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
					Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
					Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
					Performance.get_monitor(Performance.OBJECT_COUNT), npcs.stats.embodied, npcs.stats.ticks_per_sec]))
	if "fp" in OS.get_cmdline_user_args():
		cam.first_person = true
		cam._update_hider()
	_economy_demos()
	_vehicle_demos()
	_action_demos()
	if "openmap" in OS.get_cmdline_user_args():
		map_screen.set_waypoint(city.places.filter(func(pl: Place) -> bool: return pl.type == "hospital")[0].entry_pos)
		map_screen.open()
	if "overview" in OS.get_cmdline_user_args():
		cam.pitch = -28.0
		cam.spring.spring_length = 26.0
		cam.yaw = deg_to_rad(-60.0)
	print("World built in %d ms: %d places, %d nav nodes, %d NPCs" % [Time.get_ticks_msec() - t0, city.places.size(), city.graph.node_count(), npcs.npcs.size()])
	Game.on_world_ready(self)
	_loading.queue_free()
	if "worldtest" in OS.get_cmdline_user_args():
		add_child(WorldTest.new())


func _process(delta: float) -> void:
	if hud and wanted:
		hud.set_wanted(wanted.stars, wanted.seen_now)
	if hud and player and player.arsenal:
		var ar := player.arsenal
		var armed := ar.current != "fists" and player.vehicle == null
		var cross := armed and ar.is_gun() and (ar.aiming or cam.first_person)
		var spread := 6.0 + float(ar.def().get("spread", 1.0)) * (2.0 if ar.aiming else 5.0) + player.ground_speed * 2.0
		hud.set_weapon(ar.ammo_text() if armed else "", cross, Time.get_ticks_msec() / 1000.0 - ar.last_hit_time < 0.15, spread)
	if city == null or stream_focus == null or not is_instance_valid(stream_focus):
		return
	_stream_timer -= delta
	if _stream_timer <= 0.0:
		_stream_timer = 0.1
		city.update_streaming(stream_focus.global_position)


## Teleport helper (map screen, tests): loads the destination first.
func teleport_player(pos: Vector3) -> void:
	if player.phys.state != HumanoidPhysics.State.NORMAL:
		player.phys.force_reset()      # a ragdoll would drag the body back to where it lies
	city.load_all_near(pos)
	player.global_position = Vector3(pos.x, maxf(CityMap.ground_y(pos.x, pos.z), CityMap.road_height_at(pos.x, pos.z)) + 0.4, pos.z)
	player.velocity = Vector3.ZERO


func player_home() -> Place:
	return city.player_home


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map") and map_screen:
		map_screen.toggle()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("phone"):
		open_phone()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("inventory") and PlayerInput.enabled:
		open_inventory()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("quicksave"):
		SaveSystem.save_game(0, "Quick save")
	elif event.is_action_pressed("quickload"):
		Game.continue_game(0)


## Fades to black, runs `during` (time skip), fades back.
func fade_sleep(during: Callable) -> void:
	PlayerInput.enabled = false
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.8)
	tw.tween_callback(during)
	tw.tween_interval(0.6)
	tw.tween_property(_fade, "color:a", 0.0, 0.8)
	tw.tween_callback(func() -> void: PlayerInput.enabled = true)


func open_wardrobe() -> void:
	var w := CharacterCreator.new()
	w.wardrobe_mode = true
	w.edit_appearance = player.appearance.duplicate()
	hud.add_child(w)
	get_tree().paused = true
	w.finished.connect(func(ap: CharacterAppearance) -> void:
		get_tree().paused = false
		if ap:
			player.rebuild_appearance(ap)
			Game.player_profile["appearance"] = ap.to_dict()
			EventBus.toast.emit("Outfit changed"))


# ------------------------------------------------------------------ economy (Priority 2)
## Shop / jobs / bank / hotel menu of a place (opened by its ServicePoint).
func open_place_menu(p: Place) -> PlaceMenu:
	var m := PlaceMenu.new()
	m.world = self
	m.place = p
	m.eco = economy
	hud.add_child(m)
	return m


func open_inventory() -> InventoryUI:
	for c in hud.get_children():
		if c is InventoryUI or c is PlaceMenu or c is WorkMinigame or c is NPCDialog:
			return null
	var inv := InventoryUI.new()
	inv.world = self
	inv.eco = economy
	hud.add_child(inv)
	return inv


## Called when a shift starts: the work itself (a playable minigame) or a delivery run.
func begin_work(p: Place) -> WorkMinigame:
	if economy.shift.is_empty():
		return null
	if String(economy.shift.mode) == "delivery":
		EventBus.toast.emit("Courier run: deliver %d parcels before %s" % [(economy.shift.targets as Array).size(), _clock_at(float(economy.shift.deadline))])
		return null
	var g := WorkMinigame.new()
	g.mode = String(economy.shift.mode)
	g.place = p
	g.job_title = economy.job_title()
	g.done.connect(func(perf: float, tips: int) -> void:
		fade_sleep(func() -> void: economy.finish_shift(perf, tips)))
	hud.add_child(g)
	return g


## Testing aids for screenshots: demo_shop=<place type>, demo_work=<orders|timing|typing>,
## demo_bag, demo_courier. Each stands the player at a real place and opens the real UI.
func _economy_demos() -> void:
	var args: Array = Array(OS.get_cmdline_user_args())
	var want_type := ""
	for a in args:
		if a.begins_with("demo_shop="):
			want_type = a.substr(10)
	var demo := want_type != "" or "demo_bag" in args or "demo_courier" in args or args.any(func(a: String) -> bool: return a.begins_with("demo_work="))
	if not demo:
		return
	Game.add_money(340 - Game.get_money(), "demo")
	var pick: Place = null
	for pl in city.places:
		var q := pl as Place
		var ok := q.type == want_type if want_type != "" else (q.name == "Westbridge Central Station" if "demo_courier" in args else q.type == "cafe")
		if ok and not q.enterable and (pick == null or q.entry_pos.distance_to(city.player_spawn) < pick.entry_pos.distance_to(city.player_spawn)):
			pick = q
	if pick == null:
		return
	# Stand in front of the door, facing it, camera over the shoulder.
	var away := Vector3(pick.entry_pos.x - pick.inside_pos.x, 0, pick.entry_pos.z - pick.inside_pos.z)
	if away.length() < 0.5:
		var links := city.graph.astar.get_point_connections(pick.entry_node)
		var nn: Vector3 = city.graph.pos(links[0]) if links.size() > 0 else pick.entry_pos + Vector3(0, 0, 3)
		away = Vector3(nn.x - pick.entry_pos.x, 0, nn.z - pick.entry_pos.z)
	away = away.normalized() if away.length() > 0.01 else Vector3.BACK
	teleport_player(pick.entry_pos + away * 2.2)
	player.rotation.y = atan2(away.x, away.z) + PI
	cam.yaw = player.rotation.y + PI
	cam.set_target(player)
	for k in ["coffee", "sandwich", "apple", "flowers", "lottery", "bandage"]:
		economy.add_item(k, 1 + int(k == "apple") * 3)
	get_tree().create_timer(4.0, true, true).timeout.connect(func() -> void:
		if "demo_bag" in args:
			economy.experience = 3
			economy.apply(pick, pick.jobs[0])
			open_inventory()
			return
		if "demo_courier" in args:
			economy.experience = 10
			var cj: Array = pick.jobs.filter(func(j: Dictionary) -> bool: return Economy.shift_mode(String(j.title)) == "delivery")
			economy.apply(pick, cj[0])
			GameTime.total_minutes = (GameTime.get_day() + (7 - GameTime.get_weekday()) % 7) * 1440.0 + float(cj[0].start) * 60.0
			economy.start_shift(pick)
			begin_work(pick)
			return
		for a in args:
			if a.begins_with("demo_work="):
				economy.experience = 12
				economy.apply(pick, pick.jobs[0])
				economy.job.mode = a.substr(10)
				GameTime.total_minutes = (GameTime.get_day() + (7 - GameTime.get_weekday()) % 7) * 1440.0 + float(pick.jobs[0].start) * 60.0
				economy.start_shift(pick)
				var g := begin_work(pick)
				if g and a.substr(10) == "orders":
					g.get_tree().create_timer(0.5, true, true).timeout.connect(func() -> void:
						var btns := g.find_children("*", "Button", true, false)
						if btns.size() > 2:
							(btns[1] as Button).pressed.emit())
				return
		open_place_menu(pick))


func _clock_at(total_min: float) -> String:
	var m := int(total_min) % 1440
	return "%02d:%02d" % [m / 60, m % 60]


## Short job reminder for the HUD info line.
func _job_line() -> String:
	if economy == null or economy.job.is_empty():
		return ""
	var j := economy.job
	if not economy.shift.is_empty():
		if String(economy.shift.mode) == "delivery":
			return "\nCourier run %d/%d · due %s" % [int(economy.shift.done), (economy.shift.targets as Array).size(), _clock_at(float(economy.shift.deadline))]
		return "\nAt work"
	match economy.shift_state():
		"open":
			return "\nWORK NOW: %s at %s" % [economy.job_title(), j.place_name]
		"off":
			return "\nWork %02d:00 · %s" % [int(j.start), j.place_name]
	return ""


# ------------------------------------------------------------------ vehicles (Priority 3)
func _vehicle_line() -> String:
	if player == null or player.vehicle == null:
		return ""
	var v := player.vehicle
	var d: Dictionary = v.get("def")
	var core: VehicleCore = v.get("core")
	var s := "\n%s · %d km/h · condition %d%%" % [d.get("name", ""), int(float(v.call("speed")) * 3.6), int(core.health)]
	if v is Aircraft:
		s += " · alt %dm%s" % [int((v as Aircraft).altitude()), "" if (v as Aircraft).is_heli else " · throttle %d%%" % int((v as Aircraft).throttle * 100.0)]
	return s


## Testing aids: demo_vehicles (showroom line-up), demo_drive=<id>, demo_crash=<id>.
func _vehicle_demos() -> void:
	var args: Array = Array(OS.get_cmdline_user_args())
	for a in args:
		if a == "demo_vehicles":
			# every vehicle type parked in a row on the airfield apron, camera above
			var base := CityMap.cell_center(-6, -5) + Vector3(-20, 0, -4)
			city.load_all_near(base)
			var ids: Array = ["compact", "sedan", "taxi", "suv", "pickup", "van", "sports", "police", "ambulance", "jeep"]
			var x := 0.0
			for id in ids:
				var spot := {"key": "demo_" + id, "vid": id, "pos": base + Vector3(x, 0, 0), "yaw": 0.0, "owner": "", "node": null, "moved": false,
					"paint": VehicleDB.paint_for(id, vehicles.rng)}
				vehicles.spawn(spot)
				x += float(VehicleDB.get_def(id).wid) + 1.6
			var bus := {"key": "demo_bus", "vid": "bus", "pos": base + Vector3(x + 2.0, 0, 3.0), "yaw": 0.0, "owner": "", "node": null, "moved": false, "paint": Color(0.15, 0.45, 0.75)}
			vehicles.spawn(bus)
			player.global_position = base + Vector3(-4, 0.2, 9)
			var cam3 := Camera3D.new()
			cam3.far = 900.0
			add_child(cam3)
			var mid := base + Vector3(x * 0.5, 0.8, 0)
			cam3.look_at_from_position(mid + Vector3(-x * 0.18, 5.5, 13.0), mid + Vector3(0, -0.6, 0))
			cam3.current = true
			environment.camera_ref = cam3
		elif a.begins_with("demo_drive=") or a.begins_with("demo_crash="):
			var id: String = String(a).substr(11)
			# out on the street next to the player's own car (the player starts indoors)
			var ks: Dictionary = vehicles.player_car_spot()
			var front: Vector3 = (ks.pos as Vector3) if not ks.is_empty() else player.global_position
			var road_yaw: float = float(ks.get("yaw", 0.0))
			front += Basis(Vector3.UP, road_yaw) * Vector3(-3.6, 0, -8.0)
			var cat := VehicleDB.category(id)
			var pos := front
			if cat == "water":
				var rs: Dictionary = vehicles.spot("boat_river_2")
				pos = (rs.pos as Vector3) + Vector3(0, 0, -12.0) if not rs.is_empty() else Vector3(CityMap.RIVER_X, CityMap.water_level_at(CityMap.RIVER_X, 70.0) + 0.2, 70.0)
			elif cat == "air":
				var rw := CityMap.cell_center(-7, -5)
				pos = Vector3(rw.x - 18.0, CityMap.ground_y(rw.x, rw.z) + 0.1, rw.z)
			teleport_player(pos + Basis(Vector3.UP, road_yaw) * Vector3(2.5, 0, 1.5))
			var spot2 := {"key": "demo_" + id, "vid": id, "pos": pos, "yaw": -PI * 0.5 if cat == "air" else (0.0 if cat == "water" else road_yaw), "owner": "player", "node": null, "moved": true,
				"paint": Color(0.75, 0.1, 0.1) if id == "sedan" else VehicleDB.paint_for(id, vehicles.rng)}
			var v := vehicles.spawn(spot2)
			var crash: bool = String(a).begins_with("demo_crash=")
			get_tree().create_timer(0.6, true, true).timeout.connect(func() -> void:
				player.enter_vehicle(v)
				if crash and v is Car:
					# straight into a solid wall at speed
					var wall := Geo.static_box(self, Transform3D(v.global_basis, v.global_transform * Vector3(0, 1.2, -22.0)), Vector3(8, 2.4, 1.0), Color(0.55, 0.55, 0.58))
					wall.name = "CrashWall"
					(v as Car).linear_velocity = -v.global_basis.z * 24.0
					(v as Car).sleeping = false
					(v as Car).reset_motion_tracking()
					# after the impact, look at the front corner of the wreck
					get_tree().create_timer(2.6, true, true).timeout.connect(func() -> void:
						var c4 := Camera3D.new()
						add_child(c4)
						var fwd := -v.global_basis.z
						var side := v.global_basis.x
						c4.look_at_from_position(v.global_position + fwd * 3.4 - side * 4.6 + Vector3(0, 2.3, 0), v.global_position + fwd * 0.6 + Vector3(0, 0.5, 0))
						c4.current = true
						environment.camera_ref = c4)
				elif cat == "air" and not v.get("is_heli"):
					(v as RigidBody3D).sleeping = false
				if "autodrive" in args:
					PlayerInput.demo_move = Vector2(0.0 if cat == "water" else 0.25, -1.0))
		elif a.begins_with("demo_fly="):
			# already airborne over the city
			var fid: String = String(a).substr(9)
			var over := CityMap.block_center(1, 1) + Vector3(-160.0, 0, 40.0)
			city.load_all_near(over + Vector3(140, 0, 0))
			var fspot := {"key": "demo_" + fid, "vid": fid, "pos": over + Vector3(0, 95.0 if fid == "plane" else 55.0, 0), "yaw": -PI * 0.5, "owner": "player", "node": null, "moved": true,
				"paint": VehicleDB.paint_for(fid, vehicles.rng)}
			var fv := vehicles.spawn(fspot) as RigidBody3D
			fv.sleeping = false
			fv.linear_velocity = Vector3(46.0, 0, 0) if fid == "plane" else Vector3(14.0, 0, 0)
			fv.call("reset_motion_tracking")
			stream_focus = fv
			player.global_position = fv.global_position
			player.enter_vehicle(fv)
			if fid == "plane":
				(fv as Aircraft).throttle = 0.8
				PlayerInput.demo_sprint = true
				PlayerInput.demo_move = Vector2(0.3, 0.1)
			else:
				fv.get("core").spin_speed = 1.0
				PlayerInput.demo_move = Vector2(0.0, -0.6)


# ------------------------------------------------------------------ injuries
## Health reached 0: wake up in hospital a few hours later with a bill.
func player_knocked_out() -> void:
	if hud:
		hud.big_banner("หมดสติ", Color(0.85, 0.12, 0.12), "KNOCKED OUT  ·  waking up in hospital")
	var hospitals := city.places.filter(func(pl: Place) -> bool: return pl.type == "hospital")
	var was_wanted := wanted.stars if wanted else 0
	if wanted:
		if was_wanted > 0:
			wanted.arrests += 1
		wanted.set_stars(0)
		wanted._call_off()
	fade_sleep(func() -> void:
		var bill := mini(Game.get_money(), 150 + 100 * was_wanted)
		if bill > 0:
			Game.spend_money(bill, "hospital bill")
		GameTime.advance(180.0)
		player.injuries.heal_all()
		player.stats.health = 60.0
		player.set("_down_timer", -1.0)   # armed again for the next time
		player.phys.force_reset()
		if not hospitals.is_empty():
			teleport_player((hospitals[0] as Place).entry_pos + Vector3(0, 0, 3))
		EventBus.toast.emit(("You woke up at St. Calder General Hospital, under arrest. Bill + fine: $%d" if was_wanted > 0 else "You woke up at St. Calder General Hospital. Bill: $%d") % bill))


## Testing aids: demo_police (a pursuit closing in), demo_hit (hit by a car: ragdoll + blood).
func _action_demos() -> void:
	var args: Array = Array(OS.get_cmdline_user_args())
	var ks: Dictionary = vehicles.player_car_spot()
	if ks.is_empty():
		return
	var street: Vector3 = (ks.pos as Vector3) + Basis(Vector3.UP, float(ks.yaw)) * Vector3(-3.6, 0, 0)
	if "demo_carry" in args:
		teleport_player(street)
		_demo_carry()
	if "demo_argue" in args:
		# two AI cars crash in front of you; the drivers get out and argue (Thai bubbles)
		teleport_player(street)
		get_tree().create_timer(2.0, true, true).timeout.connect(func() -> void:
			var e: Dictionary = {}
			var best := INF
			for ed in traffic.edges:
				if ed.kind != "street":
					continue
				var mid: Vector3 = ((traffic.nodes[ed.a] as Vector3) + (traffic.nodes[ed.b] as Vector3)) * 0.5
				var d := mid.distance_to(player.global_position)
				if d > 12.0 and d < best:
					best = d
					e = ed
			var lane := traffic.lane_point(e.a, e.b, 0.5, "street")
			for vid in ["sedan", "taxi"]:
				var c := traffic.spawn_at(e.a, e.b, 0.25, "street", vid) if vid == "sedan" else traffic.spawn_at(e.b, e.a, 0.25, "street", vid)
				var to := lane - c.global_position
				to.y = 0.0
				c.global_position = lane - to.normalized() * 8.0 + Vector3(0, 0.2, 0)
				c.rotation = Vector3(0, atan2(-to.x, -to.z), 0)
				c.linear_velocity = to.normalized() * 9.0
				c.reset_motion_tracking()
				(c.driver as TrafficDriver).stunned = 3.0
			player.global_position = lane + (player.global_position - lane).normalized() * 7.0
			player.look_at(Vector3(lane.x, player.global_position.y, lane.z), Vector3.UP)
			cam.yaw = player.rotation.y)
	if "demo_police" in args:
		teleport_player(street)
		get_tree().create_timer(2.0, true, true).timeout.connect(func() -> void:
			wanted.set_stars(3)
			wanted.last_seen = player.global_position
			for k in 2:
				wanted._spawn_cruiser(player.global_position, 25.0, 70.0)
			for k in 2:
				var a := k * PI + 0.6
				wanted.spawn_officer(player.global_position + Vector3(cos(a), 0, sin(a)) * 17.0)
			cam.pitch = -24.0
			cam.spring.spring_length = 12.0)
	if "demo_guns" in args:
		teleport_player(street)
		get_tree().create_timer(2.5, true, true).timeout.connect(func() -> void:
			player.arsenal.give("pistol")
			player.arsenal.give("rifle")
			# aim at the nearest parked car
			var best: Node3D = null
			for v in get_tree().get_nodes_in_group("vehicle"):
				if best == null or (v as Node3D).global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position):
					best = v
			if best:
				var to := best.global_position + Vector3(0, 1.0, 0) - (player.global_position + Vector3(0, 1.6, 0))
				cam.yaw = atan2(-to.x, -to.z)
				cam.pitch = rad_to_deg(asin(clampf(to.normalized().y, -1.0, 1.0)))
			PlayerInput.touch_block = true
			var t := Timer.new()
			t.wait_time = 0.12
			t.autostart = true
			add_child(t)
			var n := [0]
			t.timeout.connect(func() -> void:
				n[0] += 1
				if n[0] < 22:
					PlayerInput.press("attack")))
	if "demo_mission" in args:
		teleport_player(street)
		get_tree().create_timer(2.0, true, true).timeout.connect(func() -> void:
			missions.start("test_drive"))
	if "demo_phone" in args:
		teleport_player(street)
		get_tree().create_timer(2.5, true, true).timeout.connect(func() -> void:
			open_phone()
			for c in hud.get_children():
				if c is Phone:
					(c as Phone)._contacts())
	if "demo_wheel" in args:
		teleport_player(street)
		get_tree().create_timer(2.5, true, true).timeout.connect(func() -> void:
			for id in ["bat", "pistol", "shotgun", "rifle"]:
				player.arsenal.give(id)
			open_weapon_wheel())
	if "demo_bike" in args:
		teleport_player(street)
		get_tree().create_timer(2.0, true, true).timeout.connect(func() -> void:
			var fwd: Vector3 = Basis(Vector3.UP, float(ks.yaw)) * Vector3(0, 0, -1)
			var bk := vehicles.spawn({"key": "demo_bike", "vid": "motorbike", "pos": street + fwd * 3.0, "yaw": float(ks.yaw), "owner": "player", "node": null, "moved": true, "paint": Color(0.85, 0.15, 0.1)})
			player.enter_vehicle(bk)
			PlayerInput.demo_move = Vector2(0.0, -0.8))
	if "demo_hit" in args:
		teleport_player(street)
		get_tree().create_timer(2.0, true, true).timeout.connect(func() -> void:
			# along the open lane (not toward the parked cars)
			var fwd: Vector3 = Basis(Vector3.UP, float(ks.yaw)) * Vector3(0, 0, -1)
			player.global_position += Basis(Vector3.UP, float(ks.yaw)) * Vector3(-1.5, 0, 0)
			player.rotation.y = float(ks.yaw) + PI * 0.5
			var from := player.global_position - fwd * 16.0
			var car := vehicles.spawn({"key": "demo_hit", "vid": "pickup", "pos": from, "yaw": atan2(-fwd.x, -fwd.z), "owner": "", "node": null, "moved": true, "paint": Color(0.2, 0.3, 0.6)}) as Car
			car.global_position = Vector3(from.x, player.global_position.y + 0.3, from.z)
			car.sleeping = false
			car.linear_velocity = fwd * 14.0
			car.reset_motion_tracking()
			cam.pitch = -32.0
			cam.yaw = float(ks.yaw) + PI * 0.5
			cam.spring.spring_length = 11.0)


func open_weapon_wheel() -> void:
	for c in hud.get_children():
		if c is WeaponWheel or c is PlaceMenu or c is InventoryUI or c is NPCDialog or c is WorkMinigame:
			return
	var w := WeaponWheel.new()
	w.arsenal = player.arsenal
	hud.add_child(w)


func open_phone() -> void:
	for c in hud.get_children():
		if c is Phone:
			c.queue_free()
			return
		if c is WeaponWheel or c is PlaceMenu or c is InventoryUI or c is NPCDialog or c is WorkMinigame:
			return
	var ph := Phone.new()
	ph.world = self
	hud.add_child(ph)


## Testing aid (demo_carry): knock someone down, pick them up, walk, print positions.
func _demo_carry() -> void:
	await get_tree().create_timer(2.0, true, true).timeout
	var vrng := RandomNumberGenerator.new()
	vrng.seed = 5
	var vap := CharacterAppearance.new().randomize_look(vrng, 0, 30)
	var victim := StreetPerson.spawn(self, vap, player.global_position + player.global_basis.x * 1.3 + Vector3(0, 0.2, 0), 0.0, vrng)
	victim.mode = "leave"
	await get_tree().create_timer(0.6, true, true).timeout
	victim.receive_impact(ImpactData.create(victim.global_position + Vector3(0, 1.0, 0), Vector3(0.2, -0.2, 1.0).normalized(), 800.0, ImpactData.Source.EXPLOSION, null))
	await get_tree().create_timer(1.2, true, true).timeout
	player.global_position = victim.phys.ragdoll.hips().global_position + Vector3(0.9, 0.1, 0)
	await get_tree().create_timer(0.3, true, true).timeout
	print("CARRY pick ", player.carry.pick_up(victim), " down ", victim.is_down())
	PlayerInput.demo_move = Vector2(0, -1)
	for k in 12:
		await get_tree().create_timer(0.25, true, true).timeout
		if is_instance_valid(victim) and victim.phys.ragdoll:
			var rd := victim.phys.ragdoll
			print("CARRY t=%.2f carrying %s hips->anchor %.2f player %s hips %s attached %s sim %s state %d" % [0.25 * k, player.carry.is_carrying(),
				rd.hips().global_position.distance_to(player.global_transform * Carry.ANCHOR), str(player.global_position.snapped(Vector3.ONE * 0.1)),
				str(rd.hips().global_position.snapped(Vector3.ONE * 0.1)), rd.attached, rd.simulating, victim.phys.state])
	PlayerInput.demo_move = Vector2.ZERO
