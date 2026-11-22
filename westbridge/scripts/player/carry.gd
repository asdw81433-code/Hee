class_name Carry
extends Node3D
## Carrying people. Walk up to anyone lying on the ground (knocked out, ragdolled:
## pedestrians, drivers, thugs, officers) and press USE to lift them over your
## shoulder. The body stays a real ragdoll: the hips are pulled to your shoulder and
## the rest drapes and swings with physics as you walk. USE again puts them down;
## a hard hit, a fall or getting into a car makes you drop them.
## While carrying you walk slower, cannot sprint or use weapons.

const ANCHOR := Vector3(0.16, 1.58, -0.06)    ## right shoulder (player local)
const CHEST := Vector3(0.12, 1.12, 0.36)      ## where the upper body hangs (behind)

var player: PlayerController
var carried: HumanoidBody = null
var target: HumanoidBody = null
var interact_radius: float = 2.3
var _scan: float = 0.0
var _speed_was: Vector2 = Vector2.ZERO


func _ready() -> void:
	player = get_parent() as PlayerController
	add_to_group("interactable")
	top_level = true


# ------------------------------------------------------------------ interactable API
func interact_position() -> Vector3:
	return global_position


func can_interact(_actor: Node) -> bool:
	if carried != null:
		return true
	return target != null and is_instance_valid(target) and target.is_down() and player.vehicle == null and player.phys.has_control()


func get_prompt(_actor: Node) -> String:
	return "วางลง (Put down)" if carried else "แบกขึ้นบ่า (Carry)"


func interact(_actor: Node) -> void:
	if carried:
		drop()
	elif target:
		pick_up(target)


# ------------------------------------------------------------------ carrying
func is_carrying() -> bool:
	return carried != null and is_instance_valid(carried)


func pick_up(hb: HumanoidBody) -> bool:
	if hb == null or not hb.is_down() or hb.phys.ragdoll == null or not hb.phys.ragdoll.attached:
		return false
	if hb.phys.ragdoll.hips().global_position.distance_to(player.global_position) > 3.0:
		return false
	carried = hb
	# the ragdoll must stay awake to be pulled around
	for b in hb.phys.ragdoll.bones.values():
		var pb := b as PhysicalBone3D
		pb.can_sleep = false
		PhysicsServer3D.body_set_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, false)
	hb.set_meta("carried", true)
	hb.phys.ragdoll.add_collision_exception(player.get_rid())
	hb.phys.hold_down = 3.0
	if hb.has_method("say"):
		hb.say("อือ...", 1.4, true)
	_speed_was = Vector2(player.run_speed, player.sprint_speed)
	player.run_speed = 3.0
	player.sprint_speed = 3.0
	if player.arsenal:
		player.arsenal.equip("fists")
	player.model.animator.play_upper("open_door")
	EventBus.toast.emit("Carrying %s" % ("someone" if not (hb is NPCBody) or (hb as NPCBody).npc == null else (hb as NPCBody).npc.first_name))
	return true


func drop() -> void:
	if not is_carrying():
		carried = null
		return
	var hb := carried
	carried = null
	hb.remove_meta("carried")
	hb.phys.hold_down = 1.5
	player.run_speed = _speed_was.x if _speed_was.x > 0.0 else player.run_speed
	player.sprint_speed = _speed_was.y if _speed_was.y > 0.0 else player.sprint_speed
	# lay them down beside you
	var rd := hb.phys.ragdoll
	if rd and rd.attached:
		var side := player.global_basis.x * 0.6 - player.global_basis.z * 0.5
		for b in rd.bones.values():
			var pb := b as PhysicalBone3D
			pb.can_sleep = true
			PhysicsServer3D.body_set_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, side * 1.2 + Vector3(0, -0.5, 0))
	player.model.animator.play_upper("open_door")


func _process(delta: float) -> void:
	if is_carrying():
		global_position = player.global_position
		return
	if carried != null:
		carried = null       # freed while carried
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.25
		target = _find_down()
	global_position = target.global_position if target and is_instance_valid(target) else Vector3(0, -1000, 0)


func _find_down() -> HumanoidBody:
	var best: HumanoidBody = null
	var bd := interact_radius
	for n in get_tree().get_nodes_in_group("humanoid"):
		var hb := n as HumanoidBody
		if hb == null or hb == player or not hb.is_down() or hb.has_meta("carried"):
			continue
		var d := hb.global_position.distance_to(player.global_position)
		if d < bd:
			bd = d
			best = hb
	return best


func _physics_process(delta: float) -> void:
	if not is_carrying():
		return
	# lose your grip: knocked down, in a vehicle, ragdoll gone
	if player.is_down() or player.vehicle != null or not carried.phys.ragdoll or not carried.phys.ragdoll.attached:
		drop()
		return
	carried.phys.hold_down = maxf(carried.phys.hold_down, 2.0)
	if carried.injuries:
		carried.injuries.unconscious = maxf(carried.injuries.unconscious, 1.0)
	var rd := carried.phys.ragdoll
	var pv := player.velocity
	_pull(rd.hips(), player.global_transform * ANCHOR, pv, delta, 0.55)
	if rd.bones.has("UpperChest"):
		_pull(rd.bones["UpperChest"], player.global_transform * CHEST, pv, delta, 0.18)
	player.model.animator.set_hold("hold_shoulder")


## Drive a ragdoll bone toward a point with velocity (stable, keeps the joints happy).
func _pull(bone: PhysicalBone3D, at: Vector3, carrier_vel: Vector3, delta: float, k: float) -> void:
	if bone == null:
		return
	var err := at - bone.global_position
	if err.length() > 3.0:
		drop()           # yanked away (teleport, huge impact): let go
		return
	var rid := bone.get_rid()
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, carrier_vel + err / maxf(delta, 0.001) * k)
	var av: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, av * 0.6)
