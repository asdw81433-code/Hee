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
var state: String = "drive"         ## drive / wait_light / blocked / turning / stunned / abandoned / parked
var appearance: CharacterAppearance
var person: StreetPerson            ## the driver while they are out of the car
var _crash_t: float = -1.0          ## counting down to getting out after a crash
var _crash_other: Node3D = null
var _incidents: int = 0


func _ready() -> void:
	_pick_next()
	_last_health = car.core.health
	# the driver you can see through the windscreen
	var ap := CharacterAppearance.new()
	ap.randomize_look(rng, rng.randi() % 2, rng.randi_range(19, 70))
	_seat_model(ap)


func _seat_model(ap: CharacterAppearance) -> void:
	appearance = ap
	model = CharacterModel.new()
	model.build(ap, 1)
	car.core.add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP, PI), (car.core.parts.seat as Vector3) - Vector3(0, 0.46, -0.05))
	model.animator.set_state("sit")
	model.animator.set_hold("hold_steer")


## The driver's door, on the left side of the car (world space, on the ground).
func door_position() -> Vector3:
	var p := car.global_transform * ((car.core.parts.seat as Vector3) + Vector3(-1.35, 0, 0))
	p.y = maxf(CityMap.ground_y(p.x, p.z), CityMap.road_height_at(p.x, p.z)) + 0.1
	return p


## Step out of the car as a walking person (crash argument or carjacking).
func get_out(mode: String, other: Node3D) -> StreetPerson:
	if person and is_instance_valid(person):
		return person
	if model and is_instance_valid(model):
		model.queue_free()
		model = null
	state = "parked"
	car.set_meta("incident", true)
	var p := StreetPerson.spawn(car.get_parent(), appearance if appearance else CharacterAppearance.new(), door_position(), car.rotation.y + PI * 0.5, rng)
	p.car = car
	p.driver = self
	p.mode = mode
	p.opponent = other
	p.timer = rng.randf_range(12.0, 20.0)
	person = p
	return p


## Back behind the wheel after the argument: drive on.
func resume(ap: CharacterAppearance) -> void:
	person = null
	if model == null or not is_instance_valid(model):
		_seat_model(ap)
	state = "drive"
	stunned = 1.0
	stuck_time = 0.0
	car.remove_meta("incident")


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
	if state == "parked" and (person == null or not is_instance_valid(person) or person.mode in ["leave", "down"]):
		# the driver walked off or is out cold: the car is left behind (cleaned up off-screen)
		state = "abandoned"
		person = null
		car.remove_meta("incident")
		stuck_time = 30.0
	if state == "abandoned":
		c.throttle = 0.0
		c.brake = 1.0
		return
	if state == "parked":
		c.throttle = 0.0
		c.brake = 1.0
		c.steer = 0.0
		c.horn = false
		return
	# a bump: stop for a moment (and remember who did it); a real crash: get out and argue
	if car.core.health < _last_health - 1.0:
		stunned = 2.5
		c.horn = true
		if car.core.health < _last_health - 3.0 and _crash_t < 0.0 and _incidents < 2 and car.get_parent():
			_crash_other = _other_party()
			if _crash_other != null:
				_crash_t = rng.randf_range(1.2, 2.2)
	_last_health = car.core.health
	if _crash_t >= 0.0:
		_crash_t -= delta
		c.throttle = 0.0
		c.brake = 1.0
		if _crash_t < 0.0:
			_start_incident()
		return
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
## The other car (or the player) involved in a crash we just had.
func _other_party() -> Node3D:
	var best: Node3D = null
	var bd := 9.0
	for v in get_tree().get_nodes_in_group("vehicle"):
		if v == car or not (v is Node3D):
			continue
		var d := (v as Node3D).global_position.distance_to(car.global_position)
		if d < bd:
			bd = d
			best = v
	if best == null:
		return null
	var drv: Variant = best.get("driver")
	if drv is PlayerController:
		return drv as Node3D
	if drv is TrafficDriver:
		return best
	return null


func _start_incident() -> void:
	_incidents += 1
	var other := _crash_other
	_crash_other = null
	if other == null or not is_instance_valid(other) or car.core.wrecked:
		return
	if other is PlayerController:
		var p := get_out("argue", other)
		p.blamer = true
		return
	var od: TrafficDriver = (other as Car).driver as TrafficDriver if (other as Car).driver is TrafficDriver else null
	if od == null:
		return
	var me := get_out("argue", null)
	me.blamer = true
	var them: StreetPerson = od.get_out("argue", me)
	them.blamer = false
	me.opponent = them
	od._crash_t = -1.0
	od._incidents += 1


## Thrown off a bike in a crash: tumble, get up, walk back and ride on.
func thrown_off(vel: Vector3) -> void:
	var p := get_out("return", null)
	p.say(Talk.line("pain", p.gender, {}, rng), 2.0, true)
	var dir := vel.normalized() if vel.length() > 0.5 else -car.global_basis.z
	p.receive_impact(ImpactData.create(p.global_position + Vector3(0, 1.0, 0), dir, clampf(vel.length() * 70.0, 120.0, 650.0), ImpactData.Source.FALL, null))


## The player pulls the driver out: they stumble out, then run for help or fight back.
func eject() -> void:
	if car.driver == self:
		car.driver = null
	var player: Node3D = Game.current_world.player if Game.current_world else null
	var p := get_out("flee", player)
	p.driver = null
	p.car = null
	p.timer = rng.randf_range(8.0, 14.0)
	if player:
		p._away = p.global_position - player.global_position
	if p.aggression > 0.75 and p.bravery > 0.55:
		p.mode = "fight"
		p.say(Talk.line("carjacked_fight", p.gender, {}, rng), 2.4, true)
	else:
		p.say(Talk.line("carjacked_flee", p.gender, {}, rng), 2.4, true)
	person = null
	car.remove_meta("incident")
	EventBus.toast.emit("You pulled the driver out of the car")
	queue_free()
