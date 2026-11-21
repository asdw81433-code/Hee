class_name VehicleEntry
extends Interactable
## "Get in" point on every vehicle (E / USE, or F / CAR anywhere near it).

var vehicle: Node3D


func _ready() -> void:
	super()
	interact_radius = 2.2


## At the driver's door (F / CAR works from anywhere around the vehicle).
func interact_position() -> Vector3:
	if vehicle == null:
		return global_position
	var p: Vector3 = vehicle.call("exit_point")
	return Vector3(p.x, vehicle.global_position.y, p.z)


func can_interact(actor: Node) -> bool:
	var drv: Variant = vehicle.get("driver") if vehicle else null
	return enabled and vehicle != null and vehicle.call("is_usable") and (drv == null or drv is TrafficDriver) and actor is PlayerController and (actor as PlayerController).vehicle == null


func get_prompt(_actor: Node) -> String:
	var d: Dictionary = vehicle.get("def")
	var mine: bool = vehicle.get("owner_tag") == "player"
	var verb := "Drive" if VehicleDB.category(String(vehicle.get("vid"))) == "land" else ("Fly" if VehicleDB.category(String(vehicle.get("vid"))) == "air" else "Take")
	if vehicle.get("driver") is TrafficDriver:
		return "Pull out the driver, take the %s" % String(d.get("name", "car"))
	return "%s %s%s" % [verb, "your " if mine else "", String(d.get("name", "vehicle"))]


func interact(actor: Node) -> void:
	if actor is PlayerController:
		(actor as PlayerController).enter_vehicle(vehicle)
