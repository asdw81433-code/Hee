class_name PoliceDriver
extends Node
## Police cruiser pursuit: routes over the road graph toward the player's last
## known position; with line of sight and close by it drives straight at them
## (ramming a car, stopping beside someone on foot so the officers can get out).

var wanted: Wanted
var car: Car
var traffic: Traffic
var model: CharacterModel
var mode: String = "chase"            ## chase / deploy / leave
var _route: Array = []
var _route_t: float = 0.0
var _deployed: bool = false
var _stuck: float = 0.0
var _reverse: float = 0.0


func _physics_process(delta: float) -> void:
	if car == null or car.driver != self or car.core.wrecked:
		return
	var c := car.controls
	var world := wanted.world
	var target: Vector3 = wanted.last_seen if wanted.stars > 0 else car.global_position
	var player: PlayerController = world.player
	var pp := player.global_position
	var d := car.global_position.distance_to(pp)
	var fs := car.forward_speed()
	if mode == "leave":
		c.throttle = 0.3
		c.brake = 0.0
		c.steer = 0.0
		return
	var direct := d < 45.0 and wanted.seen_now
	var aim := target
	var want_speed := 26.0
	if direct:
		aim = pp
		if player.vehicle == null:
			# on foot: pull up *beside* them (braking distance at ~6 m/s^2) and send the officers
			var side := car.global_basis.x * (5.0 if (car.global_transform.affine_inverse() * pp).x >= 0.0 else -5.0)
			aim = pp - side
			want_speed = minf(14.0, sqrt(maxf(0.0, 2.0 * 6.0 * (d - 9.0))))
			if d < 16.0 and fs < 3.0 and not _deployed:
				_deploy()
		else:
			want_speed = 30.0           # ram / box in
	else:
		_route_t -= delta
		if _route_t <= 0.0 or _route.is_empty():
			_route_t = 2.0
			_route = traffic.route(car.global_position, target)
		# next route node we haven't reached yet
		while _route.size() > 1 and car.global_position.distance_to(traffic.nodes[_route[0]]) < 12.0:
			_route.pop_front()
		if _route.size() <= 1 and wanted.stars > 0:
			# reached the junction nearest the suspect: go straight for the last known spot
			aim = target
			want_speed = minf(want_speed, sqrt(maxf(0.0, 2.0 * 6.0 * (car.global_position.distance_to(target) - 9.0))))
			if player.vehicle == null and car.global_position.distance_to(pp) < 16.0 and fs < 3.0 and not _deployed:
				_deploy()
		elif not _route.is_empty():
			aim = traffic.nodes[_route[0]]
			if _route.size() > 1:
				var corner := car.global_position.distance_to(aim) < 25.0
				if corner:
					want_speed = 12.0
		if car.global_position.distance_to(target) < 15.0 and wanted.stars > 0:
			want_speed = 6.0
	var local := car.global_transform.affine_inverse() * aim
	var ang := atan2(-local.x, -local.z)
	# stuck against something: back up and turn
	if absf(fs) < 1.0 and want_speed > 4.0:
		_stuck += delta
	else:
		_stuck = maxf(0.0, _stuck - delta)
	if _stuck > 2.0:
		_reverse = 1.4
		_stuck = 0.0
	if _reverse > 0.0:
		_reverse -= delta
		c.throttle = -0.8
		c.brake = 0.0
		c.steer = -signf(ang)
		return
	c.steer = clampf(ang / 0.5, -1.0, 1.0)
	var err := want_speed - fs
	c.throttle = clampf(err * 0.3, -1.0, 1.0) if err > 0.0 else 0.0
	c.brake = clampf(-err * 0.2, 0.0, 1.0) if err < -1.0 else 0.0
	car.core.siren = wanted.stars > 0


func _deploy() -> void:
	_deployed = true
	for side in [-1.0, 1.0]:
		var at := car.global_transform * Vector3(side * 1.9, 0.2, -0.6)
		at.y = maxf(CityMap.ground_y(at.x, at.z), CityMap.road_height_at(at.x, at.z)) + 0.05
		wanted.spawn_officer(at)
