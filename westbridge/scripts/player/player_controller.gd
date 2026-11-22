class_name PlayerController
extends HumanoidBody
## The player: camera-relative movement, stamina, punching, blocking, interacting.
## Movement physics, animation and reactions come from HumanoidBody.

signal stats_updated(stats: Dictionary)

var camera_rig: ThirdPersonCamera
var interactor: PlayerInteractor
var stats: Dictionary = {"health": 100.0, "stamina": 100.0, "hunger": 80.0, "energy": 85.0, "armor": 0.0}
var arsenal: Arsenal
var carry: Carry
var _attack_cooldown: float = 0.0
var _punch_left: bool = false
var _pending_hit: float = -1.0
var _stats_timer: float = 0.0
var seated_on: Node = null
var vehicle: Node3D = null              ## Car / Boat / Aircraft being driven
var _saved_layers := Vector2i.ZERO
var _model_local: Transform3D
var _down_timer: float = -1.0


func _ready() -> void:
	add_to_group("player")
	add_to_group("savable")
	collision_layer = 1 << 1
	collision_mask = 1 | (1 << 2) | (1 << 4) | (1 << 5) | (1 << 6)
	var ap := CharacterAppearance.new()
	var saved: Dictionary = Game.player_profile.get("appearance", {})
	if saved.is_empty():
		ap.randomize_look(RandomNumberGenerator.new(), CharacterAppearance.Gender.MALE, 28)
		ap.hat = 0
	else:
		ap.from_dict(saved)
	setup_humanoid(ap, 0)
	phys.strength = 0.6
	phys.balance_skill = 0.6
	phys.reaction_time = 0.12
	phys.recovery_ability = 0.7
	arsenal = Arsenal.new()
	arsenal.setup(self)
	add_child(arsenal)
	carry = Carry.new()
	carry.name = "Carry"
	add_child(carry)
	interactor = PlayerInteractor.new()
	interactor.name = "Interactor"
	add_child(interactor)
	EventBus.player_spawned.emit(self)


func save_key() -> String:
	return "player"


func save_state() -> Dictionary:
	return {"pos": [global_position.x, global_position.y, global_position.z], "yaw": rotation.y,
		"stats": stats.duplicate(), "appearance": appearance.to_dict(), "injury": phys.injury, "injuries": injuries.save_state() if injuries else {},
		"arsenal": arsenal.save_state() if arsenal else {}}


func load_state(d: Dictionary) -> void:
	var p: Array = d.get("pos", [])
	if p.size() == 3:
		global_position = Vector3(p[0], p[1], p[2])
	rotation.y = float(d.get("yaw", 0.0))
	var st: Dictionary = d.get("stats", {})
	for k in st.keys():
		stats[k] = float(st[k])
	if d.has("appearance"):
		rebuild_appearance(CharacterAppearance.from_dictionary(d["appearance"]))
	phys.injury = float(d.get("injury", 0.0))
	if injuries and d.has("injuries"):
		injuries.load_state(d["injuries"])
	if arsenal and d.has("arsenal"):
		arsenal.load_state(d["arsenal"])
	velocity = Vector3.ZERO
	if camera_rig:
		camera_rig.set_target(self)


func _physics_process(delta: float) -> void:
	PlayerInput.poll()
	if vehicle != null:
		_drive(delta)
		_update_stats(delta)
		return
	if PlayerInput.just_pressed("vehicle") and phys.has_control() and not control_locked:
		var w := Game.current_world
		if w and w.get("vehicles"):
			var v: Node3D = w.vehicles.nearest_enterable(global_position)
			if v:
				enter_vehicle(v)
				return
	_read_controls(delta)
	super._physics_process(delta)
	_update_combat(delta)
	_update_stats(delta)


func _read_controls(_delta: float) -> void:
	var in_move := PlayerInput.move
	if seated_on != null:
		if in_move.length() > 0.5 or PlayerInput.just_pressed("jump"):
			stand_up()
		move_dir = Vector3.ZERO
		return
	var basis := camera_rig.flat_basis() if camera_rig else Basis.IDENTITY
	var dir := basis * Vector3(in_move.x, 0, in_move.y)
	move_dir = dir.limit_length(1.0)
	var mag := in_move.length()
	if mag < 0.05:
		desired_speed = 0.0
	elif PlayerInput.sprint and stats.stamina > 1.0:
		desired_speed = sprint_speed
	elif PlayerInput.walk or mag < 0.45:
		desired_speed = walk_speed
	elif mag < 0.85:
		desired_speed = jog_speed
	else:
		desired_speed = run_speed
	if PlayerInput.just_pressed("jump"):
		wants_jump = true
	if PlayerInput.just_pressed("crouch"):
		crouching = not crouching
	if PlayerInput.just_pressed("interact") and interactor:
		interactor.interact()
	if PlayerInput.just_pressed("weapon_wheel") or Input.is_action_just_pressed("weapon_wheel"):
		var w := Game.current_world
		if w and w.has_method("open_weapon_wheel"):
			w.open_weapon_wheel()
	if arsenal and arsenal.current != "fists":
		phys.blocking = false
		arsenal.update(get_physics_process_delta_time())
		if arsenal.aiming:
			desired_speed = minf(desired_speed, jog_speed)
		return
	if arsenal:
		arsenal.update(get_physics_process_delta_time())
	phys.blocking = PlayerInput.block and phys.has_control()
	model.animator.set_hold("hold_block" if phys.blocking else "none")
	if PlayerInput.just_pressed("attack"):
		attack()


func attack() -> void:
	if _attack_cooldown > 0.0 or not phys.has_control() or control_locked:
		return
	_attack_cooldown = 0.45
	_punch_left = not _punch_left
	model.animator.play_upper("punch_l" if _punch_left else "punch_r")
	_pending_hit = 0.19
	stats.stamina = maxf(0.0, stats.stamina - 4.0)


func _update_combat(delta: float) -> void:
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	if _pending_hit < 0.0:
		return
	_pending_hit -= delta
	if _pending_hit > 0.0:
		return
	_pending_hit = -1.0
	var fwd := -global_basis.z
	var center := global_position + Vector3(0, 1.3, 0) + fwd * 0.75
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.45
	q.shape = sph
	q.transform = Transform3D(Basis.IDENTITY, center)
	q.collision_mask = (1 << 2) | (1 << 4) | (1 << 3) | (1 << 5)
	q.exclude = [get_rid()]
	var hits := get_world_3d().direct_space_state.intersect_shape(q, 8)
	var done := {}
	for h in hits:
		var col: Object = h.collider
		if col is HumanoidBody and not done.has(col):
			done[col] = true
			var target := col as HumanoidBody
			var hit_pos := target.global_position + Vector3(0, 1.35, 0) - fwd * 0.2
			var power := 70.0 * (0.8 + 0.4 * phys.strength)
			var imp := ImpactData.create(hit_pos, fwd + Vector3(0, 0.1, 0), power, ImpactData.Source.PUNCH, self)
			imp.damage = 8.0
			target.receive_impact(imp)
			EventBus.world_event.emit({"type": "assault", "position": global_position, "radius": 25.0,
				"severity": 0.6, "instigator": self, "victim": target, "time": GameTime.total_minutes})
		elif col != null and col.has_method("hit_at") and not done.has(col):
			# punching a car: dents, cracks and eventually breaks the window
			done[col] = true
			col.hit_at(center, fwd, 9.0 + phys.strength * 4.0)
		elif col is PhysicalBone3D:
			(col as PhysicalBone3D).apply_central_impulse(fwd * 35.0)
		elif col is RigidBody3D and not done.has(col):
			done[col] = true
			(col as RigidBody3D).apply_impulse(fwd * 40.0, center - (col as RigidBody3D).global_position)


func _update_stats(delta: float) -> void:
	var sprinting := ground_speed > run_speed + 0.3
	if sprinting:
		stats.stamina = maxf(0.0, stats.stamina - delta * 14.0)
	else:
		stats.stamina = minf(100.0, stats.stamina + delta * (9.0 if ground_speed < 2.0 else 5.0))
	var game_minutes := delta * GameTime.minutes_per_second if GameTime.running else 0.0
	stats.hunger = maxf(0.0, stats.hunger - game_minutes * 0.045)
	stats.energy = maxf(0.0, stats.energy - game_minutes * (0.03 + (0.04 if sprinting else 0.0)))
	phys.fatigue = clampf(1.0 - stats.energy / 100.0, 0.0, 1.0) * 0.6 + (0.3 if stats.stamina < 10.0 else 0.0)
	# knocked out: a few seconds on the ground, then you wake up in hospital
	# _down_timer: -1 armed, > 0 counting down, -2 waiting for the hospital fade
	if stats.health <= 0.0:
		if _down_timer == -1.0:
			_down_timer = 4.0
			if vehicle:
				exit_vehicle()
			if not phys.is_ragdoll():
				phys.knock_down(Vector3.ZERO)
			EventBus.toast.emit("You blacked out...")
		elif _down_timer > 0.0:
			_down_timer -= delta
			if _down_timer <= 0.0:
				_down_timer = -2.0
				var w := Game.current_world
				if w and w.has_method("player_knocked_out"):
					w.player_knocked_out()
	_stats_timer -= delta
	if _stats_timer <= 0.0:
		_stats_timer = 0.25
		stats_updated.emit(stats)
		EventBus.stats_changed.emit(stats)


# ------------------------------------------------------------------ seats
func sit_on(seat: Node3D, sit_transform: Transform3D) -> void:
	seated_on = seat
	control_locked = true
	velocity = Vector3.ZERO
	global_position = sit_transform.origin
	rotation.y = sit_transform.basis.get_euler().y
	collider.disabled = true
	model.animator.set_state("sit_down")


func stand_up() -> void:
	if seated_on == null:
		return
	if seated_on.has_method("release"):
		seated_on.release(self)
	seated_on = null
	collider.disabled = false
	global_position += -global_basis.z * 0.45
	model.animator.set_state("stand_up")
	get_tree().create_timer(0.6).timeout.connect(func() -> void: control_locked = false)


func restore_stats(changes: Dictionary) -> void:
	for k in changes.keys():
		stats[k] = clampf(float(stats.get(k, 0.0)) + float(changes[k]), 0.0, 100.0)
	EventBus.stats_changed.emit(stats)


# ------------------------------------------------------------------ vehicles
## Gets into the driver's seat: the character model moves into the vehicle (so it
## is seen through the glass and never lags behind), collisions are switched off.
func enter_vehicle(v: Node3D) -> bool:
	if vehicle != null or v == null or not v.call("is_usable") or not phys.has_control():
		return false
	var hijack := false
	if v.get("driver") is TrafficDriver:
		hijack = true
		(v.get("driver") as TrafficDriver).eject()
	elif v.get("driver") != null:
		return false
	if seated_on:
		stand_up()
	vehicle = v
	if v is RigidBody3D:
		(v as RigidBody3D).sleeping = false
	v.set("driver", self)
	v.set("last_driver", self)
	control_locked = true
	velocity = Vector3.ZERO
	_saved_layers = Vector2i(collision_layer, collision_mask)
	collision_layer = 0
	collision_mask = 0
	collider.disabled = true
	_model_local = model.transform
	var core: VehicleCore = v.get("core")
	model.reparent(core, false)
	model.transform = Transform3D(Basis(Vector3.UP, PI), (core.parts.seat as Vector3) - Vector3(0, 0.46, -0.05))
	model.animator.set_state("sit")
	if String(v.get("vid")) != "jetski":
		model.animator.set_hold("hold_steer")
	core.start_engine_sound()
	if camera_rig and camera_rig.first_person:
		core.enable_mirror(true)
	core.enable_headlight_beam(true)
	if camera_rig:
		camera_rig.follow_vehicle = v
	var cat := VehicleDB.category(String(v.get("vid")))
	PlayerInput.button_labels = {"vehicle": "EXIT", "attack": "HORN", "block": "BRAKE" if cat != "air" else ("DOWN" if v.get("is_heli") else "BRAKE"),
		"sprint": "BOOST" if cat == "land" else ("UP" if v.get("is_heli") else "THRTL"), "jump": "H.BRAKE", "interact": "JOB" if String(v.get("vid")) in ["taxi", "police"] else "USE", "crouch": "LIGHTS", "reload": "RADIO"}
	EventBus.controls_layout_changed.emit()
	if String(v.get("owner_tag")) in ["", "traffic", "service"]:
		EventBus.world_event.emit({"type": "carjacking" if hijack else "vehicle_theft", "position": v.global_position, "radius": 30.0 if hijack else 20.0,
			"severity": 0.8 if hijack else 0.5, "instigator": self, "time": GameTime.total_minutes})
		v.set("owner_tag", "stolen")
	var help := {"land": "W/S drive, A/D steer, Space handbrake, J horn, F exit", "water": "W/S throttle, A/D steer, F exit",
		"air": ("Shift up, K down, W/S tilt, A/D turn, F exit" if v.get("is_heli") else "Shift throttle, W/S pitch, A/D roll, K brake, F exit")}
	EventBus.toast.emit(help.get(cat, ""))
	return true


func exit_vehicle(bail_velocity: Vector3 = Vector3.ZERO) -> void:
	if vehicle == null:
		return
	var v := vehicle
	vehicle = null
	v.set("driver", null)
	var ctl: Dictionary = v.get("controls")
	for k in ctl.keys():
		ctl[k] = false if ctl[k] is bool else 0.0
	var core: VehicleCore = v.get("core")
	core.stop_engine_sound()
	core.enable_headlight_beam(false)
	core.enable_mirror(false)
	model.animator.set_hold("none")
	core.siren = false
	model.reparent(self, false)
	model.transform = _model_local
	var out := _free_exit_spot(v)
	global_position = out
	rotation = Vector3(0, v.rotation.y, 0)
	collision_layer = _saved_layers.x
	collision_mask = _saved_layers.y
	collider.disabled = false
	control_locked = false
	velocity = bail_velocity
	model.animator.set_state("loco")
	if camera_rig:
		camera_rig.follow_vehicle = null
	PlayerInput.button_labels = {}
	EventBus.controls_layout_changed.emit()
	if arsenal:
		arsenal.apply_labels()
	if bail_velocity.length() > 5.0:
		phys.knock_down(bail_velocity)


## Thrown through the windscreen in a big crash.
func eject_from_vehicle(vel: Vector3) -> void:
	if vehicle == null:
		return
	var fwd := -vehicle.global_basis.z
	exit_vehicle()
	global_position = vehicle_last_front(fwd)
	var imp := ImpactData.create(global_position + Vector3(0, 1.0, 0), fwd, 75.0 * vel.length() * 0.5, ImpactData.Source.OBJECT, null)
	imp.damage = clampf(vel.length() * 1.5, 10.0, 60.0)
	receive_impact(imp)
	phys.knock_down(fwd * vel.length() * 0.7 + Vector3(0, 3.0, 0))


func vehicle_last_front(fwd: Vector3) -> Vector3:
	return global_position + fwd * 2.5 + Vector3(0, 1.0, 0)


func _free_exit_spot(v: Node3D) -> Vector3:
	var space := get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1 | (1 << 5)
	var ep: Vector3 = v.call("exit_point")
	var local := v.global_transform.affine_inverse() * ep
	var cands: Array = [ep, v.global_transform * Vector3(-local.x, local.y, local.z), v.global_transform * Vector3(0, local.y, local.z + 4.0), v.global_position + Vector3(0, 3.0, 0)]
	for c in cands:
		var p: Vector3 = c
		var gy := maxf(CityMap.ground_y(p.x, p.z), CityMap.road_height_at(p.x, p.z))
		if CityMap.is_water(p.x, p.z) and gy < CityMap.water_level_at(p.x, p.z):
			p.y = maxf(p.y, CityMap.water_level_at(p.x, p.z) - 0.6)
		else:
			p.y = maxf(p.y, gy) + 0.05
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.95, 0))
		if space.intersect_shape(q, 1).is_empty():
			return p
	return (cands[3] as Vector3)


func _drive(_delta: float) -> void:
	var v := vehicle
	if not is_instance_valid(v):
		vehicle = null
		return
	global_position = v.global_position
	rotation.y = v.rotation.y
	var ctl: Dictionary = v.get("controls")
	var mv := PlayerInput.move
	var hand := Input.is_action_pressed("jump") or PlayerInput.block
	match VehicleDB.category(String(v.get("vid"))):
		"air":
			if v.get("is_heli"):
				ctl.lift = 1.0 if PlayerInput.sprint else (-1.0 if hand or Input.is_action_pressed("crouch") else 0.0)
			else:
				ctl.throttle = 1.0 if PlayerInput.sprint else 0.0
				ctl.brake = 1.0 if hand else 0.0
			ctl.pitch = mv.y
			ctl.roll = mv.x
		_:
			ctl.throttle = -mv.y * (1.0 if PlayerInput.sprint or absf(mv.y) < 0.95 else 0.92)
			ctl.steer = -mv.x
			ctl.handbrake = hand
			ctl.horn = PlayerInput.just_pressed("attack")
	if (PlayerInput.just_pressed("reload") or Input.is_action_just_pressed("reload")) and Game.current_world and Game.current_world.get("radio"):
		Game.current_world.radio.next_station()
	if PlayerInput.just_pressed("crouch"):
		var core: VehicleCore = v.get("core")
		core.lights_on = not core.lights_on
		if v.get("def").get("police", false) or String(v.get("vid")) == "ambulance":
			core.siren = core.lights_on
	if PlayerInput.just_pressed("interact"):
		var w := Game.current_world
		if w and w.get("missions") and (w.missions as MissionManager).vehicle_action(v):
			return
	if PlayerInput.just_pressed("vehicle"):
		var sp: float = v.call("speed")
		exit_vehicle(v.get("linear_velocity") if sp > 6.0 else Vector3.ZERO)
