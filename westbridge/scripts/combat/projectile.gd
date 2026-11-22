class_name Projectile
extends RigidBody3D
## Thrown / launched explosives with real physics: grenades bounce and go off after
## their fuse, molotovs shatter into a fire pool on impact, rockets fly straight
## (slight drop) with a smoke trail and explode on contact.

var kind: String = "grenade"        ## grenade / molotov / rocket
var def: Dictionary = {}
var instigator: Node
var fuse: float = 2.6
var _age: float = 0.0
var _done: bool = false
var _trail: CPUParticles3D


static func launch(root: Node, p_kind: String, from: Vector3, velocity: Vector3, p_def: Dictionary, who: Node) -> Projectile:
	var pr := Projectile.new()
	pr.kind = p_kind
	pr.def = p_def
	pr.instigator = who
	pr.fuse = float(p_def.get("fuse", 2.6))
	root.add_child(pr)
	pr.global_position = from
	pr.linear_velocity = velocity
	if p_kind == "rocket":
		pr.look_at(from + velocity, Vector3.UP)
	else:
		pr.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-4, 4), randf_range(-8, 8))
	return pr


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | (1 << 1) | (1 << 2) | (1 << 5)
	mass = 0.6 if kind != "rocket" else 4.0
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	gravity_scale = 0.04 if kind == "rocket" else 1.0
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.09 if kind != "rocket" else 0.12
	cs.shape = sh
	add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.35 if kind == "grenade" else 0.0
	pm.friction = 0.8
	physics_material_override = pm
	var mi := MeshInstance3D.new()
	mi.mesh = WeaponMesh.build(kind).mesh
	mi.material_override = VehicleCore.mat("paint")
	add_child(mi)
	if kind == "rocket":
		_trail = CPUParticles3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.5, 0.5)
		qm.material = VehicleCore.mat("smoke")
		_trail.mesh = qm
		_trail.amount = 40
		_trail.lifetime = 1.2
		_trail.gravity = Vector3(0, 0.6, 0)
		_trail.initial_velocity_max = 0.4
		_trail.scale_amount_max = 1.6
		_trail.color = Color(0.85, 0.85, 0.85, 0.6)
		_trail.local_coords = false
		_trail.position = Vector3(0, 0, 0.45)
		add_child(_trail)
		var fl := OmniLight3D.new()
		fl.light_color = Color(1.0, 0.6, 0.3)
		fl.light_energy = 2.0
		fl.omni_range = 5.0
		fl.position = Vector3(0, 0, 0.5)
		add_child(fl)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	_age += delta
	if _done:
		return
	match kind:
		"grenade":
			fuse -= delta
			if fuse <= 0.0:
				_boom()
		"rocket":
			if linear_velocity.length() > 1.0:
				look_at(global_position + linear_velocity, Vector3.UP)
			if _age > 6.0:
				_boom()
		"molotov":
			if _age > 8.0:
				_shatter()
	if global_position.y < CityMap.water_level_at(global_position.x, global_position.z) and CityMap.is_water(global_position.x, global_position.z):
		if kind == "grenade":
			pass    # goes off under water a bit later (fuse)
		else:
			_done = true
			queue_free()


func _on_body_entered(b: Node) -> void:
	if _done or (b == instigator and _age < 0.3):
		return
	match kind:
		"rocket":
			_boom()
		"molotov":
			_shatter()


func _boom() -> void:
	if _done:
		return
	_done = true
	Explosives.explode(get_parent(), global_position, float(def.get("radius", 8.0)), float(def.get("damage", 120.0)), instigator)
	queue_free()


func _shatter() -> void:
	if _done:
		return
	_done = true
	Explosives.fire_pool(get_parent(), global_position, float(def.get("radius", 4.5)), 9.0, instigator)
	queue_free()
