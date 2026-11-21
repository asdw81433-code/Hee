class_name CombatFX
extends RefCounted
## Muzzle flash, tracers, impact sparks / dust, bullet holes, gunshot sounds
## (sounds are synthesized once: noise burst + low thump).

const MAX_HOLES := 50
static var _holes: Array = []
static var _sounds: Dictionary = {}
static var _hole_mat: StandardMaterial3D
static var _flash_mat: StandardMaterial3D
static var _tracer_mat: StandardMaterial3D
static var _spark_mat: StandardMaterial3D


static func _mat(kind: String) -> StandardMaterial3D:
	match kind:
		"hole":
			if _hole_mat == null:
				_hole_mat = StandardMaterial3D.new()
				_hole_mat.albedo_color = Color(0.05, 0.05, 0.05, 0.9)
				_hole_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				_hole_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			return _hole_mat
		"flash":
			if _flash_mat == null:
				_flash_mat = StandardMaterial3D.new()
				_flash_mat.albedo_color = Color(1.0, 0.8, 0.4, 0.95)
				_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				_flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			return _flash_mat
		"tracer":
			if _tracer_mat == null:
				_tracer_mat = StandardMaterial3D.new()
				_tracer_mat.albedo_color = Color(1.0, 0.9, 0.6, 0.6)
				_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				_tracer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				_tracer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			return _tracer_mat
	if _spark_mat == null:
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.albedo_color = Color(1.0, 0.75, 0.35)
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _spark_mat


static func gunshot_stream(pitch: float) -> AudioStreamWAV:
	var key := snappedf(pitch, 0.05)
	if _sounds.has(key):
		return _sounds[key]
	var rate := 22050
	var n := int(rate * 0.45)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(key * 1000)
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		lp += (noise - lp) * clampf(0.35 * pitch, 0.05, 0.9)
		var crack := noise * exp(-t * 60.0)
		var body := lp * exp(-t * 9.0 / pitch)
		var thump := sin(TAU * 55.0 * pitch * t) * exp(-t * 14.0)
		var v := clampf(crack * 0.5 + body * 0.9 + thump * 0.6, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = data
	_sounds[key] = s
	return s


static func shot(root: Node, muzzle: Vector3, hit: Vector3, pitch: float) -> void:
	if root == null or not root.is_inside_tree():
		return
	var tree := root.get_tree()
	var scene := tree.current_scene
	# flash + light
	var fl := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.28, 0.28)
	fl.mesh = qm
	fl.material_override = _mat("flash")
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(fl)
	fl.global_position = muzzle
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.75, 0.4)
	lt.light_energy = 2.5
	lt.omni_range = 5.0
	scene.add_child(lt)
	lt.global_position = muzzle
	tree.create_timer(0.05, false).timeout.connect(func() -> void:
		fl.queue_free()
		lt.queue_free())
	# tracer
	var len := muzzle.distance_to(hit)
	if len > 1.0:
		var tr := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.012, 0.012, minf(len, 6.0))
		tr.mesh = bm
		tr.material_override = _mat("tracer")
		tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene.add_child(tr)
		var mid := muzzle.lerp(hit, clampf(3.0 / len, 0.0, 0.5))
		tr.look_at_from_position(mid, hit, Vector3.UP if absf((hit - muzzle).normalized().y) < 0.99 else Vector3.RIGHT)
		tree.create_timer(0.04, false).timeout.connect(tr.queue_free)
	# sound
	var ap := AudioStreamPlayer3D.new()
	ap.stream = gunshot_stream(pitch)
	ap.unit_size = 14.0
	ap.max_db = 3.0
	ap.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	scene.add_child(ap)
	ap.global_position = muzzle
	ap.play()
	ap.finished.connect(ap.queue_free)


## Sparks and a hole where a bullet hits something solid.
static func impact(root: Node, at: Vector3, normal: Vector3, metal: bool) -> void:
	if root == null or not root.is_inside_tree():
		return
	var scene := root.get_tree().current_scene
	var p := CPUParticles3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.02, 0.02, 0.02)
	bm.material = _mat("spark") if metal else null
	p.mesh = bm
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 10
	p.lifetime = 0.4
	p.direction = normal
	p.spread = 40.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -9.8, 0)
	p.color = Color(1, 0.8, 0.4) if metal else Color(0.55, 0.52, 0.48)
	scene.add_child(p)
	p.global_position = at + normal * 0.02
	p.emitting = true
	root.get_tree().create_timer(0.8, false).timeout.connect(p.queue_free)
	if not metal:
		var h := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.07, 0.07)
		h.mesh = qm
		h.material_override = _mat("hole")
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene.add_child(h)
		var n := normal.normalized()
		var x := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		h.global_transform = Transform3D(Basis(x, n.cross(x), n), at + n * 0.01)
		_holes.append(h)
		while _holes.size() > MAX_HOLES:
			var old: Variant = _holes.pop_front()
			if is_instance_valid(old):
				(old as Node).queue_free()
