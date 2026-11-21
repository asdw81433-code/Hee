class_name Aircraft
extends RigidBody3D
## Light plane and helicopter.
##  plane: thrust, lift = q·S·CL(angle of attack) with stall, induced + parasitic drag,
##         control torques that scale with airspeed, weathervane stability, wheel
##         friction on the runway, brakes.
##  heli:  rotor spool-up, collective (ascend / descend / altitude hold), attitude
##         controller (stick tilts the helicopter, tilt moves it), yaw, skids.
## controls: throttle (plane), pitch, roll (stick), lift (+1 up / -1 down), brake.

var vid: String = "plane"
var def: Dictionary
var core: VehicleCore
var driver: Node = null
var last_driver: Node = null
var owner_tag: String = ""
var spot_key: String = ""
var controls := {"throttle": 0.0, "pitch": 0.0, "roll": 0.0, "lift": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": false, "horn": false}
var is_heli: bool = false
var throttle: float = 0.0
var on_ground: bool = true
var _prev_vel := Vector3.ZERO
var _grace: float = 0.6               ## no crash detection right after spawning / teleporting
var _hold_alt: float = 0.0


func setup(p_vid: String, p_paint: Color) -> void:
	vid = p_vid
	def = VehicleDB.get_def(vid)
	is_heli = def["class"] == "heli"
	name = "Air_%s" % vid
	add_to_group("vehicle")
	collision_layer = Car.LAYER
	collision_mask = 1 | (1 << 4) | Car.LAYER
	mass = float(def.mass)
	angular_damp = 2.5 if is_heli else 1.6
	linear_damp = 0.02
	var parts := VehicleMesh.build(vid, p_paint)
	core = VehicleCore.new()
	add_child(core)
	core.setup(self, parts)
	core.engine_pos = Vector3(0, 1.4, -float(def.len) * 0.42) if not is_heli else Vector3(0, 2.7, 0.6)
	for s in parts.shapes:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = s.size
		cs.shape = bs
		cs.position = s.center
		add_child(cs)
	if not is_heli:
		for g in parts.gear:
			var cs2 := CollisionShape3D.new()
			var sp := SphereShape3D.new()
			sp.radius = 0.3
			cs2.shape = sp
			cs2.position = (g as Vector3) + Vector3(0, 0.02, 0)
			add_child(cs2)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.15 if not is_heli else 0.8
	physics_material_override = pm
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 1.4, -0.3) if not is_heli else Vector3(0, 1.3, 0.2)


func seat_transform() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, core.parts.seat)


func exit_point() -> Vector3:
	return global_transform * (core.parts.exit as Vector3)


func speed() -> float:
	return linear_velocity.length()


func altitude() -> float:
	return global_position.y - CityMap.ground_y(global_position.x, global_position.z)


func is_usable() -> bool:
	return not core.wrecked


func _physics_process(delta: float) -> void:
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.6, 0), global_position + Vector3(0, -0.5, 0), 1)
	ray.exclude = [get_rid()]
	on_ground = not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	if is_heli:
		_heli(delta)
	else:
		_plane(delta)
	_crash()


func _plane(delta: float) -> void:
	var fwd := -global_basis.z
	var up := global_basis.y
	var right := global_basis.x
	var v := linear_velocity
	var vf := v.dot(fwd)
	var active := driver != null and not core.wrecked
	var target_thr := 0.0
	if active:
		target_thr = 1.0 if float(controls.throttle) > 0.5 else (0.0 if on_ground else 0.55)
		if float(controls.throttle) < -0.5:
			target_thr = 0.0
	throttle = move_toward(throttle, target_thr, delta * 0.6)
	core.spin_speed = lerpf(core.spin_speed, (0.25 + throttle * 0.75) if active else 0.0, 1.0 - exp(-delta * 2.0))
	core.engine_rpm = throttle
	apply_central_force(fwd * throttle * float(def.power))
	# aerodynamics
	var vlen := v.length()
	if vlen > 1.0:
		var aoa := atan2(-v.dot(up), maxf(vf, 0.5))
		# wing incidence (~4 deg) is built into CL0 so it holds level flight at cruise
		var cl := clampf(0.62 + 5.2 * aoa, -0.9, 1.5)
		if aoa > 0.28:
			cl *= maxf(0.15, 1.0 - (aoa - 0.28) * 4.0)       # stall
		var q := 0.5 * 1.225 * vf * vf
		var S := 16.0
		var lift_dir := (up - v.normalized() * up.dot(v.normalized())).normalized()
		apply_central_force(lift_dir * q * S * cl)
		apply_central_force(-v.normalized() * 0.5 * 1.225 * vlen * vlen * S * (0.028 + 0.055 * cl * cl))
		# weathervane: the nose follows the airflow
		var stab := fwd.cross(v.normalized()) * q * 0.9
		apply_torque(stab)
	var qf := clampf(vf / 35.0, 0.0, 1.4)
	var pitch_in: float = controls.pitch
	var roll_in: float = controls.roll
	apply_torque(right * pitch_in * mass * 2.4 * qf * qf)
	# the stick sets a bank angle (up to 60 deg); centring it levels the wings
	if not on_ground:
		var target := roll_in * deg_to_rad(60.0)
		var err := right.y + sin(target)
		apply_torque(fwd * (err * 5.0 - angular_velocity.dot(fwd) * 1.8) * mass * qf * qf)
		apply_torque(-up * roll_in * mass * 0.5 * qf)
	if on_ground:
		# tyres: no sideways sliding, nose-wheel steering, brakes
		apply_central_force(-right * v.dot(right) * mass * 4.0)
		apply_torque(-up * roll_in * mass * 0.9 * clampf(vf / 8.0, 0.2, 1.0))
		if float(controls.brake) > 0.1 or not active:
			apply_central_force(-v * mass * (1.2 if active else 2.5))
		apply_central_force(-fwd * vf * mass * 0.02)


func _heli(delta: float) -> void:
	var fwd := -global_basis.z
	var up := global_basis.y
	var right := global_basis.x
	var active := driver != null and not core.wrecked
	core.spin_speed = move_toward(core.spin_speed, 1.0 if active else 0.0, delta * (0.3 if active else 0.12))
	core.engine_rpm = core.spin_speed
	var g := mass * 9.8
	var lift_in: float = controls.lift
	var vy := linear_velocity.y
	var collective := 0.0
	if not active:
		collective = -1.0
	elif lift_in > 0.1:
		collective = 0.55 * lift_in - vy * 0.08
	elif lift_in < -0.1:
		collective = -0.5 - minf(vy, 0.0) * 0.08
	else:
		collective = -vy * 0.35            # altitude hold
	var spool := core.spin_speed * core.spin_speed
	apply_central_force(up * g * maxf(0.0, 1.0 + collective) * spool * (1.0 if up.y > 0.2 else 0.3))
	# attitude controller
	var pitch_ang := asin(clampf(fwd.y, -1.0, 1.0))
	var roll_ang := asin(clampf(right.y, -1.0, 1.0))
	var target_pitch := float(controls.pitch) * 0.32 if active and not on_ground else 0.0
	var target_roll := -float(controls.roll) * 0.18 if active and not on_ground else 0.0
	var av := angular_velocity
	apply_torque(right * ((target_pitch - pitch_ang) * 9.0 - av.dot(right) * 3.5) * mass * spool)
	apply_torque(fwd * ((right.y + target_roll) * 9.0 + av.dot(fwd) * -3.5) * mass * spool)
	var yaw_rate := -float(controls.roll) * 1.1 if active else 0.0
	apply_torque(up * (yaw_rate - av.dot(up)) * mass * 2.0 * maxf(spool, 0.2))
	# air drag
	var hv := Vector3(linear_velocity.x, 0, linear_velocity.z)
	apply_central_force(-hv * mass * 0.12 - Vector3(0, vy, 0) * mass * 0.05)


func _crash() -> void:
	if _grace > 0.0:
		_grace -= get_physics_process_delta_time()
		_prev_vel = linear_velocity
		return
	var dv := _prev_vel - linear_velocity
	_prev_vel = linear_velocity
	var h := dv.length()
	if h > 6.0:
		var dir := dv.normalized()
		core.damage_at(global_position + dir * 2.0 + Vector3(0, 1.4, 0), -dir, h * 1.1)
		if h > 14.0:
			core.apply_health_damage(h * 3.0)


func hit_at(world_point: Vector3, world_dir: Vector3, strength: float) -> void:
	core.damage_at(world_point, world_dir, strength)


## Call after moving / launching the vehicle by script so it isn't read as a crash.
func reset_motion_tracking() -> void:
	_prev_vel = linear_velocity
	_grace = 0.4


func bullet_at(world_point: Vector3, world_dir: Vector3, dmg: float) -> void:
	core.bullet_at(world_point, world_dir, dmg)
