class_name Injuries
extends Node
## Per-body-part injuries for any HumanoidBody (player or NPC).
##   parts: head, torso, arm_l, arm_r, legs  (0 = fine .. 100 = destroyed)
##   bleeding (units/s): drains health; small cuts clot by themselves, deep ones need a bandage
##   effects: injured legs -> limp (phys.injury), injured arms -> weaker punches,
##            head -> dizzy (balance stun), health 0 -> knocked out
## Damage comes from impacts (punches, cars, falls, explosions) via `on_impact`.

signal knocked_out(body: Node)

const PARTS := ["head", "torso", "arm_l", "arm_r", "legs"]

var body: HumanoidBody
var parts: Dictionary = {"head": 0.0, "torso": 0.0, "arm_l": 0.0, "arm_r": 0.0, "legs": 0.0}
var bleeding: float = 0.0
var bleed_part: String = "torso"
var unconscious: float = 0.0          ## seconds left lying down
var _drip_t: float = 0.0
var _heal_acc: float = 0.0
var base_strength: float = -1.0
var own_health: float = 100.0         ## for bodies without NPC data (thugs, officers)


func setup(p_body: HumanoidBody) -> void:
	body = p_body
	name = "Injuries"


## Health of the person (player stats or NPC data).
func get_health() -> float:
	if body is PlayerController:
		return float((body as PlayerController).stats.health)
	if body.get("npc") != null:
		return float(body.npc.health)
	return own_health


func set_health(v: float) -> void:
	v = clampf(v, 0.0, 100.0)
	if body is PlayerController:
		(body as PlayerController).stats.health = v
	elif body.get("npc") != null:
		body.npc.health = v
	else:
		own_health = v


func on_impact(info: ImpactData, part: String, dv: float) -> void:
	# explicit damage (punches, cars, explosions) wins; otherwise derived from the knock, capped
	var dmg := info.damage if info.damage > 0.0 else clampf((dv - 1.4) * 9.0, 0.0, 60.0)
	if info.source == ImpactData.Source.PUNCH:
		dmg = maxf(info.damage * (1.4 if part == "head" else 1.0), 0.0)
	if dmg <= 0.5:
		return
	if not parts.has(part):
		part = "torso"
	# body armour soaks up most of a hit to the torso / arms
	if body is PlayerController and part != "head" and part != "legs":
		var st: Dictionary = (body as PlayerController).stats
		var armor := float(st.get("armor", 0.0))
		if armor > 0.0:
			var soak := minf(armor, dmg * 0.75)
			st["armor"] = armor - soak
			dmg -= soak
	parts[part] = minf(100.0, float(parts[part]) + dmg)
	# big hits (cars, explosions) hurt everywhere a little
	if dmg > 25.0:
		for p in PARTS:
			if p != part:
				parts[p] = minf(100.0, float(parts[p]) + dmg * 0.25)
	set_health(get_health() - dmg * (1.3 if part == "head" else (1.0 if part == "torso" else 0.6)))
	# cuts: hard blows break the skin
	var cut := 0.0
	if info.source == ImpactData.Source.BULLET:
		cut = clampf(dmg * 0.035, 0.15, 1.4)
	elif info.source == ImpactData.Source.PUNCH:
		cut = 0.12 if (part == "head" and dmg > 7.0 and randf() < 0.35) else 0.0
	else:
		cut = clampf((dmg - 8.0) * 0.025, 0.0, 1.6)
	if cut > 0.0:
		bleeding = minf(3.0, bleeding + cut)
		bleed_part = part
	BloodFX.burst(body, info.position, info.direction, dmg)
	_apply_effects()
	if get_health() <= 0.0:
		_knock_out()


func on_fall(speed: float) -> void:
	if speed < 9.0:
		return
	var dmg := (speed - 9.0) * 7.5
	parts.legs = minf(100.0, float(parts.legs) + dmg)
	parts.torso = minf(100.0, float(parts.torso) + dmg * 0.35)
	set_health(get_health() - dmg * 0.8)
	if speed > 13.0:
		bleeding = minf(3.0, bleeding + (speed - 13.0) * 0.12)
		bleed_part = "legs"
	BloodFX.burst(body, body.global_position + Vector3(0, 0.3, 0), Vector3.UP, dmg)
	_apply_effects()
	if get_health() <= 0.0:
		_knock_out()


func _apply_effects() -> void:
	var phys := body.phys
	phys.injury = maxf(phys.injury, clampf((float(parts.legs) - 25.0) / 60.0, 0.0, 1.0))
	if base_strength < 0.0:
		base_strength = phys.strength
	var arms := maxf(float(parts.arm_l), float(parts.arm_r))
	phys.strength = base_strength * (1.0 - clampf((arms - 30.0) / 100.0, 0.0, 0.55))
	if float(parts.head) > 45.0:
		phys.balance.stun = minf(1.0, phys.balance.stun + 0.3)


func _knock_out() -> void:
	if unconscious > 0.0:
		return
	unconscious = 25.0 if not (body is PlayerController) else 4.0
	if not body.phys.is_ragdoll():
		body.phys.knock_down(Vector3(0, -1, 0))
	body.phys.hold_down = unconscious
	if bleeding > 0.3 and is_inside_tree():
		get_tree().create_timer(1.3, false).timeout.connect(func() -> void:
			if is_instance_valid(body):
				BloodFX.pool(body, body.global_position, clampf(0.9 + bleeding * 0.5, 0.9, 2.2)))
	knocked_out.emit(body)
	EventBus.world_event.emit({"type": "knockout", "position": body.global_position, "radius": 25.0, "severity": 0.8, "victim": body, "time": GameTime.total_minutes})


func _physics_process(delta: float) -> void:
	if body == null:
		return
	if unconscious > 0.0:
		unconscious -= delta
		if unconscious <= 0.0 and not (body is PlayerController):
			set_health(maxf(get_health(), 20.0))
	if bleeding > 0.0:
		set_health(get_health() - bleeding * delta * 0.6)
		# small cuts clot
		if bleeding < 0.35:
			bleeding = maxf(0.0, bleeding - delta * 0.012)
		_drip_t -= delta
		if _drip_t <= 0.0:
			_drip_t = clampf(1.6 / bleeding, 0.25, 4.0)
			BloodFX.drip(body, bleed_part, bleeding)
		if get_health() <= 0.0:
			_knock_out()
	# natural healing (per game hour), much faster when not bleeding
	_heal_acc += delta * GameTime.minutes_per_second
	if _heal_acc > 60.0:
		_heal_acc = 0.0
		for p in PARTS:
			parts[p] = maxf(0.0, float(parts[p]) - (3.0 if bleeding <= 0.0 else 0.5))
		if bleeding <= 0.0:
			set_health(get_health() + 1.0)
		_apply_effects()
		body.phys.injury = minf(body.phys.injury, clampf((float(parts.legs) - 25.0) / 60.0, 0.0, 1.0))


func stop_bleeding() -> void:
	bleeding = 0.0


func treat(amount: float) -> void:
	for p in PARTS:
		parts[p] = maxf(0.0, float(parts[p]) - amount)
	_apply_effects()
	body.phys.injury = clampf((float(parts.legs) - 25.0) / 60.0, 0.0, 1.0)


func heal_all() -> void:
	bleeding = 0.0
	unconscious = 0.0
	for p in PARTS:
		parts[p] = 0.0
	_apply_effects()
	body.phys.injury = 0.0


## Short text for the HUD ("Bleeding · Leg injured").
func summary() -> String:
	var out: Array = []
	if bleeding > 0.0:
		out.append("Bleeding" if bleeding < 1.0 else "BLEEDING HEAVILY")
	if float(parts.legs) > 25.0:
		out.append("Leg injured")
	if maxf(float(parts.arm_l), float(parts.arm_r)) > 30.0:
		out.append("Arm injured")
	if float(parts.head) > 30.0:
		out.append("Concussion")
	if float(parts.torso) > 50.0:
		out.append("Bruised ribs")
	return " · ".join(out)


func worst() -> float:
	var m := 0.0
	for p in PARTS:
		m = maxf(m, float(parts[p]))
	return m


func save_state() -> Dictionary:
	return {"parts": parts.duplicate(), "bleeding": bleeding}


func load_state(d: Dictionary) -> void:
	var pp: Dictionary = d.get("parts", {})
	for p in PARTS:
		parts[p] = float(pp.get(p, 0.0))
	bleeding = float(d.get("bleeding", 0.0))
	_apply_effects()
