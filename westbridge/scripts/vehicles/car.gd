class_name Car
extends VehicleBody3D
## A drivable car (raycast-wheel physics). Driven by the player or an AI through
## `controls`: throttle -1..1, steer -1..1 (positive = left), brake 0..1, handbrake.
## Crashes dent the body where it hit; people it hits get a physical impact.

const LAYER := 1 << 5

var vid: String = "sedan"
var def: Dictionary
var paint: Color
var core: VehicleCore
var driver: Node = null
var last_driver: Node = null
var owner_tag: String = ""            ## "player" for the player's own car, "" = someone in town
var controls := {"throttle": 0.0, "steer": 0.0, "brake": 0.0, "handbrake": false, "horn": false}
var spot_key: String = ""             ## which spawn spot it belongs to (VehicleManager)
var _wheels: Array = []
var _prev_vel: Vector3 = Vector3.ZERO
var _grace: float = 0.6               ## no crash detection right after spawning / teleporting
var _steer: float = 0.0
var _hit_area: Area3D
var _hit_cooldown: Dictionary = {}
var _horn_t: float = 0.0
var crash_count: int = 0
var _last_hit: float = 0.0


func setup(p_vid: String, p_paint: Color) -> void:
	vid = p_vid
	def = VehicleDB.get_def(vid)
	paint = p_paint
	name = "Car_%s" % vid
	add_to_group("vehicle")
	collision_layer = LAYER
	collision_mask = 1 | (1 << 3) | (1 << 4) | LAYER
	mass = float(def.mass)
	contact_monitor = true
	max_contacts_reported = 4
	can_sleep = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.05
	physics_material_override = pm
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	var parts := VehicleMesh.build(vid, paint)
	center_of_mass = Vector3(0, float(parts.height) * 0.3, 0)
	core = VehicleCore.new()
	add_child(core)
	core.setup(self, parts)
	for s in parts.shapes:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = s.size
		cs.shape = bs
		cs.position = s.center
		add_child(cs)
	var heavy := mass > 3000.0
	for w in parts.wheels:
		var vw := VehicleWheel3D.new()
		vw.position = (w.pos as Vector3) + Vector3(0, 0.12, 0)
		vw.wheel_radius = w.radius
		vw.wheel_rest_length = 0.14
		vw.suspension_travel = 0.18
		vw.suspension_stiffness = 40.0 if not heavy else 60.0
		vw.suspension_max_force = mass * 9.8 * 1.2
		vw.damping_compression = 1.6
		vw.damping_relaxation = 2.2
		vw.wheel_friction_slip = 3.2 if vid != "sports" else 4.0
		vw.wheel_roll_influence = 0.12
		vw.use_as_steering = w.steer
		vw.use_as_traction = w.drive
		var mi := MeshInstance3D.new()
		mi.mesh = VehicleMesh.wheel_mesh(w.radius, w.width)
		mi.material_override = VehicleCore.mat("paint")
		vw.add_child(mi)
		add_child(vw)
		_wheels.append(vw)
	# people sensor: CharacterBodies don't push rigid bodies, so detect them instead
	_hit_area = Area3D.new()
	_hit_area.collision_layer = 0
	_hit_area.collision_mask = (1 << 1) | (1 << 2)
	var acs := CollisionShape3D.new()
	var abs_ := BoxShape3D.new()
	var s0: Dictionary = parts.shapes[0]
	abs_.size = (s0.size as Vector3) + Vector3(0.25, 0.6, 0.35)
	acs.shape = abs_
	acs.position = s0.center
	_hit_area.add_child(acs)
	add_child(_hit_area)
	_hit_area.body_entered.connect(_on_person)


func seat_transform() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, core.parts.seat)


func exit_point() -> Vector3:
	return global_transform * (core.parts.exit as Vector3)


func speed() -> float:
	return linear_velocity.length()


func forward_speed() -> float:
	return linear_velocity.dot(-global_basis.z)


func is_usable() -> bool:
	return not core.wrecked


func _physics_process(delta: float) -> void:
	var c := controls
	if driver != null and sleeping and (absf(float(c.throttle)) > 0.01 or absf(float(c.steer)) > 0.01):
		sleeping = false
	var fs := forward_speed()
	var top: float = float(def.top)
	var power: float = float(def.power) * (0.35 if core.health < 15.0 else 1.0)
	if core.wrecked or (driver == null and c.throttle == 0.0):
		engine_force = 0.0
		brake = 12.0 if driver == null else 0.0
		for w in _wheels:
			(w as VehicleWheel3D).brake = 6.0 if driver == null else 0.0
	else:
		var thr: float = c.throttle
		var want_brake := 0.0
		if thr > 0.05 and fs < -1.0:
			want_brake = 1.0          # going backwards, pressing forward: brake first
			thr = 0.0
		elif thr < -0.05 and fs > 1.0:
			want_brake = 1.0
			thr = 0.0
		want_brake = maxf(want_brake, float(c.brake))
		var lim := 1.0 - clampf(absf(fs) / (top if thr > 0.0 else top * 0.3), 0.0, 1.0)
		# VehicleBody3D drives along +Z; our cars face -Z (like every other model), hence the sign
		engine_force = -thr * power * (0.25 + 0.75 * lim) * (1.6 if absf(fs) < 6.0 else 1.0)
		brake = want_brake * mass * 0.012
		core.braking = want_brake > 0.1 or (c.handbrake and absf(fs) > 1.0)
		for w in _wheels:
			var vw := w as VehicleWheel3D
			var rear := not vw.use_as_steering
			vw.brake = (mass * 0.02 if (c.handbrake and rear) else 0.0)
			vw.wheel_friction_slip = (1.4 if (c.handbrake and rear) else (3.2 if vid != "sports" else 4.0))
		core.engine_rpm = clampf(absf(fs) / top * 0.8 + absf(thr) * 0.3, 0.0, 1.0)
	# speed-sensitive steering
	var max_steer := lerpf(0.6, 0.16, clampf(absf(fs) / 32.0, 0.0, 1.0))
	_steer = move_toward(_steer, float(c.steer) * max_steer, delta * 2.6)
	steering = _steer          # positive = left (unlike engine_force, this matches our -Z forward)
	core.steer_visual = _steer / 0.6
	# honk
	if c.horn and _horn_t <= 0.0:
		_horn_t = 1.0
		EventBus.world_event.emit({"type": "horn", "position": global_position, "radius": 18.0, "severity": 0.15, "instigator": driver, "time": GameTime.total_minutes})
	_horn_t -= delta
	_detect_crash(delta)


## A sudden change of velocity = we hit something: dent where it happened.
func _detect_crash(delta: float) -> void:
	if _grace > 0.0:
		_grace -= get_physics_process_delta_time()
		_prev_vel = linear_velocity
		return
	var dv := _prev_vel - linear_velocity
	var hit := dv.length()
	_last_hit = hit
	_prev_vel = linear_velocity
	if hit < 4.0 or delta <= 0.0:
		return
	# A hard landing shows up as a vertical change only: bottom damage, no dents on top.
	var dir := dv.normalized()
	var half: Vector3 = (core.parts.shapes[0].size as Vector3) * 0.5
	var local_dir := global_basis.inverse() * dir
	var sc := 1.0 / maxf(maxf(absf(local_dir.x) / half.x, absf(local_dir.z) / half.z), maxf(absf(local_dir.y) / maxf(half.y, 0.4), 0.001))
	var lp := Vector3(local_dir.x, local_dir.y * 0.4, local_dir.z) * sc + Vector3(0, float(core.parts.shapes[0].center.y), 0)
	core.damage_at(global_transform * lp, -dir, hit)
	crash_count += 1
	if driver:
		EventBus.world_event.emit({"type": "crash", "position": global_position, "radius": 30.0, "severity": clampf(hit / 20.0, 0.1, 1.0), "instigator": driver, "time": GameTime.total_minutes})
		if driver is HumanoidBody and hit > 16.0 and core.broken_glass_count() > 0 and driver.has_method("eject_from_vehicle"):
			driver.eject_from_vehicle(linear_velocity + dv)


## Someone in the way: a real impact from the car's momentum (ragdoll if hard enough).
func _on_person(b: Node) -> void:
	if not (b is HumanoidBody) or b == driver:
		return
	var hb := b as HumanoidBody
	var now := Time.get_ticks_msec()
	if now - int(_hit_cooldown.get(hb.get_instance_id(), 0)) < 700:
		return
	_hit_cooldown[hb.get_instance_id()] = now
	# only a car moving *into* someone hits them (walking into a parked car does nothing)
	var to := hb.global_position - global_position
	to.y = 0.0
	var closing := linear_velocity.dot(to.normalized()) if to.length() > 0.01 else 0.0
	if linear_velocity.length() < 2.0 or closing < 1.5:
		return
	var rel := linear_velocity - hb.velocity
	var sp := rel.length()
	var contact := hb.global_position + Vector3(0, 0.9, 0)
	# bumper height: the legs are swept and the body goes up onto the bonnet
	var imp := ImpactData.from_object(contact, rel.normalized() * sp + Vector3(0, sp * 0.3, 0), mass, 75.0, ImpactData.Source.OBJECT, driver if driver else self)
	imp.damage = clampf((sp - 2.0) * 4.5, 0.0, 120.0)
	hb.receive_impact(imp)
	# the car feels a small bump
	apply_central_impulse(-rel.normalized() * minf(75.0 * sp * 0.4, mass * 0.5))
	if sp > 3.0:
		core.damage_at(contact, -rel.normalized(), sp * 0.35)
		EventBus.world_event.emit({"type": "vehicle_hit", "position": hb.global_position, "radius": 30.0, "severity": clampf(sp / 15.0, 0.3, 1.0),
			"instigator": driver, "victim": hb, "time": GameTime.total_minutes})


## Punches / thrown objects / bullets hitting the car.
func hit_at(world_point: Vector3, world_dir: Vector3, strength: float) -> void:
	core.damage_at(world_point, world_dir, strength)


## Call after moving / launching the vehicle by script so it isn't read as a crash.
func reset_motion_tracking() -> void:
	_prev_vel = linear_velocity
	_grace = 0.4


func bullet_at(world_point: Vector3, world_dir: Vector3, dmg: float) -> void:
	core.bullet_at(world_point, world_dir, dmg)
