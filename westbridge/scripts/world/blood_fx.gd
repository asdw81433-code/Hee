class_name BloodFX
extends RefCounted
## Blood visuals (can be switched off in Settings -> Gameplay -> Blood):
##  - burst: droplets spraying from the hit point
##  - drip: drops falling from a bleeding wound + small splats on the ground
##  - pool: a spreading pool under someone lying down after a heavy injury
## Splats are flat alpha quads on the ground (work on every renderer), pooled (max 60).

const MAX_SPLATS := 60

static var _splats: Array = []
static var _tex: Texture2D
static var _mat: StandardMaterial3D
static var _drop_mat: StandardMaterial3D


static func enabled() -> bool:
	return bool(Settings.get_value("blood", true))


static func _splat_texture() -> Texture2D:
	if _tex:
		return _tex
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var blobs: Array = [[64.0, 64.0, 34.0]]
	for k in 14:
		var a := rng.randf() * TAU
		var d := rng.randf_range(20.0, 52.0)
		blobs.append([64.0 + cos(a) * d, 64.0 + sin(a) * d, rng.randf_range(4.0, 12.0)])
	for y in n:
		for x in n:
			var v := 0.0
			for b in blobs:
				var dd := Vector2(x - float(b[0]), y - float(b[1])).length() / float(b[2])
				v = maxf(v, 1.0 - dd)
			if v > 0.0:
				var a2 := clampf(v * 3.0, 0.0, 1.0)
				img.set_pixel(x, y, Color(0.35 + 0.15 * v, 0.02, 0.03, a2 * 0.92))
	img.generate_mipmaps()
	_tex = ImageTexture.create_from_image(img)
	return _tex


static func _splat_material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_texture = _splat_texture()
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.roughness = 0.25
		_mat.metallic_specular = 0.8
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat


static func _droplet_material() -> StandardMaterial3D:
	if _drop_mat == null:
		_drop_mat = StandardMaterial3D.new()
		_drop_mat.albedo_color = Color(0.45, 0.02, 0.03)
		_drop_mat.roughness = 0.3
	return _drop_mat


static func burst(around: Node3D, at: Vector3, dir: Vector3, damage: float) -> void:
	if not enabled() or damage < 6.0 or around == null or not around.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.018
	sm.height = 0.036
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = _droplet_material()
	p.mesh = sm
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = int(clampf(damage * 1.2, 10, 60))
	p.lifetime = 0.9
	p.direction = (dir + Vector3(0, 0.5, 0)).normalized()
	p.spread = 35.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 2.5 + damage * 0.05
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	around.get_tree().current_scene.add_child(p)
	p.global_position = at
	p.emitting = true
	around.get_tree().create_timer(1.2, false).timeout.connect(p.queue_free)
	# where it lands
	var ground := at + Vector3(dir.x, 0, dir.z).normalized() * clampf(damage * 0.03, 0.3, 1.2)
	splat(around, ground, clampf(0.25 + damage * 0.012, 0.3, 1.0))


static func drip(body: Node3D, part: String, rate: float) -> void:
	if not enabled() or body == null or not body.is_inside_tree():
		return
	var h := {"head": 1.5, "torso": 1.1, "arm_l": 1.0, "arm_r": 1.0, "legs": 0.5}.get(part, 1.0) as float
	var at := body.global_position + Vector3(randf_range(-0.12, 0.12), h, randf_range(-0.12, 0.12))
	splat(body, Vector3(at.x, body.global_position.y, at.z), clampf(0.12 + rate * 0.08, 0.12, 0.4))


## A flat blood mark on whatever is under `at`.
static func splat(around: Node3D, at: Vector3, size: float) -> MeshInstance3D:
	if not enabled() or around == null or not around.is_inside_tree():
		return null
	var space := around.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 1.2, 0), at + Vector3(0, -3.0, 0), 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return null
	var n: Vector3 = hit.normal
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	qm.orientation = PlaneMesh.FACE_Y
	mi.mesh = qm
	mi.material_override = _splat_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	around.get_tree().current_scene.add_child(mi)
	var up := n.normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var basis := Basis(x, up, x.cross(up)).rotated(up, randf() * TAU)
	mi.global_transform = Transform3D(basis, (hit.position as Vector3) + up * 0.012)
	_splats.append(mi)
	while _splats.size() > MAX_SPLATS:
		var old: Variant = _splats.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()
	return mi


## A pool that slowly spreads under someone lying injured.
static func pool(around: Node3D, at: Vector3, final_size: float) -> void:
	var mi := splat(around, at, 0.2)
	if mi == null:
		return
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * (final_size / 0.2), 6.0).set_ease(Tween.EASE_OUT)
