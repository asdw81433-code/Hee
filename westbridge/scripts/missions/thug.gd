class_name Thug
extends HumanoidBody
## A hostile NPC for missions: walks up and fights the player with punches until
## knocked out. Full humanoid physics + injuries (you can use fists, bat or guns).

var target: Node3D
var _cd: float = 0.0
var down: bool = false


func _ready() -> void:
	add_to_group("thug")
	collision_layer = 1 << 2
	collision_mask = 1 | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5) | (1 << 6)
	var ap := CharacterAppearance.new()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	ap.randomize_look(rng, 0, rng.randi_range(20, 40))
	setup_humanoid(ap, 1)
	phys.strength = 0.65
	run_speed = 5.0
	injuries.knocked_out.connect(func(_b: Node) -> void: down = true)


func _physics_process(delta: float) -> void:
	_cd = maxf(0.0, _cd - delta)
	if down or target == null or not is_instance_valid(target) or not phys.has_control():
		move_dir = Vector3.ZERO
		desired_speed = 0.0
		super._physics_process(delta)
		return
	var to := target.global_position - global_position
	to.y = 0.0
	var d := to.length()
	move_dir = to.normalized() if d > 1.1 else Vector3.ZERO
	desired_speed = run_speed if d > 3.0 else walk_speed
	face_dir_override = to
	if d < 1.5 and _cd <= 0.0:
		_cd = randf_range(0.8, 1.4)
		model.animator.play_upper("punch_l" if randf() < 0.5 else "punch_r")
		get_tree().create_timer(0.2).timeout.connect(func() -> void:
			if is_instance_valid(target) and target is HumanoidBody and target.global_position.distance_to(global_position) < 1.7:
				var dir := (target.global_position - global_position).normalized()
				var imp := ImpactData.create(target.global_position + Vector3(0, 1.3, 0), dir, 80.0, ImpactData.Source.PUNCH, self)
				imp.damage = 6.0
				(target as HumanoidBody).receive_impact(imp))
	super._physics_process(delta)
