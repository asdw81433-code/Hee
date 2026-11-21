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


func _ready() -> void:
	add_to_group("police")
	collision_layer = 1 << 2
	collision_mask = 1 | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5) | (1 << 6)
	var ap := CharacterAppearance.new()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	ap.randomize_look(rng, rng.randi() % 2, rng.randi_range(24, 50), "police")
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
	var to := target - global_position
	to.y = 0.0
	var d := to.length()
	move_dir = to.normalized() if d > 0.05 else Vector3.ZERO
	desired_speed = run_speed if d > 3.0 else (walk_speed if d > 1.2 else 0.0)
	face_dir_override = to
	if d < 1.5 and player.vehicle == null:
		var pspeed := Vector2(player.velocity.x, player.velocity.z).length()
		if player.is_down() or pspeed < 1.2:
			_hold += delta
			if _hold > 1.6:
				_hold = 0.0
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
