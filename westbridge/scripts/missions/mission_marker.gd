class_name MissionMarker
extends Node3D
## A glowing ring + light column + floating letter on the ground (mission starts,
## objectives, taxi fares, race checkpoints). `entered` fires when the player
## (on foot or in a vehicle) is inside the radius.

signal entered

var radius: float = 3.0
var color: Color = Color(1.0, 0.8, 0.2)
var label: String = ""
var need_vehicle: bool = false
var need_stop: bool = false            ## must be (almost) stopped inside
var world: Node
var _fired: bool = false
var _was_outside: bool = false        ## only fires after the player has walked in from outside


func _ready() -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius - 0.25
	tm.outer_radius = radius
	tm.rings = 32
	tm.ring_segments = 6
	ring.mesh = tm
	ring.scale = Vector3(1, 0.25, 1)
	ring.position.y = 0.1
	var col := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius * 0.85
	cm.bottom_radius = radius * 0.85
	cm.height = 2.2
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 24
	col.mesh = cm
	col.position.y = 1.1
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, 0.32)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = m
	col.material_override = m
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	add_child(col)
	if label != "":
		var l := Label3D.new()
		l.text = label
		l.font_size = 96
		l.pixel_size = 0.01
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.modulate = color
		l.outline_size = 12
		l.position.y = 3.2
		l.no_depth_test = true
		add_child(l)


func _physics_process(_delta: float) -> void:
	if _fired or world == null or world.player == null:
		return
	var p: PlayerController = world.player
	var pos := p.vehicle.global_position if p.vehicle else p.global_position
	if Vector2(pos.x - global_position.x, pos.z - global_position.z).length() > radius + (1.5 if p.vehicle else 0.0):
		_was_outside = true
		return
	if not _was_outside:
		return
	if absf(pos.y - global_position.y) > 6.0:
		return
	if need_vehicle and p.vehicle == null:
		return
	if need_stop and p.vehicle and (p.vehicle.get("linear_velocity") as Vector3).length() > 2.0:
		return
	_fired = true
	entered.emit()
