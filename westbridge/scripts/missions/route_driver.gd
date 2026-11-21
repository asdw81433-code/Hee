class_name RouteDriver
extends Node
## AI for race opponents and fleeing cars: follows a list of points at speed (pure
## pursuit), ignores traffic lights. mode "race" = checkpoints in order; "flee" =
## keeps picking far-away road routes, away from the player.

var car: Car
var traffic: Traffic
var points: Array = []
var index: int = 0
var mode: String = "race"
var top_speed: float = 30.0
var finished: bool = false
var world: Node
var _stuck: float = 0.0
var _reverse: float = 0.0
var model: CharacterModel
var target: Node3D = null              ## mode "chase": follow this node


func _ready() -> void:
	var ap := CharacterAppearance.new()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	ap.randomize_look(rng, rng.randi() % 2, rng.randi_range(20, 45))
	model = CharacterModel.new()
	model.build(ap, 1)
	car.core.add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP, PI), (car.core.parts.seat as Vector3) - Vector3(0, 0.46, -0.05))
	model.animator.set_state("sit")
	model.animator.set_hold("hold_steer")


func _physics_process(delta: float) -> void:
	if car == null or car.driver != self or car.core.wrecked or finished:
		if car and car.driver == self:
			car.controls.throttle = 0.0
			car.controls.brake = 1.0
		return
	if mode == "chase":
		if target == null or not is_instance_valid(target):
			finished = true
			return
		points = [target.global_position]
		index = 0
	if points.is_empty() or index >= points.size():
		if mode == "flee":
			_new_flee_route()
		else:
			finished = true
		return
	var aim: Vector3 = points[index]
	var d := car.global_position.distance_to(aim)
	if d < (14.0 if mode == "race" else 12.0):
		index += 1
	var fs := car.forward_speed()
	var local := car.global_transform.affine_inverse() * aim
	var ang := atan2(-local.x, -local.z)
	var want := top_speed * clampf(1.2 - absf(ang) * 1.1, 0.3, 1.0)
	if absf(fs) < 1.0 and want > 4.0:
		_stuck += delta
	else:
		_stuck = maxf(0.0, _stuck - delta)
	if _stuck > 1.6:
		_reverse = 1.2
		_stuck = 0.0
	var c := car.controls
	if _reverse > 0.0:
		_reverse -= delta
		c.throttle = -0.8
		c.brake = 0.0
		c.steer = -signf(ang)
		return
	c.steer = clampf(ang / 0.45, -1.0, 1.0)
	var err := want - fs
	c.throttle = clampf(err * 0.35, -1.0, 1.0) if err > 0.0 else 0.0
	c.brake = clampf(-err * 0.15, 0.0, 1.0) if err < -2.0 else 0.0


func _new_flee_route() -> void:
	var pp: Vector3 = world.player.global_position if world and world.player else car.global_position
	var best: Vector3 = car.global_position
	var bd := -1.0
	for k in 8:
		var e: Dictionary = traffic.edges[randi() % traffic.edges.size()]
		var p: Vector3 = traffic.nodes[e.a]
		var dd := p.distance_to(pp)
		if dd > bd and p.distance_to(car.global_position) < 400.0:
			bd = dd
			best = p
	points = []
	for k in traffic.route(car.global_position, best):
		points.append(traffic.nodes[k])
	index = 0


func eject() -> void:
	if model and is_instance_valid(model):
		model.queue_free()
	if car and car.driver == self:
		car.driver = null
	queue_free()
