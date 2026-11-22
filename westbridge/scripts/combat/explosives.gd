class_name Explosives
extends RefCounted
## Explosions (grenades, rockets, car bombs) and fire (molotovs): fireball, flash,
## smoke, shock wave, sound, camera shake; people are thrown (ragdoll + injuries),
## vehicles are dented, set on fire and can chain-explode. Everyone nearby panics.


static func _particles(root: Node, pos: Vector3, kind: String, color: Color, amount: int, life: float, speed: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	qm.material = VehicleCore.mat(kind)
	p.mesh = qm
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3(0, 2.0 if kind == "smoke" else -1.0, 0)
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.scale_amount_min = 0.6
	p.scale_amount_max = 2.2
	p.color = color
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	root.get_tree().create_timer(life + 0.5, false).timeout.connect(p.queue_free)
	return p


static func _boom_sound(root: Node, pos: Vector3, pitch: float) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = CombatFX.gunshot_stream(0.3 * pitch)
	a.unit_size = 30.0
	a.max_db = 6.0
	a.volume_db = 6.0
	a.pitch_scale = 0.5
	root.add_child(a)
	a.global_position = pos
	a.play()
	a.finished.connect(a.queue_free)


## A blast at `pos`: radius in metres, damage at the centre.
static func explode(root: Node, pos: Vector3, radius: float, damage: float, instigator: Node) -> void:
	if root == null or not root.is_inside_tree():
		return
	var tree := root.get_tree()
	_particles(root, pos, "fire", Color(1.0, 0.65, 0.25, 1.0), 60, 0.8, 9.0, 1.4)
	_particles(root, pos + Vector3(0, 0.5, 0), "smoke", Color(0.18, 0.17, 0.16, 0.75), 40, 3.2, 4.0, 2.2)
	_particles(root, pos, "fire", Color(1.0, 0.9, 0.5, 1.0), 30, 0.35, 16.0, 0.5)
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.62, 0.28)
	lt.light_energy = 14.0
	lt.omni_range = radius * 3.0
	root.add_child(lt)
	lt.global_position = pos + Vector3(0, 1.5, 0)
	var tw := lt.create_tween()
	tw.tween_property(lt, "light_energy", 0.0, 0.9)
	tw.tween_callback(lt.queue_free)
	# shock-wave ball
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	ball.mesh = sm
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(1.0, 0.7, 0.35, 0.55)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ball.material_override = bm
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ball)
	ball.global_position = pos
	var tw2 := ball.create_tween()
	tw2.set_parallel(true)
	tw2.tween_property(ball, "scale", Vector3.ONE * radius * 1.6, 0.35)
	tw2.tween_property(bm, "albedo_color:a", 0.0, 0.35)
	tw2.chain().tween_callback(ball.queue_free)
	_boom_sound(root, pos, 1.0)
	# scorch mark
	var scorch := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 0.7, radius * 0.7)
	scorch.mesh = pm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.05, 0.05, 0.05, 0.75)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	scorch.material_override = smat
	root.add_child(scorch)
	scorch.global_position = Vector3(pos.x, maxf(CityMap.ground_y(pos.x, pos.z), CityMap.road_height_at(pos.x, pos.z)) + 0.03, pos.z)
	tree.create_timer(40.0, false).timeout.connect(scorch.queue_free)
	# people
	for n in tree.get_nodes_in_group("humanoid"):
		var hb := n as HumanoidBody
		if hb == null or not hb.is_inside_tree():
			continue
		var d := hb.global_position.distance_to(pos)
		if d > radius:
			continue
		var k := 1.0 - d / radius
		var dir := (hb.global_position - pos + Vector3(0, 1.2, 0)).normalized()
		var imp := ImpactData.create(hb.global_position + Vector3(0, 0.9, 0), dir, 350.0 + 1300.0 * k, ImpactData.Source.EXPLOSION, instigator)
		imp.damage = damage * k * k + 6.0
		hb.receive_impact(imp)
		if hb.has_method("say") and k < 0.7:
			hb.say(Talk.line("panic", 0), 2.0, true)
		if instigator is PlayerController and hb != instigator:
			EventBus.world_event.emit({"type": "assault", "position": hb.global_position, "radius": 40.0, "severity": 1.0, "instigator": instigator, "victim": hb, "time": GameTime.total_minutes})
	# vehicles
	for v in tree.get_nodes_in_group("vehicle"):
		var vn := v as Node3D
		if vn == null or vn.get("core") == null:
			continue
		var d2 := vn.global_position.distance_to(pos)
		if d2 > radius * 1.3:
			continue
		var k2 := 1.0 - d2 / (radius * 1.3)
		var vc: VehicleCore = vn.get("core")
		var away := (vn.global_position - pos).normalized()
		vc.damage_at(vn.global_position + Vector3(0, 0.8, 0) - away * 1.2, away, 10.0 + 22.0 * k2)
		vc.apply_health_damage(damage * 0.9 * k2)
		for gk in vc.glass.keys():
			if k2 > 0.3:
				vc.break_glass(gk)
		if vn is RigidBody3D:
			var rb := vn as RigidBody3D
			rb.apply_impulse((away + Vector3(0, 0.9, 0)) * rb.mass * 7.0 * k2, Vector3(randf() - 0.5, 0, randf() - 0.5))
	# camera shake
	var w := Game.current_world
	if w and w.get("cam"):
		var cd: float = (w.cam as Node3D).global_position.distance_to(pos)
		w.cam.add_trauma(clampf(1.2 - cd / (radius * 6.0), 0.0, 1.0))
	EventBus.world_event.emit({"type": "explosion", "position": pos, "radius": 70.0, "severity": 1.0, "instigator": instigator, "time": GameTime.total_minutes})


## Burning puddle (molotov): flames for `seconds`; people inside get burned and
## run, cars catch fire.
static func fire_pool(root: Node, pos: Vector3, radius: float, seconds: float, instigator: Node) -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	holder.global_position = Vector3(pos.x, maxf(CityMap.ground_y(pos.x, pos.z), CityMap.road_height_at(pos.x, pos.z)) + 0.05, pos.z)
	var p := CPUParticles3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 0.9)
	qm.material = VehicleCore.mat("fire")
	p.mesh = qm
	p.amount = 70
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 15.0
	p.gravity = Vector3(0, 2.5, 0)
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 2.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.8
	p.color = Color(1.0, 0.55, 0.15, 0.95)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius * 0.6
	holder.add_child(p)
	p.emitting = true
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.55, 0.2)
	lt.light_energy = 4.0
	lt.omni_range = radius * 3.5
	lt.position = Vector3(0, 1.2, 0)
	holder.add_child(lt)
	_boom_sound(root, pos, 2.2)
	var t := Timer.new()
	t.wait_time = 0.3
	t.autostart = true
	holder.add_child(t)
	var life := [seconds]
	t.timeout.connect(func() -> void:
		life[0] -= 0.3
		lt.light_energy = 3.0 + randf() * 2.5
		if life[0] <= 0.0:
			p.emitting = false
			holder.get_tree().create_timer(1.0, false).timeout.connect(holder.queue_free)
			t.stop()
			return
		var c := holder.global_position
		for n in holder.get_tree().get_nodes_in_group("humanoid"):
			var hb := n as HumanoidBody
			if hb == null or hb.global_position.distance_to(c) > radius:
				continue
			var dir := (hb.global_position - c + Vector3(0, 0.5, 0)).normalized()
			var imp := ImpactData.create(hb.global_position + Vector3(0, 1.0, 0), dir, 60.0, ImpactData.Source.EXPLOSION, instigator)
			imp.damage = 4.0
			hb.receive_impact(imp)
			if hb.has_method("say"):
				hb.say("ไฟไหม้! ร้อน!!", 1.5)
		for v in holder.get_tree().get_nodes_in_group("vehicle"):
			var vn := v as Node3D
			if vn and vn.get("core") and vn.global_position.distance_to(c) < radius + 1.5:
				(vn.get("core") as VehicleCore).apply_health_damage(3.5))
	EventBus.world_event.emit({"type": "explosion", "position": pos, "radius": 40.0, "severity": 0.7, "instigator": instigator, "time": GameTime.total_minutes})
