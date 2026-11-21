class_name Boat
extends RigidBody3D
## Boat / jet ski: buoyancy sampled at several hull points against the real water
## level (river, lake, sea), thrust at the stern only while it is in the water,
## rudder steering, banking in turns, hull drag. Damage works like the cars.

var vid: String = "speedboat"
var def: Dictionary
var core: VehicleCore
var driver: Node = null
var last_driver: Node = null
var owner_tag: String = ""
var spot_key: String = ""
var controls := {"throttle": 0.0, "steer": 0.0, "brake": 0.0, "handbrake": false, "horn": false}
var _probes: Array = []
var _prev_vel := Vector3.ZERO
var _grace: float = 0.6               ## no crash detection right after spawning / teleporting
var in_water: bool = false


func setup(p_vid: String, p_paint: Color) -> void:
	vid = p_vid
	def = VehicleDB.get_def(vid)
	name = "Boat_%s" % vid
	add_to_group("vehicle")
	collision_layer = Car.LAYER
	collision_mask = 1 | (1 << 4) | Car.LAYER
	mass = float(def.mass)
	angular_damp = 1.2
	linear_damp = 0.05
	var parts := VehicleMesh.build(vid, p_paint)
	core = VehicleCore.new()
	add_child(core)
	core.setup(self, parts, true)
	core.engine_pos = Vector3(0, float(def.hgt) * 0.8, float(def.len) * 0.48)
	for s in parts.shapes:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = s.size
		cs.shape = bs
		cs.position = s.center
		add_child(cs)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, float(def.hgt) * 0.25, 0)
	var L: float = def.len
	var W: float = def.wid
	for z in [-0.38, 0.0, 0.4]:
		for x in [-0.36, 0.36]:
			_probes.append(Vector3(x * W, 0.15, z * L))


func seat_transform() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, core.parts.seat)


func exit_point() -> Vector3:
	return global_transform * (core.parts.exit as Vector3)


func speed() -> float:
	return linear_velocity.length()


func is_usable() -> bool:
	return not core.wrecked


func _physics_process(delta: float) -> void:
	var n := _probes.size()
	var per := mass * 9.8 / n / 0.32          # sits ~0.3 m deep at rest
	var wet := 0
	for p in _probes:
		var wp := global_transform * (p as Vector3)
		if not CityMap.is_water(wp.x, wp.z):
			continue
		var depth := CityMap.water_level_at(wp.x, wp.z) - wp.y
		if depth <= 0.0:
			continue
		wet += 1
		var pv := linear_velocity + angular_velocity.cross(wp - global_position)
		var f := Vector3.UP * (minf(depth, 0.9) * per - pv.y * mass * 0.9 / n)
		apply_force(f, wp - global_position)
	in_water = wet >= 2
	var fwd := -global_basis.z
	var right := global_basis.x
	if in_water:
		# hull drag: slides forward easily, hardly sideways
		var vf := linear_velocity.dot(fwd)
		var vs := linear_velocity.dot(right)
		apply_central_force(-fwd * vf * absf(vf) * mass * 0.006 - right * vs * mass * 1.6)
		if driver and not core.wrecked:
			var thr: float = controls.throttle
			var top: float = def.top
			var lim := 1.0 - clampf(absf(vf) / (top if thr > 0.0 else top * 0.3), 0.0, 1.0)
			var stern := global_transform * Vector3(0, 0.2, float(def.len) * 0.45)
			apply_force(fwd * thr * float(def.power) * (0.2 + 0.8 * lim), stern - global_position)
			var steer_auth := clampf(absf(vf) / 6.0, 0.25, 1.0) * signf(vf if absf(vf) > 0.5 else 1.0)
			apply_torque(Vector3.UP * float(controls.steer) * mass * 2.2 * steer_auth)
			apply_torque(fwd * -float(controls.steer) * mass * 0.5 * clampf(vf / 15.0, 0.0, 1.0))
			# planing: lift the bow a little at speed
			apply_torque(right * clampf(vf / float(def.top), 0.0, 1.0) * mass * 0.6)
			core.engine_rpm = clampf(absf(vf) / top * 0.8 + absf(thr) * 0.3, 0.0, 1.0)
	_crash()


func _crash() -> void:
	if _grace > 0.0:
		_grace -= get_physics_process_delta_time()
		_prev_vel = linear_velocity
		return
	var dv := _prev_vel - linear_velocity
	_prev_vel = linear_velocity
	var h := Vector2(dv.x, dv.z).length()
	if h > 4.5:
		core.damage_at(global_position + dv.normalized() * float(def.len) * 0.45 + Vector3(0, float(def.hgt) * 0.6, 0), -dv.normalized(), h)


func hit_at(world_point: Vector3, world_dir: Vector3, strength: float) -> void:
	core.damage_at(world_point, world_dir, strength)


## Call after moving / launching the vehicle by script so it isn't read as a crash.
func reset_motion_tracking() -> void:
	_prev_vel = linear_velocity
	_grace = 0.4


func bullet_at(world_point: Vector3, world_dir: Vector3, dmg: float) -> void:
	core.bullet_at(world_point, world_dir, dmg)
