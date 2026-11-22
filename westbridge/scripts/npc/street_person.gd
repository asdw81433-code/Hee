class_name StreetPerson
extends HumanoidBody
## Someone who stepped out of a car:
##  - drivers after a crash: walk up to the other driver (or the player's car), argue
##    in Thai, sometimes it turns into a fist fight, then they calm down, walk back,
##    get in and drive on
##  - people pulled out of their car by the player: run away shouting for help, or
##    (if they're the type) fight to get it back
## They never just vanish: they get back into their car, or walk off and are only
## removed once nobody can see them.

var mode: String = "argue"        ## argue / fight / flee / return / leave / down
var opponent: Node3D              ## the other driver (StreetPerson) or the player
var car: Car                      ## their car (to get back into)
var driver: TrafficDriver         ## the car's AI, waiting for them
var gender: int = 0
var aggression: float = 0.4
var bravery: float = 0.5
var blamer: bool = true           ## starts the shouting
var timer: float = 16.0
var rng := RandomNumberGenerator.new()
var appearance_in: CharacterAppearance
var _say_t: float = 0.4
var _cd: float = 0.0
var _life: float = 0.0
var _away := Vector3.ZERO


static func spawn(parent: Node, ap: CharacterAppearance, pos: Vector3, yaw: float, p_rng: RandomNumberGenerator) -> StreetPerson:
	var sp := StreetPerson.new()
	sp.appearance_in = ap
	sp.rng.seed = p_rng.randi()
	sp.gender = 1 if ap.gender == CharacterAppearance.Gender.FEMALE else 0
	sp.aggression = sp.rng.randf_range(0.1, 1.0)
	sp.bravery = sp.rng.randf_range(0.1, 1.0)
	parent.add_child(sp)
	sp.global_position = pos
	sp.rotation.y = yaw
	return sp


func _ready() -> void:
	add_to_group("street_person")
	collision_layer = 1 << 2
	collision_mask = 1 | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5) | (1 << 6)
	setup_humanoid(appearance_in, 1)
	phys.strength = 0.35 + aggression * 0.35
	run_speed = 4.6
	injuries.knocked_out.connect(func(_b: Node) -> void:
		mode = "down")


func _line(key: String) -> String:
	return Talk.line(key, gender, {}, rng)


func _target_body() -> Node3D:
	if opponent == null or not is_instance_valid(opponent):
		return null
	# the player sitting in a car: shout at the car
	if opponent is PlayerController and (opponent as PlayerController).vehicle != null:
		return (opponent as PlayerController).vehicle as Node3D
	return opponent


func receive_impact(info: ImpactData) -> void:
	super(info)
	if mode == "down":
		return
	if info.instigator != null and info.instigator != self and info.source in [ImpactData.Source.PUNCH, ImpactData.Source.KICK, ImpactData.Source.BULLET, ImpactData.Source.OBJECT]:
		var hitter := info.instigator as Node3D
		say(_line("pain"), 1.6, true)
		if info.source == ImpactData.Source.BULLET or bravery < 0.45:
			mode = "flee"
			timer = 14.0
			_away = (global_position - hitter.global_position) if hitter else -global_basis.z
		else:
			opponent = hitter
			mode = "fight"
			timer = 14.0


func _physics_process(delta: float) -> void:
	_life += delta
	_cd = maxf(0.0, _cd - delta)
	_say_t -= delta
	timer -= delta
	if mode == "down" and phys.has_control() and not is_down() and (injuries == null or injuries.unconscious <= 0.0):
		mode = "leave"           # came to: stagger off
		_away = -global_basis.z
	if mode == "down" or not phys.has_control():
		move_dir = Vector3.ZERO
		desired_speed = 0.0
		super._physics_process(delta)
		_cleanup_if_unseen(60.0, 30.0)
		return
	match mode:
		"argue":
			_argue()
		"fight":
			_fight()
		"flee":
			var away := _away
			away.y = 0.0
			move_dir = away.normalized() if away.length() > 0.1 else -global_basis.z
			desired_speed = run_speed
			face_dir_override = Vector3.ZERO
			if _say_t <= 0.0:
				_say_t = rng.randf_range(2.5, 4.0)
				say(_line("carjacked_flee" if driver == null else "panic"), 2.4)
			if timer <= 0.0:
				mode = "leave"
		"return":
			_go_back()
		"leave":
			if _away.length() < 0.1:
				_away = -global_basis.z
			move_dir = Vector3(_away.x, 0, _away.z).normalized()
			desired_speed = walk_speed
			face_dir_override = Vector3.ZERO
			model.animator.set_hold("hold_pockets")
			_cleanup_if_unseen(30.0, 0.0)
	super._physics_process(delta)


func _argue() -> void:
	var tgt := _target_body()
	if tgt == null:
		mode = "return"
		timer = 25.0
		return
	var to := tgt.global_position - global_position
	to.y = 0.0
	var keep := 2.0 if tgt is HumanoidBody else 2.8
	move_dir = to.normalized() if to.length() > keep else Vector3.ZERO
	desired_speed = walk_speed if to.length() < 8.0 else jog_speed
	face_dir_override = to
	if tgt is HumanoidBody:
		model.rig.look_target = (tgt as HumanoidBody).head_position()
		model.rig.look_weight = 1.0
	if _say_t <= 0.0 and to.length() < 6.0:
		_say_t = rng.randf_range(2.6, 3.8)
		var key := "crash_blame"
		if opponent is PlayerController:
			key = ["crash_player_car", "crash_blame", "crash_money", "crash_threat"][rng.randi() % 4]
		elif not blamer or _life > 6.0:
			key = ["crash_reply", "crash_money", "crash_threat", "crash_blame"][rng.randi() % 4]
		say(_line(key), 2.6)
		if not model.animator.is_upper_busy():
			model.animator.play_upper(["angry", "point", "angry"][rng.randi() % 3])
	if timer <= 0.0:
		# It either blows over or turns into a fight.
		var other_aggr: float = (opponent as StreetPerson).aggression if opponent is StreetPerson else 0.5
		if aggression > 0.72 and other_aggr > 0.5 and rng.randf() < 0.6 and tgt is HumanoidBody:
			mode = "fight"
			timer = rng.randf_range(8.0, 14.0)
			say(_line("crash_threat"), 2.0, true)
			if opponent is StreetPerson and (opponent as StreetPerson).mode == "argue":
				(opponent as StreetPerson).mode = "fight"
				(opponent as StreetPerson).timer = timer
				(opponent as StreetPerson).opponent = self
		else:
			say(_line("crash_calm"), 2.6, true)
			mode = "return"
			timer = 25.0


func _fight() -> void:
	var tgt := _target_body()
	if tgt == null or not (tgt is HumanoidBody) or (tgt as HumanoidBody).is_down() or timer <= 0.0:
		say(_line("walk_off"), 2.0, true)
		mode = "return"
		timer = 25.0
		return
	var to := tgt.global_position - global_position
	to.y = 0.0
	var d := to.length()
	move_dir = to.normalized() if d > 1.1 else Vector3.ZERO
	desired_speed = run_speed if d > 3.0 else walk_speed
	face_dir_override = to
	if d < 1.5 and _cd <= 0.0:
		_cd = rng.randf_range(0.8, 1.5)
		model.animator.play_upper("punch_l" if rng.randf() < 0.5 else "punch_r")
		var victim := tgt as HumanoidBody
		get_tree().create_timer(0.2).timeout.connect(func() -> void:
			if is_instance_valid(victim) and is_instance_valid(self) and victim.global_position.distance_to(global_position) < 1.7:
				var dir := (victim.global_position - global_position).normalized()
				var imp := ImpactData.create(victim.global_position + Vector3(0, 1.3, 0), dir, 55.0 + aggression * 35.0, ImpactData.Source.PUNCH, self)
				imp.damage = 4.0 + aggression * 4.0
				victim.receive_impact(imp)
				EventBus.world_event.emit({"type": "assault", "position": victim.global_position, "radius": 25.0, "severity": 0.4,
					"instigator": self, "victim": victim, "time": GameTime.total_minutes}))
	elif _say_t <= 0.0:
		_say_t = rng.randf_range(2.0, 3.0)
		say(_line("crash_threat"), 1.8)


## Walk back to the driver's door and get in (the car drives on).
func _go_back() -> void:
	if car == null or not is_instance_valid(car) or driver == null or not is_instance_valid(driver) or car.core.wrecked or car.global_basis.y.y < 0.5:
		mode = "leave"
		_away = -global_basis.z
		return
	var door := car.global_transform * (car.core.parts.seat as Vector3 + Vector3(-1.4, 0, 0))
	var to := door - global_position
	to.y = 0.0
	if to.length() > 45.0:
		mode = "leave"
		return
	move_dir = to.normalized() if to.length() > 0.8 else Vector3.ZERO
	desired_speed = walk_speed if to.length() < 10.0 else jog_speed
	face_dir_override = to
	model.animator.set_hold("none")
	# blocked on the way (the other car, a wall): after a while just climb in if close
	if to.length() < 1.2 or (timer <= 0.0 and to.length() < 6.0):
		driver.resume(appearance_in)
		queue_free()
	elif timer <= -20.0:
		mode = "leave"


## Remove only when off-screen and away from the player (or after a long time).
func _cleanup_if_unseen(min_dist: float, min_age: float) -> void:
	if _life < min_age:
		return
	var w := Game.current_world
	var pp: Vector3 = (w.player as Node3D).global_position if w and w.get("player") else Vector3.ZERO
	if global_position.distance_to(pp) > min_dist and not Game.in_view(global_position, 200.0):
		queue_free()
	elif _life > 240.0 and global_position.distance_to(pp) > 120.0:
		queue_free()
