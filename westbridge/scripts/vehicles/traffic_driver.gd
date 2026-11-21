class_name TrafficDriver
extends Node
## AI driver of one traffic car: pure-pursuit steering along its lane, speed control,
## stop lines + lights, obstacle braking, reactions to crashes. Also owns the visible
## driver model (a real character from the asset library, seated).

var traffic: Traffic
var car: Car
var from: Vector2i
var to: Vector2i
var next: Vector2i
var kind: String = "street"
var next_kind: String = "street"
var rng := RandomNumberGenerator.new()
var stuck_time: float = 0.0
var blocked_time: float = 0.0
var stunned: float = 0.0
var model: CharacterModel
var _last_health: float = 100.0
var _turn_t: float = -1.0           ## >= 0 while crossing an intersection
var state: String = "drive"         ## drive / wait_light / blocked / turning / stunned / abandoned


func _ready() -> void:
	_pick_next()
	_last_health = car.core.health
	# the driver you can see through the windscreen
	var ap := CharacterAppearance.new()
	ap.randomize_look(rng, rng.randi() % 2, rng.randi_range(19, 70))
	model = CharacterModel.new()
	model.build(ap, 1)
	car.core.add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP, PI), (car.core.parts.seat as Vector3) - Vector3(0, 0.46, -0.05))
	model.animator.set_state("sit")
	model.animator.set_hold("hold_steer")


func _pick_next() -> void:
	var opts: Array = []
	for e in traffic.adj.get(to, []):
		if e.to != from:
			opts.append(e)
	if opts.is_empty():
		opts = traffic.adj.get(to, [])
	var pick: Dictionary = opts[rng.randi() % opts.size()]
	next = pick.to
	next_kind = pick.kind


func _physics_process(delta: float) -> void:
	if car == null or car.driver != self:
		return
	var c := car.controls
	if car.core.wrecked or car.core.health < 20.0:
		state = "abandoned"
		c.throttle = 0.0
		c.brake = 1.0
		return
	# a bump: stop for a moment (and remember who did it)
	if car.core.health < _last_health - 1.0:
		stunned = 2.5
		c.horn = true
	_last_health = car.core.health
	if stunned > 0.0:
		stunned -= delta
		state = "stunned"
		c.throttle = 0.0
		c.brake = 1.0
		c.steer = 0.0
		return
	var pos := car.global_position
	var fs := car.forward_speed()
	var pa: Vector3 = traffic.nodes[from]
	var pb: Vector3 = traffic.nodes[to]
	var seg := pb - pa
	seg.y = 0.0
	var seg_len := seg.length()
	var along := clampf((pos - pa).dot(seg.normalized()) / maxf(seg_len, 0.01), 0.0, 1.2)
	var stop_t := 1.0 - 7.0 / maxf(seg_len, 8.0)
	var target_speed := traffic.speed_for(kind)
	var aim: Vector3
	if along < stop_t:
		var look := clampf(fs * 0.7, 5.0, 14.0) / maxf(seg_len, 1.0)
		aim = traffic.lane_point(from, to, minf(along + look, 1.0), kind)
		# approaching the junction: slow down, stop on red
		var to_stop := (stop_t - along) * seg_len
		if to_stop < 22.0:
			var turning := _is_turn()
			if turning:
				target_speed = minf(target_speed, 6.5)
			if not traffic.is_green(to, absf(seg.x) > absf(seg.z)):
				target_speed = minf(target_speed, maxf(0.0, (to_stop - 1.0) * 0.6))
				state = "wait_light" if to_stop < 4.0 else "drive"
	else:
		# through the junction toward the start of the next lane
		var nxt_start := traffic.lane_point(to, next, 0.18, next_kind)
		aim = nxt_start
		target_speed = minf(target_speed, 7.0 if _is_turn() else 10.0)
		if pos.distance_to(nxt_start) < 6.0 or along > 1.15:
			from = to
			to = next
			kind = next_kind
			_pick_next()
	# obstacle ahead (cars, people, the player)
	var dist := _obstacle_distance(fs)
	if dist < INF:
		var safe := maxf(0.0, dist - 3.5)
		target_speed = minf(target_speed, safe * 0.7)
		if safe < 1.0:
			blocked_time += delta
			state = "blocked"
		c.horn = blocked_time > 3.0 and int(blocked_time * 2.0) % 6 == 0
	else:
		blocked_time = 0.0
		c.horn = false
		if state == "blocked":
			state = "drive"
	# steering: pure pursuit toward `aim`
	var local := car.global_transform.affine_inverse() * aim
	var ang := atan2(-local.x, -local.z)
	c.steer = clampf(ang / 0.55, -1.0, 1.0)
	# speed control
	var err := target_speed - fs
	if err > 0.3:
		c.throttle = clampf(err * 0.35, 0.15, 1.0)
		c.brake = 0.0
	elif err < -1.0:
		c.throttle = 0.0
		c.brake = clampf(-err * 0.25, 0.2, 1.0)
	else:
		c.throttle = 0.05
		c.brake = 0.0
	if target_speed < 0.3 and fs < 0.5:
		c.throttle = 0.0
		c.brake = 1.0
	# stuck detection (not counting red lights)
	if fs < 0.5 and state != "wait_light":
		stuck_time += delta
	else:
		stuck_time = maxf(0.0, stuck_time - delta * 2.0)


func _is_turn() -> bool:
	var d1: Vector3 = (traffic.nodes[to] as Vector3) - (traffic.nodes[from] as Vector3)
	var d2: Vector3 = (traffic.nodes[next] as Vector3) - (traffic.nodes[to] as Vector3)
	return Vector2(d1.x, d1.z).normalized().dot(Vector2(d2.x, d2.z).normalized()) < 0.7


## Ray ahead of the bumper for vehicles and people.
func _obstacle_distance(fs: float) -> float:
	var space := car.get_world_3d().direct_space_state
	var fwd := -car.global_basis.z
	var half_len := float(car.def.len) * 0.5
	var reach := 6.0 + maxf(fs, 0.0) * 1.3
	var best := INF
	for side in [-0.6, 0.0, 0.6]:
		var from_p: Vector3 = car.global_position + Vector3(0, 0.8, 0) + fwd * (half_len + 0.2) + car.global_basis.x * side
		var q := PhysicsRayQueryParameters3D.create(from_p, from_p + fwd * reach, Car.LAYER | (1 << 1) | (1 << 2))
		q.exclude = [car.get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			best = minf(best, from_p.distance_to(hit.position))
	return best


## The player drags the driver out (the car is now theirs to drive).
func eject() -> void:
	if model and is_instance_valid(model):
		model.queue_free()
	if car.driver == self:
		car.driver = null
	EventBus.toast.emit("You pulled the driver out of the car")
	queue_free()
