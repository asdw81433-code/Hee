class_name PoliceOfficer
extends HumanoidBody
## A police officer on foot: runs at the player, grabs and cuffs them if they're
## slow, down or give up (stand still), punches back if attacked. Uses the full
## humanoid physics, so officers can be shoved, hit by cars and ragdolled too.

var wanted: Wanted
var mode: String = "chase"          ## chase / leave
var _hold: float = 0.0              ## time in contact with a slow / downed player
var _punch_cd: float = 0.0
var _anger: float = 0.0             ## raised when hit -> they fight back
var _leave_t: float = 0.0
var _shoot_cd: float = 1.0
var _gun: MeshInstance3D
var gender: int = 0
var _search_pt := Vector3.ZERO
var _search_t: float = 0.0


func _ready() -> void:
	add_to_group("police")
	collision_layer = 1 << 2
	collision_mask = 1 | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5) | (1 << 6)
	var ap := CharacterAppearance.new()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	gender = rng.randi() % 2
	ap.randomize_look(rng, gender, rng.randi_range(24, 50), "police")
	setup_humanoid(ap, 1)
	phys.strength = 0.75
	phys.balance_skill = 0.75
	phys.reaction_time = 0.12
	walk_speed = 1.4
	run_speed = 5.6
	sprint_speed = 6.4


func _physics_process(delta: float) -> void:
	_punch_cd = maxf(0.0, _punch_cd - delta)
	_anger = maxf(0.0, _anger - delta * 0.1)
	var player: PlayerController = wanted.world.player if wanted and wanted.world else null
	if player == null or not phys.has_control() or (injuries and injuries.unconscious > 0.0):
		move_dir = Vector3.ZERO
		desired_speed = 0.0
		super._physics_process(delta)
		return
	if mode == "leave" or wanted.stars == 0:
		_leave_t += delta
		move_dir = Vector3.ZERO
		desired_speed = 0.0
		if _leave_t > 20.0 and global_position.distance_to(player.global_position) > 40.0:
			queue_free()
		super._physics_process(delta)
		return
	var target := player.global_position
	if player.vehicle:
		target = player.vehicle.global_position
	# Officers only know where you are if someone on the force can see you;
	# otherwise they search around the last place you were seen.
	var spotted := wanted.seen_now or (global_position.distance_to(target) < 60.0 and _sees(target))
	if not spotted:
		_search_t -= delta
		if _search_t <= 0.0 or global_position.distance_to(_search_pt) < 2.0:
			_search_t = randf_range(3.0, 6.0)
			_search_pt = wanted.last_seen + Vector3(randf_range(-14.0, 14.0), 0, randf_range(-14.0, 14.0))
			if randf() < 0.4:
				say(Talk.line("cop_search", gender), 2.2)
		target = _search_pt
	var to := target - global_position
	to.y = 0.0
	var d := to.length()
	if spotted and d < 22.0 and randf() < 0.01:
		say(Talk.line("cop_stop" if d > 6.0 else "cop_hands", gender), 2.2)
	# 3+ stars: armed response
	if spotted and wanted.stars >= 3 and d > 4.0 and d < 35.0 and _sees(target):
		_ensure_gun()
		move_dir = Vector3.ZERO
		desired_speed = 0.0
		face_dir_override = to
		model.animator.set_hold("hold_aim_pistol")
		_shoot_cd -= delta
		if _shoot_cd <= 0.0:
			_shoot_cd = randf_range(0.6, 1.1)
			_shoot(player, d)
			if randf() < 0.15:
				say(Talk.line("cop_shoot", gender), 2.0)
		super._physics_process(delta)
		return
	model.animator.set_hold("none")
	move_dir = to.normalized() if d > 0.05 else Vector3.ZERO
	desired_speed = run_speed if d > 3.0 else (walk_speed if d > 1.2 else 0.0)
	face_dir_override = to
	if spotted and d < 1.5 and player.vehicle == null:
		var pspeed := Vector2(player.velocity.x, player.velocity.z).length()
		if player.is_down() or pspeed < 1.2:
			_hold += delta
			if _hold > 1.6:
				_hold = 0.0
				say(Talk.line("cop_arrest", gender), 2.5, true)
				wanted.arrest()
		else:
			_hold = maxf(0.0, _hold - delta)
		# fight back if the player has been hitting officers
		if _anger > 0.3 and _punch_cd <= 0.0:
			_punch(player)
	else:
		_hold = maxf(0.0, _hold - delta * 0.5)
	super._physics_process(delta)


func _punch(player: PlayerController) -> void:
	_punch_cd = 1.0
	model.animator.play_upper("punch_r")
	get_tree().create_timer(0.2).timeout.connect(func() -> void:
		if is_instance_valid(player) and player.global_position.distance_to(global_position) < 1.7:
			var dir := (player.global_position - global_position).normalized()
			var imp := ImpactData.create(player.global_position + Vector3(0, 1.3, 0), dir, 85.0, ImpactData.Source.PUNCH, self)
			imp.damage = 7.0
			player.receive_impact(imp))


func receive_impact(info: ImpactData) -> void:
	super.receive_impact(info)
	if info.instigator is PlayerController:
		_anger = 1.0
		if wanted:
			wanted.crime("assault_police", global_position, 2, true)



func _sees(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.5, 0), p + Vector3(0, 1.1, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _ensure_gun() -> void:
	if _gun and is_instance_valid(_gun):
		return
	var at := BoneAttachment3D.new()
	at.bone_name = "RightHand"
	model.skeleton.add_child(at)
	_gun = MeshInstance3D.new()
	_gun.mesh = WeaponMesh.build("pistol").mesh
	_gun.material_override = VehicleCore.mat("paint")
	at.add_child(_gun)


func _shoot(player: PlayerController, d: float) -> void:
	var aim := player.global_position + Vector3(0, 1.2, 0)
	if player.vehicle:
		aim = player.vehicle.global_position + Vector3(0, 1.0, 0)
	_gun.global_transform = Transform3D(Basis.looking_at((aim - _gun.global_position).normalized()), _gun.global_position)
	var muzzle: Vector3 = _gun.global_transform * (WeaponMesh.build("pistol").muzzle as Vector3)
	var pspeed := Vector2(player.velocity.x, player.velocity.z).length()
	var chance := clampf(0.7 - d * 0.015 - pspeed * 0.05, 0.12, 0.7)
	var hit := randf() < chance
	var end := aim if hit else aim + Vector3(randf_range(-1.5, 1.5), randf_range(-0.5, 1.2), randf_range(-1.5, 1.5))
	CombatFX.shot(self, muzzle, end, 1.0)
	if not hit:
		return
	var dir := (aim - muzzle).normalized()
	if player.vehicle and player.vehicle.has_method("bullet_at"):
		player.vehicle.bullet_at(aim, dir, 9.0)
		var core: VehicleCore = player.vehicle.get("core")
		if core and core.broken_glass_count() > 0 and randf() < 0.35:
			var imp2 := ImpactData.create(player.global_position + Vector3(0, 1.0, 0), dir, 40.0, ImpactData.Source.BULLET, self)
			imp2.damage = 8.0
			player.receive_impact(imp2)
		return
	var imp := ImpactData.create(aim, dir, 60.0, ImpactData.Source.BULLET, self)
	imp.damage = 9.0
	player.receive_impact(imp)
