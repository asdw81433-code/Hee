class_name VehicleCore
extends Node3D
## Shared vehicle parts and damage (used by Car, Boat and Aircraft):
##  - visual assembly: deformable body, see-through glass panes, bumpers, lights, rotors
##  - damage: dents the real mesh at the impact point, cracks then shatters glass
##    (shard particles), breaks lights, tears bumpers off (they fall as rigid bodies),
##    engine smoke -> fire -> explosion, burnt wreck
##  - lights (headlights at night, brake lights, police/ambulance light bars), horn
##  - procedural engine sound for the vehicle the player is driving

signal destroyed

var vehicle: Node3D                 ## the Car / Boat / Aircraft that owns this core
var parts: Dictionary
var body_vm: VMesh
var body_mi: MeshInstance3D
var glass: Dictionary = {}          ## name -> {mi, vm, center, hp, state 0 ok / 1 cracked / 2 broken}
var bumpers: Dictionary = {}        ## name -> {mi, vm, center, hp, attached}
var lights_front: Array = []        ## MeshInstance3D
var lights_rear: Array = []
var lightbar: Array = []
var spinners: Array = []            ## {node, axis, rpm}
var health: float = 100.0
var engine_pos: Vector3 = Vector3.ZERO
var wrecked: bool = false
var lights_on: bool = false
var braking: bool = false
var siren: bool = false
var spin_speed: float = 0.0         ## 0..1 rotor / prop speed
var _smoke: CPUParticles3D
var _fire: CPUParticles3D
var _fire_timer: float = -1.0
var _flash_t: float = 0.0
var _audio: AudioStreamPlayer3D
var _playback: AudioStreamGeneratorPlayback
var _phase: float = 0.0
var engine_rpm: float = 0.0         ## 0..1 for the sound
var _head_spot: SpotLight3D
var steer_visual: float = 0.0       ## -1..1 from the driver (turns the steering wheel)
var _steer_pivot: Node3D
var _steer_axis := Vector3.FORWARD
var _cluster: Label3D
var _mirror_vp: SubViewport
var _mirror_cam: Camera3D
var _mirror_mi: MeshInstance3D

static var _mats: Dictionary = {}


static func mat(kind: String) -> Material:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	match kind:
		"paint":
			m.vertex_color_use_as_albedo = true
			m.metallic = 0.12
			m.roughness = 0.38
			m.metallic_specular = 0.6
		"paint2":
			m.vertex_color_use_as_albedo = true
			m.metallic = 0.3
			m.roughness = 0.45
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"glass":
			m.albedo_color = Color(0.55, 0.68, 0.76, 0.26)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.metallic = 0.6
			m.roughness = 0.04
			m.metallic_specular = 1.0
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"glass_cracked":
			m.albedo_texture = _crack_texture()
			m.albedo_color = Color(0.8, 0.88, 0.92, 0.75)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.2
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.8, 0.8, 0.8)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"head":
			m.albedo_color = Color(1.0, 0.97, 0.88)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.95, 0.8)
		"tail":
			m.albedo_color = Color(0.6, 0.05, 0.05)
			m.emission_enabled = true
			m.emission = Color(0.9, 0.05, 0.05)
		"red":
			m.albedo_color = Color(0.9, 0.1, 0.1)
			m.emission_enabled = true
			m.emission = Color(1, 0.1, 0.1)
		"blue":
			m.albedo_color = Color(0.1, 0.25, 0.95)
			m.emission_enabled = true
			m.emission = Color(0.15, 0.3, 1.0)
		"shard":
			m.albedo_color = Color(0.8, 0.9, 0.95, 0.7)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"smoke":
			m.albedo_color = Color(0.5, 0.5, 0.5, 0.45)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.vertex_color_use_as_albedo = true
		"fire":
			m.albedo_color = Color(1.0, 0.55, 0.15, 0.85)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.vertex_color_use_as_albedo = true
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mats[kind] = m
	return m


## Spider-web crack pattern (generated once).
static func _crack_texture() -> Texture2D:
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0.35))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for c in 3:
		var cx := rng.randi_range(40, 216)
		var cy := rng.randi_range(40, 216)
		for k in 14:
			var a := rng.randf() * TAU
			var x := float(cx)
			var y := float(cy)
			for s in 90:
				a += rng.randf_range(-0.25, 0.25)
				x += cos(a) * 1.6
				y += sin(a) * 1.6
				if x < 1 or y < 1 or x > 254 or y > 254:
					break
				img.set_pixel(int(x), int(y), Color(1, 1, 1, 0.95))
				img.set_pixel(int(x) + 1, int(y), Color(0.85, 0.9, 0.95, 0.8))
		for r in [12.0, 24.0, 38.0]:
			for k in 64:
				var a2 := k * TAU / 64.0
				var px := int(cx + cos(a2) * r * rng.randf_range(0.85, 1.15))
				var py := int(cy + sin(a2) * r * rng.randf_range(0.85, 1.15))
				if px > 0 and py > 0 and px < 255 and py < 255:
					img.set_pixel(px, py, Color(1, 1, 1, 0.9))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func setup(p_vehicle: Node3D, p_parts: Dictionary, double_sided: bool = false) -> void:
	vehicle = p_vehicle
	parts = p_parts
	name = "Core"
	body_vm = parts.body
	body_vm.max_dent = 0.45
	body_mi = MeshInstance3D.new()
	body_mi.name = "Body"
	body_mi.mesh = body_vm.commit()
	body_mi.material_override = mat("paint2" if double_sided else "paint")
	add_child(body_mi)
	for g in parts.glass:
		var mi := MeshInstance3D.new()
		mi.name = "Glass_" + String(g.name)
		mi.mesh = (g.mesh as VMesh).commit()
		mi.material_override = mat("glass")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		glass[g.name] = {"mi": mi, "vm": g.mesh, "center": g.center, "hp": 30.0, "state": 0}
	for bm in parts.bumpers:
		var mi2 := MeshInstance3D.new()
		mi2.name = String(bm.name)
		mi2.mesh = (bm.mesh as VMesh).commit()
		mi2.material_override = mat("paint")
		add_child(mi2)
		bumpers[bm.name] = {"mi": mi2, "vm": bm.mesh, "center": bm.center, "hp": 40.0, "attached": true}
	for p in parts.lights_front:
		lights_front.append(_light_box(p, Vector3(0.34, 0.14, 0.04), "head"))
	for p in parts.lights_rear:
		lights_rear.append(_light_box(p, Vector3(0.3, 0.12, 0.04), "tail"))
	if (parts.extra as Dictionary).has("lightbar"):
		var lb: Vector3 = parts.extra.lightbar
		lightbar.append(_light_box(lb + Vector3(-0.32, 0, 0), Vector3(0.5, 0.12, 0.22), "red"))
		lightbar.append(_light_box(lb + Vector3(0.32, 0, 0), Vector3(0.5, 0.12, 0.22), "blue"))
	for s in parts.spinners:
		var pivot := Node3D.new()
		pivot.name = String(s.name)
		pivot.position = s.pos
		var mi3 := MeshInstance3D.new()
		mi3.mesh = (s.mesh as VMesh).commit()
		mi3.material_override = mat("paint")
		pivot.add_child(mi3)
		add_child(pivot)
		spinners.append({"node": pivot, "axis": s.axis, "rpm": float(s.rpm)})
	var ex: Dictionary = parts.extra
	if ex.has("steering"):
		_steer_pivot = Node3D.new()
		_steer_pivot.name = "SteeringWheel"
		_steer_pivot.position = ex.steering.pos
		_steer_axis = ex.steering.axis
		var smi := MeshInstance3D.new()
		smi.mesh = (ex.steering.mesh as VMesh).commit()
		smi.material_override = mat("paint")
		_steer_pivot.add_child(smi)
		add_child(_steer_pivot)
	if ex.has("cluster"):
		_cluster = Label3D.new()
		_cluster.name = "Gauges"
		_cluster.position = ex.cluster
		_cluster.rotation.x = -0.45
		_cluster.font_size = 44
		_cluster.outline_size = 0
		_cluster.pixel_size = 0.0011
		_cluster.modulate = Color(0.55, 0.85, 1.0)
		_cluster.shaded = false
		_cluster.double_sided = false
		_cluster.text = "0"
		add_child(_cluster)
	var lf: Array = parts.lights_front
	engine_pos = (lf[0] + lf[lf.size() - 1]) * 0.5 + Vector3(0, 0.25, 0.6) if not lf.is_empty() else Vector3(0, 1, 0)


func _light_box(p: Vector3, size: Vector3, kind: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = p
	mi.material_override = mat(kind).duplicate()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _process(delta: float) -> void:
	if _steer_pivot:
		_steer_pivot.basis = Basis(_steer_axis, -steer_visual * 2.2)
	if _cluster and vehicle.get("driver") != null:
		var sp := (vehicle.get("linear_velocity") as Vector3).length()
		if vehicle is Aircraft:
			var ac := vehicle as Aircraft
			_cluster.text = "SPD %3d\nALT %3d\nHDG %03d" % [int(sp * 3.6), int(ac.altitude()), int(fposmod(-rad_to_deg(ac.rotation.y), 360.0))]
		else:
			var bars := int(clampf(engine_rpm, 0.0, 1.0) * 10.0)
			_cluster.text = "%d\n%s" % [int(sp * 3.6), "|".repeat(bars) + ".".repeat(10 - bars)]
	if _mirror_vp and _mirror_cam:
		var gt := global_transform
		_mirror_cam.global_transform = Transform3D(gt.basis * Basis(Vector3.UP, PI), gt * ((parts.extra.mirror as Vector3) + Vector3(0, 0.25, 0.4)))
	for s in spinners:
		(s.node as Node3D).rotate_object_local(s.axis, float(s.rpm) / 60.0 * TAU * delta * spin_speed)
	# lights
	var night := GameTime.is_night() or GameTime.get_night_factor() > 0.35
	var want := (night or lights_on) and not wrecked
	for l in lights_front:
		var m := (l as MeshInstance3D).material_override as StandardMaterial3D
		if l.visible:
			m.emission_energy_multiplier = 3.0 if want else 0.2
	for l in lights_rear:
		var m2 := (l as MeshInstance3D).material_override as StandardMaterial3D
		if l.visible:
			m2.emission_energy_multiplier = 4.0 if braking else (1.6 if want else 0.3)
	if not lightbar.is_empty():
		_flash_t += delta
		var on := siren and not wrecked
		var ph := int(_flash_t * 6.0) % 2 == 0
		((lightbar[0] as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier = (5.0 if ph else 0.2) if on else 0.3
		((lightbar[1] as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier = (0.2 if ph else 5.0) if on else 0.3
	if _head_spot:
		_head_spot.visible = want and lights_front.size() > 0 and (lights_front[0] as Node3D).visible
	# fire countdown -> explosion
	if _fire_timer > 0.0:
		_fire_timer -= delta
		if _fire_timer <= 0.0:
			explode()
	if _playback:
		_fill_audio()


## Headlight beam for the vehicle the player uses (one real light per vehicle is enough).
func enable_headlight_beam(on: bool) -> void:
	if on and _head_spot == null and not lights_front.is_empty():
		_head_spot = SpotLight3D.new()
		_head_spot.spot_range = 38.0
		_head_spot.spot_angle = 34.0
		_head_spot.light_energy = 3.0
		_head_spot.light_color = Color(1.0, 0.95, 0.85)
		var c := Vector3.ZERO
		for l in lights_front:
			c += (l as Node3D).position
		_head_spot.position = c / lights_front.size() + Vector3(0, 0.05, -0.2)
		_head_spot.rotation.x = -0.08
		add_child(_head_spot)
	elif not on and _head_spot:
		_head_spot.queue_free()
		_head_spot = null


## Rear-view mirror (only while the player drives in first person: costs a render).
func enable_mirror(on: bool) -> void:
	if on and _mirror_vp == null and (parts.extra as Dictionary).has("mirror"):
		_mirror_vp = SubViewport.new()
		_mirror_vp.size = Vector2i(192, 64)
		_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_mirror_vp)
		_mirror_cam = Camera3D.new()
		_mirror_cam.far = 140.0
		_mirror_cam.fov = 50.0
		_mirror_vp.add_child(_mirror_cam)
		_mirror_mi = MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.3, 0.1)
		_mirror_mi.mesh = qm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = _mirror_vp.get_texture()
		m.uv1_scale = Vector3(-1, 1, 1)
		m.uv1_offset = Vector3(1, 0, 0)
		_mirror_mi.material_override = m
		_mirror_mi.position = parts.extra.mirror
		add_child(_mirror_mi)
	elif not on and _mirror_vp:
		_mirror_vp.queue_free()
		_mirror_mi.queue_free()
		_mirror_vp = null
		_mirror_cam = null
		_mirror_mi = null


# ------------------------------------------------------------------ damage
## World-space hit: dents bodywork near the point, cracks/breaks glass, lights,
## bumpers. `energy` ~ impact speed in m/s (or punch strength).
func damage_at(world_point: Vector3, world_dir: Vector3, energy: float) -> void:
	if energy < 1.0:
		return
	var inv := global_transform.affine_inverse()
	var lp := inv * world_point
	var ld := (inv.basis * world_dir).normalized()
	# snap the point onto the bodywork: move from the point toward the body centre
	var depth := clampf(energy * 0.028, 0.02, 0.42)
	var radius := clampf(0.45 + energy * 0.045, 0.45, 1.5)
	body_vm.dent(lp, ld, depth, radius)
	# frontal / rear hits buckle the hood or boot upwards a little
	if absf(ld.z) > 0.6 and energy > 8.0:
		body_vm.dent(lp + Vector3(0, 0.35, -signf(ld.z) * 0.5), Vector3(0, 1, 0), depth * 0.45, radius * 0.8)
	if energy > 7.0:
		_debris(lp, energy)
	for k in bumpers.keys():
		var bp: Dictionary = bumpers[k]
		if not bp.attached:
			continue
		var dist := (bp.center as Vector3).distance_to(lp)
		if dist < radius + 0.6:
			(bp.vm as VMesh).dent(lp, ld, depth * 1.2, radius + 0.3)
			bp.hp = float(bp.hp) - energy * (1.0 - dist / (radius + 0.6)) * 2.2
			if float(bp.hp) <= 0.0:
				_detach_bumper(k)
	for k in glass.keys():
		var g: Dictionary = glass[k]
		if int(g.state) >= 2:
			continue
		var gd := (g.center as Vector3).distance_to(lp)
		if gd < radius + 0.9:
			g.hp = float(g.hp) - energy * (1.3 - gd / (radius + 0.9)) * 1.6
			if float(g.hp) <= 0.0:
				break_glass(k)
			elif float(g.hp) < 20.0 and int(g.state) == 0:
				g.state = 1
				(g.mi as MeshInstance3D).material_override = mat("glass_cracked")
	for l in lights_front + lights_rear:
		if (l as Node3D).visible and (l as Node3D).position.distance_to(lp) < radius * 0.8 and energy > 6.0:
			(l as Node3D).visible = false
	apply_health_damage(energy * energy * 0.035 + energy * 0.25)


## A bullet: breaks the pane it hits, otherwise a small dent; engine hits hurt more.
func bullet_at(world_point: Vector3, world_dir: Vector3, dmg: float) -> void:
	var inv := global_transform.affine_inverse()
	var lp := inv * world_point
	var ld := (inv.basis * world_dir).normalized()
	for k in glass.keys():
		var g: Dictionary = glass[k]
		if int(g.state) < 2 and (g.center as Vector3).distance_to(lp) < 0.75:
			g.hp = float(g.hp) - dmg * 1.6
			if float(g.hp) <= 0.0:
				break_glass(k)
			elif int(g.state) == 0:
				g.state = 1
				(g.mi as MeshInstance3D).material_override = mat("glass_cracked")
			return
	body_vm.dent(lp, ld, 0.025, 0.14)
	for l in lights_front + lights_rear:
		if (l as Node3D).visible and (l as Node3D).position.distance_to(lp) < 0.25:
			(l as Node3D).visible = false
	apply_health_damage(dmg * (0.45 if lp.distance_to(engine_pos) < 1.1 else 0.12))


func apply_health_damage(amount: float) -> void:
	if wrecked:
		return
	health = maxf(0.0, health - amount)
	if health < 45.0 and _smoke == null:
		_smoke = _particles("smoke", Color(0.65, 0.65, 0.65, 0.5), 18, 2.2)
	if _smoke:
		var g := 0.65 - (45.0 - health) / 45.0 * 0.5
		_smoke.color = Color(g, g, g, 0.5)
		_smoke.amount = 18 if health > 15.0 else 34
	if health <= 0.0 and _fire == null:
		_fire = _particles("fire", Color(1.0, 0.6, 0.2, 0.9), 40, 0.9)
		_fire_timer = 7.0
		if vehicle.get("driver") is PlayerController:
			EventBus.toast.emit("The engine caught fire! Get away!")


func _particles(kind: String, color: Color, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = kind.capitalize()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.7, 0.7) if kind == "smoke" else Vector2(0.55, 0.55)
	qm.material = mat(kind)
	p.mesh = qm
	p.amount = amount
	p.lifetime = life
	p.position = engine_pos
	p.direction = Vector3.UP
	p.spread = 18.0
	p.gravity = Vector3(0, 1.2 if kind == "smoke" else 2.5, 0)
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6 if kind == "smoke" else 1.1
	p.color = color
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35
	add_child(p)
	return p


## Bits of plastic and paint flying off at the impact point.
func _debris(lp: Vector3, energy: float) -> void:
	var p := CPUParticles3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.03, 0.05)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.15, 0.15, 0.16)
	bm.material = m
	p.mesh = bm
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = int(clampf(energy * 1.5, 8, 40))
	p.lifetime = 1.4
	p.position = lp
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 2.0 + energy * 0.15
	p.gravity = Vector3(0, -9.8, 0)
	p.angular_velocity_min = -300.0
	p.angular_velocity_max = 300.0
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.8, false).timeout.connect(p.queue_free)


func break_glass(gname: String) -> void:
	var g: Dictionary = glass.get(gname, {})
	if g.is_empty() or int(g.state) >= 2:
		return
	g.state = 2
	(g.mi as MeshInstance3D).visible = false
	var p := CPUParticles3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.06, 0.06)
	qm.material = mat("shard")
	p.mesh = qm
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 46
	p.lifetime = 1.6
	p.position = g.center
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.4, 0.25, 0.4)
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.2
	p.gravity = Vector3(0, -9.8, 0)
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0, false).timeout.connect(p.queue_free)


func _detach_bumper(bname: String) -> void:
	var bp: Dictionary = bumpers[bname]
	bp.attached = false
	var mi: MeshInstance3D = bp.mi
	var world_xf := mi.global_transform
	var rb := RigidBody3D.new()
	rb.name = "Loose" + bname
	rb.mass = 18.0
	rb.collision_layer = 1 << 4
	rb.collision_mask = 1 | (1 << 4) | (1 << 5)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	var aabb := mi.mesh.get_aabb()
	bs.size = aabb.size
	cs.shape = bs
	cs.position = aabb.get_center()
	rb.add_child(cs)
	remove_child(mi)
	rb.add_child(mi)
	mi.transform = Transform3D.IDENTITY
	vehicle.get_parent().add_child(rb)
	rb.global_transform = world_xf
	if vehicle is RigidBody3D:
		rb.linear_velocity = (vehicle as RigidBody3D).linear_velocity * 0.6 + Vector3(0, 1.5, 0)
	get_tree().create_timer(45.0, false).timeout.connect(func() -> void:
		if is_instance_valid(rb):
			rb.queue_free())


func explode() -> void:
	if wrecked:
		return
	wrecked = true
	_fire_timer = -1.0
	for k in glass.keys():
		break_glass(k)
	for l in lights_front + lights_rear:
		(l as Node3D).visible = false
	body_vm.scorch(0.75)
	for k in bumpers.keys():
		if bumpers[k].attached:
			(bumpers[k].vm as VMesh).scorch(0.7)
	var center := global_position + Vector3(0, 0.8, 0)
	# flash + fireball
	var boom := _particles("fire", Color(1.0, 0.7, 0.25, 1.0), 70, 0.7)
	boom.one_shot = true
	boom.explosiveness = 1.0
	boom.initial_velocity_min = 4.0
	boom.initial_velocity_max = 9.0
	boom.scale_amount_max = 3.0
	boom.position = Vector3(0, 0.8, 0)
	boom.emitting = true
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.6, 0.25)
	lt.light_energy = 8.0
	lt.omni_range = 18.0
	lt.position = Vector3(0, 1.5, 0)
	add_child(lt)
	create_tween().tween_property(lt, "light_energy", 0.0, 1.2)
	if _smoke:
		_smoke.color = Color(0.1, 0.1, 0.1, 0.6)
		_smoke.amount = 40
	if vehicle is RigidBody3D:
		(vehicle as RigidBody3D).apply_central_impulse(Vector3(0, (vehicle as RigidBody3D).mass * 5.0, 0))
		(vehicle as RigidBody3D).apply_torque_impulse(Vector3(randf() - 0.5, 0, randf() - 0.5) * (vehicle as RigidBody3D).mass * 2.0)
	# blast: humans, props and other vehicles nearby
	for n in get_tree().get_nodes_in_group("humanoid"):
		var hb := n as HumanoidBody
		if hb == null:
			continue
		var d := hb.global_position.distance_to(center)
		if d < 7.0:
			var dir := (hb.global_position - center + Vector3(0, 0.6, 0)).normalized()
			var imp := ImpactData.create(hb.global_position + Vector3(0, 1.0, 0), dir, 900.0 * (1.0 - d / 7.0) + 200.0, ImpactData.Source.OBJECT, vehicle)
			imp.damage = 70.0 * (1.0 - d / 7.0)
			hb.receive_impact(imp)
	for v in get_tree().get_nodes_in_group("vehicle"):
		if v != vehicle and v is Node3D and (v as Node3D).global_position.distance_to(center) < 8.0 and v.get("core"):
			var vc: VehicleCore = v.core
			vc.damage_at((v as Node3D).global_position + Vector3(0, 1, 0), ((v as Node3D).global_position - center).normalized(), 14.0)
	EventBus.world_event.emit({"type": "explosion", "position": center, "radius": 60.0, "severity": 1.0, "instigator": vehicle.get("last_driver"), "time": GameTime.total_minutes})
	destroyed.emit()
	get_tree().create_timer(6.0, false).timeout.connect(func() -> void:
		if is_instance_valid(_fire):
			_fire.emitting = false)


func deformation() -> float:
	return body_vm.deformation()


func broken_glass_count() -> int:
	var n := 0
	for k in glass.keys():
		if int(glass[k].state) >= 2:
			n += 1
	return n


# ------------------------------------------------------------------ sound
func start_engine_sound() -> void:
	if _audio:
		return
	_audio = AudioStreamPlayer3D.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.15
	_audio.stream = gen
	_audio.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	_audio.unit_size = 8.0
	_audio.volume_db = -6.0
	add_child(_audio)
	_audio.play()
	_playback = _audio.get_stream_playback() as AudioStreamGeneratorPlayback


func stop_engine_sound() -> void:
	if _audio:
		_audio.queue_free()
	_audio = null
	_playback = null


## Engine note: a few saw harmonics around the firing frequency plus a little noise.
func _fill_audio() -> void:
	var frames := _playback.get_frames_available()
	if frames <= 0:
		return
	var kind: String = String(VehicleDB.get_def(String(vehicle.get("vid"))).get("class", "car"))
	var base := 28.0 + engine_rpm * 95.0
	if kind == "heli":
		base = 18.0 + spin_speed * 4.0
	elif kind == "plane":
		base = 40.0 + engine_rpm * 60.0
	var amp := 0.0 if wrecked else (0.18 + engine_rpm * 0.22)
	var inc := base / 22050.0
	for i in frames:
		_phase = fmod(_phase + inc, 1.0)
		var s := (_phase * 2.0 - 1.0) * 0.6 + sin(_phase * TAU * 2.0) * 0.3 + (randf() - 0.5) * 0.15
		if kind == "heli":
			s *= 0.5 + 0.5 * sin(_phase * TAU)
		_playback.push_frame(Vector2(s, s) * amp)
