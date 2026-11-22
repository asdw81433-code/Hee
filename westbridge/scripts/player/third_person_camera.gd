class_name ThirdPersonCamera
extends Node3D
## Over-the-shoulder third person camera with collision (SpringArm3D), smoothing,
## touch/mouse look, auto-recentre behind the player, sprint FOV and ragdoll follow.

@export var target_path: NodePath
@export var pivot_height: float = 1.55
@export var shoulder_offset: float = 0.35
@export var min_pitch: float = -65.0
@export var max_pitch: float = 40.0

var target: HumanoidBody
var yaw: float = 0.0
var pitch: float = -12.0
var spring: SpringArm3D
var camera: Camera3D
var _idle_look_time: float = 0.0
var _fov_base: float = 68.0
var _follow_pos: Vector3
var follow_vehicle: Node3D = null       ## chase camera while driving / flying
var _was_chasing: bool = false
var first_person: bool = false          ## V / CAM button
var trauma: float = 0.0                 ## camera shake 0..1 (hits, explosions, recoil)
var aim_zoom: float = 0.0               ## 0..1 while aiming a gun
var _fp_yaw: float = 0.0                ## look-around inside a vehicle (relative to it)
var _fp_pitch: float = 0.0
var _bob: float = 0.0
var _hider: HeadHider
var _noise := FastNoiseLite.new()
var _t: float = 0.0
var _hurt_fx: ColorRect


func _ready() -> void:
	top_level = true
	# Updated every rendered frame, so it must not be physics-interpolated.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	spring = SpringArm3D.new()
	spring.margin = 0.2
	spring.collision_mask = 1
	var probe := SphereShape3D.new()
	probe.radius = 0.25
	spring.shape = probe
	add_child(spring)
	camera = Camera3D.new()
	camera.fov = _fov_base
	camera.far = float(Settings.get_value("view_distance", 220.0)) + 60.0
	camera.near = 0.08
	spring.add_child(camera)
	camera.current = true
	if not target_path.is_empty():
		target = get_node_or_null(target_path) as HumanoidBody
	EventBus.settings_applied.connect(_on_settings)
	_on_settings()
	add_to_group("game_camera")
	_noise.frequency = 1.6
	first_person = bool(Settings.get_value("first_person", false))
	EventBus.character_impacted.connect(func(body: Node, info: Dictionary) -> void:
		if body == target:
			add_trauma(clampf(float(info.get("dv", 0.0)) * 0.12, 0.0, 0.8)))
	if target:
		_follow_pos = target.global_position
		yaw = target.rotation.y


func _on_settings() -> void:
	spring.spring_length = float(Settings.get_value("cam_distance", 4.2))
	if camera:
		camera.far = float(Settings.get_value("view_distance", 220.0)) + 60.0


func set_target(t: HumanoidBody) -> void:
	target = t
	_follow_pos = t.global_position
	yaw = t.rotation.y


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		PlayerInput.mouse_look += event.relative
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		spring.spring_length = maxf(1.6, spring.spring_length - 0.3)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		spring.spring_length = minf(8.0, spring.spring_length + 0.3)


func add_trauma(a: float) -> void:
	trauma = clampf(trauma + a, 0.0, 1.0)


func toggle_view() -> void:
	first_person = not first_person
	Settings.set_value("first_person", first_person)
	_update_hider()
	if not first_person:
		target.face_dir_override = Vector3.ZERO
	if follow_vehicle and is_instance_valid(follow_vehicle) and follow_vehicle.get("core"):
		(follow_vehicle.get("core") as VehicleCore).enable_mirror(first_person)
	EventBus.toast.emit("First-person view" if first_person else "Third-person view")


## Hide the player's own head while the camera is inside it.
func _update_hider() -> void:
	if target == null or target.model == null or target.model.skeleton == null:
		return
	var want := first_person
	if want and (_hider == null or not is_instance_valid(_hider) or _hider.get_parent() != target.model.skeleton):
		_hider = HeadHider.new()
		target.model.skeleton.add_child(_hider)
	if _hider and is_instance_valid(_hider):
		_hider.active = want
		if not want:
			_hider.restore()


func _process(delta: float) -> void:
	if target == null:
		return
	_t += delta
	var sens := float(Settings.get_value("cam_sensitivity", 1.0))
	var look := PlayerInput.look
	var inv := -1.0 if bool(Settings.get_value("cam_invert_y", false)) else 1.0
	if PlayerInput.just_pressed_cam:
		PlayerInput.just_pressed_cam = false
		toggle_view()
	if first_person and (_hider == null or not is_instance_valid(_hider) or _hider.get_parent() != target.model.skeleton):
		_update_hider()
	trauma = maxf(0.0, trauma - delta * 1.4)
	if first_person:
		_first_person(delta, look, sens, inv)
		_post_fx(delta)
		return
	yaw -= look.x * 0.0042 * sens
	pitch = clampf(pitch - look.y * 0.0042 * sens * 57.3 * inv, min_pitch, max_pitch)
	# Auto recentre behind a moving player when the user isn't steering the camera.
	if look.length() > 0.5:
		_idle_look_time = 0.0
	else:
		_idle_look_time += delta
	if _idle_look_time > 2.0 and target.ground_speed > 2.0:
		var behind := target.rotation.y
		yaw = lerp_angle(yaw, behind, 1.0 - exp(-delta * 0.9))
	if follow_vehicle != null and is_instance_valid(follow_vehicle):
		_chase(delta)
		return
	if _was_chasing:
		# back to the on-foot distance after leaving a vehicle
		var user_len := float(Settings.get_value("cam_distance", 4.2))
		spring.spring_length = lerpf(spring.spring_length, user_len, 1.0 - exp(-delta * 4.0))
		if absf(spring.spring_length - user_len) < 0.05:
			_was_chasing = false
	var focus := target.global_position
	if target.is_down() and target.phys.ragdoll:
		focus = target.phys.ragdoll.hips().global_position - Vector3(0, 0.9, 0)
	_follow_pos = _follow_pos.lerp(focus, 1.0 - exp(-delta * 14.0))
	global_position = _follow_pos + Vector3(0, pivot_height, 0)
	rotation = Vector3(deg_to_rad(pitch), yaw, 0) + _shake()
	# over the shoulder, closer while aiming
	var az := minf(aim_zoom, 1.0)      # > 1 only narrows the field of view (scopes)
	spring.position = Vector3(shoulder_offset + az * 0.35, az * 0.1, 0)
	if aim_zoom > 0.01:
		spring.spring_length = lerpf(spring.spring_length, lerpf(float(Settings.get_value("cam_distance", 4.2)), 1.6, az), 1.0 - exp(-delta * 10.0))
	var sprinting := target.ground_speed > 5.5
	camera.fov = lerpf(camera.fov, maxf(_fov_base + (8.0 if sprinting else 0.0) - aim_zoom * 22.0, 12.0), 1.0 - exp(-delta * 6.0))
	_post_fx(delta)


func _shake() -> Vector3:
	if trauma <= 0.001:
		return Vector3.ZERO
	var k := trauma * trauma
	return Vector3(_noise.get_noise_2d(_t * 40.0, 1.0), _noise.get_noise_2d(_t * 40.0, 50.0), _noise.get_noise_2d(_t * 40.0, 99.0) * 0.5) * 0.09 * k


## First person: eyes of the character (on foot), the driver's seat (cockpit) or the
## ragdoll's head while knocked down.
func _first_person(delta: float, look: Vector2, sens: float, inv: float) -> void:
	spring.spring_length = 0.0
	spring.position = Vector3.ZERO
	var sk: Skeleton3D = target.model.skeleton
	var hb := sk.find_bone("Head")
	var head := sk.global_transform * sk.get_bone_global_pose(hb).origin if hb >= 0 else target.global_position + Vector3(0, 1.6, 0)
	var veh: Node3D = follow_vehicle if follow_vehicle != null and is_instance_valid(follow_vehicle) else null
	if target.is_down() and target.phys.ragdoll and target.phys.ragdoll.simulating:
		# tumbling with the body
		var hd: Node3D = target.phys.ragdoll.head()
		global_transform = Transform3D(hd.global_basis.orthonormalized(), hd.global_position + hd.global_basis.y * 0.1)
		camera.fov = 80.0
		return
	if veh:
		_fp_yaw -= look.x * 0.0042 * sens
		_fp_pitch = clampf(_fp_pitch - look.y * 0.0042 * sens * inv, -1.0, 0.7)
		if look.length() < 0.5:
			_fp_yaw = lerpf(_fp_yaw, 0.0, 1.0 - exp(-delta * 1.2))
			_fp_pitch = lerpf(_fp_pitch, -0.08, 1.0 - exp(-delta * 1.2))
		var vb := veh.global_basis.orthonormalized()
		var air := VehicleDB.category(String(veh.get("vid"))) == "air"
		global_position = head + vb * (Vector3(0, 0.2, 0.32) if air else Vector3(0, 0.16, 0.12))
		global_basis = vb * Basis(Vector3.UP, _fp_yaw) * Basis(Vector3.RIGHT, _fp_pitch)
		rotation += _shake()
		var sp: float = (veh.get("linear_velocity") as Vector3).length()
		camera.fov = lerpf(camera.fov, 72.0 + clampf(sp * 0.25, 0.0, 12.0), 1.0 - exp(-delta * 2.0))
		yaw = veh.rotation.y + _fp_yaw
		return
	# on foot
	yaw -= look.x * 0.0042 * sens
	pitch = clampf(pitch - look.y * 0.0042 * sens * 57.3 * inv, -80.0, 75.0)
	var gs: float = target.ground_speed
	_bob += delta * (6.0 + gs * 1.6) if gs > 0.3 else 0.0
	var bob := Vector3(cos(_bob * 0.5) * 0.02, absf(sin(_bob)) * 0.03, 0) * clampf(gs / 4.0, 0.0, 1.0)
	var flat := Basis(Vector3.UP, yaw)
	global_position = head + Vector3(0, 0.09, 0) + flat * Vector3(0, 0, -0.13) + flat * bob
	rotation = Vector3(deg_to_rad(pitch), yaw, 0) + _shake()
	# dizzy sway after a blow to the head
	var stun: float = target.phys.balance.stun if target.phys.balance else 0.0
	if stun > 0.05:
		rotation.z += sin(_t * 2.3) * 0.06 * stun
	camera.fov = lerpf(camera.fov, maxf(78.0 + (6.0 if gs > 5.5 else 0.0) - aim_zoom * 28.0, 12.0), 1.0 - exp(-delta * 6.0))
	# the body looks where you look
	if not target.control_locked and target.phys.has_control():
		target.face_dir_override = -flat.z


## Badly hurt: blur + desaturation at the screen edges (both views).
func _post_fx(_delta: float) -> void:
	var hp := 100.0
	if target is PlayerController:
		hp = float((target as PlayerController).stats.health)
	var amount := clampf((40.0 - hp) / 40.0, 0.0, 1.0)
	if amount <= 0.0 and _hurt_fx == null:
		return
	if _hurt_fx == null:
		var layer := CanvasLayer.new()
		layer.layer = 5
		add_child(layer)
		_hurt_fx = ColorRect.new()
		_hurt_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_hurt_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sm := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = """shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;
void fragment() {
	vec2 uv = SCREEN_UV;
	float r = length(uv - vec2(0.5));
	float k = amount * smoothstep(0.15, 0.7, r);
	vec3 c = textureLod(screen_tex, uv, k * 3.5).rgb;
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, vec3(g), k * 0.7);
	COLOR = vec4(c, 1.0);
}"""
		sm.shader = sh
		_hurt_fx.material = sm
		layer.add_child(_hurt_fx)
	_hurt_fx.visible = amount > 0.01
	(_hurt_fx.material as ShaderMaterial).set_shader_parameter("amount", amount)


## Chase camera: behind the vehicle, farther for big ones, FOV grows with speed.
func _chase(delta: float) -> void:
	var v := follow_vehicle
	_was_chasing = true
	var d: Dictionary = v.get("def")
	var size := maxf(float(d.get("len", 4.5)), float(d.get("wid", 2.0)) * 0.8)
	var want_len := 3.2 + size * 1.05
	spring.spring_length = lerpf(spring.spring_length, want_len, 1.0 - exp(-delta * 3.0))
	var vel: Vector3 = v.get("linear_velocity")
	var sp := vel.length()
	if PlayerInput.look.length() > 0.5:
		_idle_look_time = 0.0
	else:
		_idle_look_time += delta
	if _idle_look_time > 0.8 and sp > 1.5:
		var heading := v.rotation.y
		var air := VehicleDB.category(String(v.get("vid"))) == "air"
		yaw = lerp_angle(yaw, heading, 1.0 - exp(-delta * (2.2 if not air else 1.4)))
		pitch = lerpf(pitch, -10.0 if not air else -8.0, 1.0 - exp(-delta * 1.2))
	var focus := v.global_position + Vector3(0, float(d.get("hgt", 1.5)) * 0.75, 0)
	_follow_pos = _follow_pos.lerp(focus, 1.0 - exp(-delta * 18.0))
	global_position = _follow_pos + Vector3(0, 0.6, 0)
	rotation = Vector3(deg_to_rad(pitch), yaw, 0)
	spring.position = Vector3.ZERO
	camera.fov = lerpf(camera.fov, _fov_base + clampf(sp * 0.35, 0.0, 16.0), 1.0 - exp(-delta * 2.0))


## Horizontal camera basis used to make movement camera-relative.
func flat_basis() -> Basis:
	return Basis(Vector3.UP, yaw)
