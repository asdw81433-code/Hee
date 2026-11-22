class_name Arsenal
extends Node
## The player's weapons: what you own, ammo, equip, aim (hold BLOCK/AIM or right
## mouse), fire (PUNCH/FIRE or left mouse, hold for automatic), reload (R / RLD or
## automatically), melee with the bat. Bullets are traced from the camera's aim
## point to the muzzle, so what's under the crosshair is what gets hit.

signal changed

const MASK := 1 | (1 << 2) | (1 << 3) | (1 << 4) | (1 << 5)

var player: PlayerController
var owned: Dictionary = {"fists": 0}     ## id -> reserve rounds (guns) / 0
var mag: Dictionary = {}                 ## id -> rounds in the magazine
var current: String = "fists"
var aiming: bool = false
var hits: int = 0
var shots_fired: int = 0
var last_hit_time: float = -10.0
var _cool: float = 0.0
var _reload_t: float = 0.0
var _attach: BoneAttachment3D
var _gun: MeshInstance3D
var _gun_id: String = ""
var _gunfire_event_t: float = 0.0
var _melee_pending: float = -1.0


var _throw_pending: float = -1.0


func setup(p: PlayerController) -> void:
	player = p
	name = "Arsenal"


func def() -> Dictionary:
	return WeaponDB.get_def(current)


func is_gun() -> bool:
	return String(def().kind) in ["gun", "launcher"]


func is_throwable() -> bool:
	return String(def().kind) == "throw"


func has(id: String) -> bool:
	return owned.has(id)


func give(id: String) -> void:
	if not WeaponDB.WEAPONS.has(id):
		return
	if not owned.has(id):
		owned[id] = 0
	var d := WeaponDB.get_def(id)
	if d.kind in ["gun", "launcher"]:
		if not mag.has(id):
			mag[id] = int(d.mag)
		owned[id] = int(owned[id]) + int(d.mag) * 2
	elif d.kind == "throw":
		owned[id] = int(owned[id]) + int(d.get("pack", 3))
	equip(id)


func add_ammo(ammo_id: String, rounds: int) -> bool:
	for id in owned.keys():
		if String(WeaponDB.get_def(id).get("ammo", "")) == ammo_id:
			owned[id] = int(owned[id]) + rounds
			changed.emit()
			return true
	return false


func equip(id: String) -> void:
	if not owned.has(id):
		return
	current = id
	aiming = false
	_reload_t = 0.0
	apply_labels()
	changed.emit()


func apply_labels() -> void:
	if player and player.vehicle != null:
		return
	var k := String(def().kind)
	PlayerInput.button_labels = {"attack": "FIRE", "block": "AIM"} if k in ["gun", "launcher"] else ({"attack": "THROW", "block": "AIM"} if k == "throw" else ({"attack": "SWING" if current == "bat" else "STAB", "block": "BLOCK"} if k == "melee" and current != "fists" else {}))
	EventBus.controls_layout_changed.emit()


func ammo_text() -> String:
	if is_throwable():
		return "%s  x%d" % [def().name, int(owned.get(current, 0))]
	if not is_gun():
		return String(def().name)
	return "%s  %d / %d%s" % [def().name, int(mag.get(current, 0)), int(owned.get(current, 0)), "  RELOADING" if _reload_t > 0.0 else ""]


func reload() -> void:
	if not is_gun() or _reload_t > 0.0:
		return
	var d := def()
	if int(mag.get(current, 0)) >= int(d.mag) or int(owned.get(current, 0)) <= 0:
		return
	_reload_t = float(d.reload)
	player.model.animator.play_upper("open_door")


func _finish_reload() -> void:
	var d := def()
	var need := int(d.mag) - int(mag.get(current, 0))
	var take := mini(need, int(owned.get(current, 0)))
	mag[current] = int(mag.get(current, 0)) + take
	owned[current] = int(owned[current]) - take
	changed.emit()


## Called every physics frame by the player while on foot.
func update(delta: float) -> void:
	_cool = maxf(0.0, _cool - delta)
	if _reload_t > 0.0:
		_reload_t -= delta
		if _reload_t <= 0.0:
			_reload_t = 0.0
			_finish_reload()
	if player.carry and player.carry.is_carrying():
		aiming = false
		player.model.animator.set_hold("hold_shoulder")
		if _gun:
			_gun.visible = false
		return       # hands full
	var d := def()
	var gun := is_gun()
	aiming = (gun or current == "bat" or is_throwable()) and PlayerInput.block and player.phys.has_control() and not player.control_locked
	if player.camera_rig:
		var zoom_to: float = float(d.get("zoom", 1.0)) if aiming and gun else 0.0
		player.camera_rig.aim_zoom = lerpf(player.camera_rig.aim_zoom, zoom_to, 1.0 - exp(-delta * 12.0))
	player.model.animator.set_hold(String(d.aim_hold) if aiming else String(d.hold))
	if aiming or (gun and player.camera_rig and player.camera_rig.first_person):
		player.face_dir_override = -Basis(Vector3.UP, player.camera_rig.yaw).z
	elif not (player.camera_rig and player.camera_rig.first_person):
		player.face_dir_override = Vector3.ZERO
	if Input.is_action_just_pressed("reload") or PlayerInput.just_pressed("reload"):
		reload()
	var want_fire := PlayerInput.just_pressed("attack") or (gun and bool(d.get("auto", false)) and PlayerInput.attack_held)
	if want_fire and _cool <= 0.0 and player.phys.has_control():
		if gun:
			if _reload_t > 0.0:
				pass
			elif int(mag.get(current, 0)) <= 0:
				reload()
			elif String(d.kind) == "launcher":
				_launch(d)
			else:
				_fire(d)
		elif is_throwable():
			if int(owned.get(current, 0)) > 0:
				_cool = 1.0 / float(d.rate)
				player.model.animator.play_upper("punch_r")
				_throw_pending = 0.28
		elif String(d.kind) == "melee" and current != "fists":
			_cool = 1.0 / float(d.rate)
			player.model.animator.play_upper("punch_r")
			_melee_pending = 0.22
	if _throw_pending >= 0.0:
		_throw_pending -= delta
		if _throw_pending < 0.0:
			_throw(d)
	if _melee_pending >= 0.0:
		_melee_pending -= delta
		if _melee_pending < 0.0:
			_melee(d)
	_update_visual()


func _fire(d: Dictionary) -> void:
	_cool = 1.0 / float(d.rate)
	mag[current] = int(mag[current]) - 1
	shots_fired += 1
	var cam: Camera3D = player.camera_rig.camera
	var space := player.get_world_3d().direct_space_state
	var excl: Array = [player.get_rid()]
	var origin := cam.global_position
	var fwd := -cam.global_basis.z
	var rng: float = float(d.range)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * rng, MASK, excl)
	var h := space.intersect_ray(q)
	var aim_pt: Vector3 = h.position if not h.is_empty() else origin + fwd * rng
	var muzzle := muzzle_position()
	var spread := deg_to_rad(float(d.spread)) * (0.45 if aiming else 1.3) * (1.0 + clampf(player.ground_speed / 5.0, 0.0, 1.0))
	var end := aim_pt
	for k in int(d.get("pellets", 1)):
		var dir := (aim_pt - muzzle).normalized()
		dir = dir.rotated(dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.99 else Vector3.RIGHT, randf_range(-spread, spread))
		dir = dir.rotated(Vector3.UP, randf_range(-spread, spread))
		var q2 := PhysicsRayQueryParameters3D.create(muzzle, muzzle + dir * rng, MASK, excl)
		var h2 := space.intersect_ray(q2)
		end = h2.position if not h2.is_empty() else muzzle + dir * rng
		if not h2.is_empty():
			_apply_hit(h2, dir, d)
	CombatFX.shot(player, muzzle, end, float(d.sound))
	player.camera_rig.add_trauma(float(d.recoil) * 0.6)
	player.camera_rig.pitch = minf(player.camera_rig.pitch + float(d.recoil) * 6.0, 70.0)
	var now := Time.get_ticks_msec() / 1000.0
	if now - _gunfire_event_t > 0.6:
		_gunfire_event_t = now
		EventBus.world_event.emit({"type": "gunfire", "position": player.global_position, "radius": 50.0, "severity": 0.9, "instigator": player, "time": GameTime.total_minutes})
	changed.emit()


## Throw a grenade / molotov along the camera's aim (arcing up a little).
func _throw(d: Dictionary) -> void:
	if int(owned.get(current, 0)) <= 0:
		return
	owned[current] = int(owned[current]) - 1
	var cam: Camera3D = player.camera_rig.camera
	var dir := -cam.global_basis.z
	dir = (dir + Vector3(0, 0.32, 0)).normalized()
	var from := player.global_position + Vector3(0, 1.6, 0) + dir * 0.6
	var power := 15.0 if aiming else 12.5
	Projectile.launch(player.get_parent(), current, from, dir * power + player.velocity * 0.6, d, player)
	if int(owned[current]) <= 0:
		equip("fists")
	changed.emit()


## Fire a rocket from the launcher along the aim line.
func _launch(d: Dictionary) -> void:
	_cool = 1.0 / float(d.rate)
	mag[current] = int(mag[current]) - 1
	shots_fired += 1
	var cam: Camera3D = player.camera_rig.camera
	var space := player.get_world_3d().direct_space_state
	var origin := cam.global_position
	var fwd := -cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * float(d.range), MASK, [player.get_rid()])
	var h := space.intersect_ray(q)
	var aim_pt: Vector3 = h.position if not h.is_empty() else origin + fwd * float(d.range)
	var muzzle := muzzle_position()
	var dir := (aim_pt - muzzle).normalized()
	Projectile.launch(player.get_parent(), "rocket", muzzle + dir * 0.4, dir * 48.0, d, player)
	CombatFX.shot(player, muzzle, muzzle + dir * 1.0, float(d.sound))
	player.camera_rig.add_trauma(float(d.recoil) * 0.6)
	EventBus.world_event.emit({"type": "gunfire", "position": player.global_position, "radius": 60.0, "severity": 1.0, "instigator": player, "time": GameTime.total_minutes})
	changed.emit()


static func owner_body(col: Object) -> HumanoidBody:
	var n: Node = col as Node
	while n != null:
		if n is HumanoidBody:
			return n
		n = n.get_parent()
	return null


func _apply_hit(h: Dictionary, dir: Vector3, d: Dictionary) -> void:
	var col: Object = h.collider
	var pos: Vector3 = h.position
	var body := owner_body(col) if (col is PhysicalBone3D or col is HumanoidBody) else null
	if body and body != player:
		var dmg := float(d.damage)
		if pos.y > body.global_position.y + 1.42 and not body.is_down():
			dmg *= 2.5            # headshot
		var imp := ImpactData.create(pos, dir, float(d.force), ImpactData.Source.BULLET, player)
		imp.damage = dmg
		body.receive_impact(imp)
		hits += 1
		last_hit_time = Time.get_ticks_msec() / 1000.0
		EventBus.world_event.emit({"type": "assault", "position": body.global_position, "radius": 40.0, "severity": 1.0, "instigator": player, "victim": body, "time": GameTime.total_minutes})
		return
	if col != null and col.has_method("bullet_at"):
		col.bullet_at(pos, dir, float(d.damage))
		CombatFX.impact(player, pos, h.normal, true)
		return
	if col is RigidBody3D:
		(col as RigidBody3D).apply_impulse(dir * float(d.force) * 0.25, pos - (col as RigidBody3D).global_position)
	CombatFX.impact(player, pos, h.normal, false)


func _melee(d: Dictionary) -> void:
	var fwd := -player.global_basis.z
	var center := player.global_position + Vector3(0, 1.2, 0) + fwd * 1.0
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.7
	q.shape = sph
	q.transform = Transform3D(Basis.IDENTITY, center)
	q.collision_mask = MASK
	q.exclude = [player.get_rid()]
	var done := {}
	for r in player.get_world_3d().direct_space_state.intersect_shape(q, 8):
		var col: Object = r.collider
		var body := owner_body(col) if (col is PhysicalBone3D or col is HumanoidBody) else null
		if body and body != player and not done.has(body):
			done[body] = true
			var imp := ImpactData.create(body.global_position + Vector3(0, 1.3, 0), fwd + Vector3(0, 0.15, 0), float(d.force), ImpactData.Source.BULLET if d.get("cut", false) else ImpactData.Source.PUNCH, player)
			imp.damage = float(d.damage)
			body.receive_impact(imp)
			player.camera_rig.add_trauma(0.25)
			EventBus.world_event.emit({"type": "assault", "position": body.global_position, "radius": 25.0, "severity": 0.8, "instigator": player, "victim": body, "time": GameTime.total_minutes})
		elif col != null and col.has_method("hit_at") and not done.has(col):
			done[col] = true
			col.hit_at(center, fwd, 14.0)


# ------------------------------------------------------------------ visuals
func muzzle_position() -> Vector3:
	if _gun and is_instance_valid(_gun) and _gun.visible:
		return _gun.global_transform * (WeaponMesh.build(current).muzzle as Vector3)
	return player.global_position + Vector3(0, 1.4, 0) + (-player.global_basis.z) * 0.6


func _update_visual() -> void:
	var sk: Skeleton3D = player.model.skeleton
	if _attach == null or not is_instance_valid(_attach) or _attach.get_parent() != sk:
		_attach = BoneAttachment3D.new()
		_attach.bone_name = "RightHand"
		sk.add_child(_attach)
		_gun = MeshInstance3D.new()
		_gun.material_override = VehicleCore.mat("paint")
		_attach.add_child(_gun)
		_gun_id = ""
	var show := current != "fists" and player.vehicle == null
	_gun.visible = show
	if not show:
		return
	if _gun_id != current:
		_gun_id = current
		_gun.mesh = WeaponMesh.build(current).mesh
	# point the weapon where we aim (or along the arm when lowered)
	var hand := _attach.global_position
	var fwd := -player.camera_rig.camera.global_basis.z if aiming or player.camera_rig.first_person else -player.global_basis.z + Vector3(0, -0.6, 0)
	if current == "bat" and not aiming:
		fwd = Vector3(0, 1, 0) + player.global_basis.z * 0.3
	_gun.global_transform = Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP if absf(fwd.normalized().y) < 0.98 else Vector3.FORWARD), hand)


# ------------------------------------------------------------------ save
func save_state() -> Dictionary:
	return {"owned": owned.duplicate(), "mag": mag.duplicate(), "current": current}


func load_state(d: Dictionary) -> void:
	owned = {}
	for k in (d.get("owned", {"fists": 0}) as Dictionary).keys():
		owned[String(k)] = int(d.owned[k])
	if not owned.has("fists"):
		owned["fists"] = 0
	mag = {}
	for k in (d.get("mag", {}) as Dictionary).keys():
		mag[String(k)] = int(d.mag[k])
	current = String(d.get("current", "fists")) if owned.has(String(d.get("current", "fists"))) else "fists"
	changed.emit()
