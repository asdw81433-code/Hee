class_name Bike
extends Car
## Motorbike / bicycle: the physics body is kept upright by a stabiliser while the
## visible body leans into turns. A hard crash throws the rider off and the bike
## falls over. The bicycle is pedalled (slow, uses stamina, no engine).

var lean: float = 0.0
var fallen: bool = false


func setup(p_vid: String, p_paint: Color) -> void:
	super.setup(p_vid, p_paint)
	name = "Bike_%s" % vid
	angular_damp = 3.0
	center_of_mass = Vector3(0, 0.35, 0)
	for w in get_children():
		if w is VehicleWheel3D:
			var vw := w as VehicleWheel3D
			vw.suspension_stiffness = 55.0
			vw.wheel_friction_slip = 2.6
			vw.wheel_roll_influence = 0.02


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if fallen or core.wrecked:
		return
	# keep the frame upright (the rider balances it)
	var right := global_basis.x
	var roll := asin(clampf(right.y, -1.0, 1.0))
	var fwd := -global_basis.z
	apply_torque(fwd * (roll * 1800.0 - angular_velocity.dot(fwd) * 260.0) * (mass / 260.0))
	# visual lean into the turn
	var sp := forward_speed()
	var target := -float(controls.steer) * clampf(sp / 14.0, 0.0, 1.0) * 0.45
	lean = lerpf(lean, target, 1.0 - exp(-delta * 5.0))
	core.rotation.z = lean
	if vid == "bicycle" and driver is PlayerController:
		var st: Dictionary = (driver as PlayerController).stats
		if absf(float(controls.throttle)) > 0.1:
			st["stamina"] = maxf(0.0, float(st.stamina) - delta * 4.0)
		if float(st.stamina) <= 1.0:
			engine_force *= 0.3


func _detect_crash(delta: float) -> void:
	var before := crash_count
	super._detect_crash(delta)
	if crash_count > before and _last_hit > 7.0 and not fallen:
		fallen = true
		core.rotation.z = 0.0
		apply_torque_impulse(-global_basis.z * mass * 2.5)
		if driver is PlayerController:
			(driver as PlayerController).eject_from_vehicle(linear_velocity + Vector3(0, 2, 0))
		elif driver is TrafficDriver:
			(driver as TrafficDriver).thrown_off(linear_velocity + Vector3(0, 2, 0))
		get_tree().create_timer(4.0, false).timeout.connect(func() -> void:
			if is_instance_valid(self):
				fallen = false)
