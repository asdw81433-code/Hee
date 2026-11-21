class_name Minimap
extends Control
## Round minimap (heading-up): roads from the traffic graph, GPS route to the
## waypoint, police, your car, home, hospitals, police HQ, gun shop, mission marks.
## Zooms out with speed. The GPS route is an A* path over the road network.

const R := 108.0

var world: Node
var route: Array = []               ## world positions (player -> waypoint along roads)
var _route_t: float = 0.0
var _pois: Array = []               ## [{pos, kind}]
var _beam: MeshInstance3D
var _font: Font
var markers: Array = []             ## extra blips (missions): [{pos: Vector3, color: Color, label: String}]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(16, 250)
	size = Vector2(R * 2.0 + 8.0, R * 2.0 + 8.0)
	_font = ThemeDB.fallback_font
	for p in world.city.places:
		var pl := p as Place
		var k: String = {"hospital": "H", "police": "P", "gun_shop": "G", "player_home": "⌂", "mall": "$", "transit": "T"}.get(pl.type, "")
		if k != "":
			_pois.append({"pos": pl.entry_pos, "kind": k})


func _process(delta: float) -> void:
	visible = world.map_screen == null or not world.map_screen.visible
	var btns: Array = world.hud._side_buttons
	if not btns.is_empty():
		position.y = (btns[0] as Control).position.y + 62.0
	_route_t -= delta
	if _route_t <= 0.0:
		_route_t = 1.2
		_update_route()
	_update_beam()
	queue_redraw()


func _update_route() -> void:
	route = []
	var wp: Variant = world.map_screen.waypoint if world.map_screen else null
	if wp == null or world.get("traffic") == null:
		return
	var pp: Vector3 = world.player.global_position
	var tr: Traffic = world.traffic
	route.append(pp)
	for k in tr.route(pp, wp):
		route.append(tr.nodes[k])
	route.append(wp)


## A tall light beam over the waypoint so you can see it in the world.
func _update_beam() -> void:
	var wp: Variant = world.map_screen.waypoint if world.map_screen else null
	if wp == null:
		if _beam:
			_beam.visible = false
		return
	if _beam == null:
		_beam = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.6
		cm.bottom_radius = 0.6
		cm.height = 60.0
		cm.radial_segments = 12
		cm.cap_top = false
		cm.cap_bottom = false
		_beam.mesh = cm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.8, 0.2, 0.35)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_beam.material_override = m
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(_beam)
	var p: Vector3 = wp
	_beam.visible = true
	_beam.global_position = Vector3(p.x, CityMap.ground_y(p.x, p.z) + 30.0, p.z)


func _scale() -> float:
	var sp := 0.0
	if world.player.vehicle:
		sp = (world.player.vehicle.get("linear_velocity") as Vector3).length()
	return lerpf(1.0, 0.42, clampf(sp / 30.0, 0.0, 1.0))


## World XZ -> minimap pixels (heading-up around the player).
func _to_map(p: Vector3, center: Vector3, yaw: float, sc: float) -> Vector2:
	var d := Vector2(p.x - center.x, p.z - center.z).rotated(yaw)
	return Vector2(R + 4.0, R + 4.0) + d * sc


func _draw() -> void:
	if world == null or world.player == null:
		return
	var c := Vector2(R + 4.0, R + 4.0)
	var pp: Vector3 = world.player.global_position
	var yaw: float = world.cam.yaw
	var sc := _scale()
	draw_circle(c, R + 4.0, Color(0, 0, 0, 0.55))
	draw_circle(c, R, Color(0.16, 0.2, 0.17, 0.85))
	# water: river band + sea line (rough)
	var tr: Traffic = world.get("traffic")
	if tr:
		var lim := (R / sc) * 1.45
		for e in tr.edges:
			var a: Vector3 = tr.nodes[e.a]
			var b: Vector3 = tr.nodes[e.b]
			if Vector2(a.x - pp.x, a.z - pp.z).length() > lim and Vector2(b.x - pp.x, b.z - pp.z).length() > lim:
				continue
			var p1 := _to_map(a, pp, yaw, sc)
			var p2 := _to_map(b, pp, yaw, sc)
			if not _clip(c, p1, p2):
				continue
			var col := Color(0.62, 0.62, 0.6) if e.kind != "highway" else Color(0.85, 0.75, 0.45)
			if e.kind == "dirt":
				col = Color(0.55, 0.45, 0.32)
			draw_line(_inside(c, p1), _inside(c, p2), col, 5.0 if e.kind == "highway" else 3.0)
	# GPS route
	if route.size() >= 2:
		var pts := PackedVector2Array()
		for p in route:
			pts.append(_inside(c, _to_map(p, pp, yaw, sc)))
		draw_polyline(pts, Color(0.75, 0.35, 1.0), 4.0)
	# points of interest
	for poi in _pois:
		var m := _to_map(poi.pos, pp, yaw, sc)
		if m.distance_to(c) < R - 8.0:
			draw_circle(m, 8.0, Color(0, 0, 0, 0.7))
			draw_string(_font, m + Vector2(-5, 5), poi.kind, HORIZONTAL_ALIGNMENT_CENTER, -1, 13, Color(1, 1, 1))
	# your car
	var ks: Dictionary = world.vehicles.player_car_spot()
	if not ks.is_empty():
		var cp: Vector3 = (ks.node as Node3D).global_position if ks.node != null and is_instance_valid(ks.node) else ks.pos
		_blip(c, _to_map(cp, pp, yaw, sc), Color(0.35, 0.6, 1.0), 5.0, true)
	# police
	if world.get("wanted"):
		var flash := int(Time.get_ticks_msec() / 300) % 2 == 0
		for u in world.wanted.units + world.wanted.officers:
			if is_instance_valid(u):
				_blip(c, _to_map((u as Node3D).global_position, pp, yaw, sc), Color(1, 0.2, 0.2) if flash else Color(0.3, 0.45, 1.0), 5.0, false)
	for mk in markers:
		_blip(c, _to_map(mk.pos, pp, yaw, sc), mk.get("color", Color(1, 0.85, 0.2)), 8.0, true)
	# waypoint
	var wp: Variant = world.map_screen.waypoint if world.map_screen else null
	if wp != null:
		_blip(c, _to_map(wp, pp, yaw, sc), Color(1, 0.85, 0.2), 7.0, true)
	# the player (arrow = facing relative to the camera)
	var face: float = (world.player.vehicle.rotation.y if world.player.vehicle else world.player.rotation.y) - yaw
	var dir := Vector2(0, -1).rotated(-face)
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([c + dir * 10.0, c - dir * 6.0 + side * 6.0, c - dir * 3.0, c - dir * 6.0 - side * 6.0]), Color(1, 1, 1))
	# north marker on the rim
	var n := _inside(c, c + Vector2(0, -R * 3.0).rotated(yaw), 10.0)
	draw_circle(n, 9.0, Color(0, 0, 0, 0.8))
	draw_string(_font, n + Vector2(-5, 5), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color(1, 0.4, 0.4))


func _blip(c: Vector2, p: Vector2, col: Color, r: float, clamp_to_edge: bool) -> void:
	if p.distance_to(c) > R - r:
		if not clamp_to_edge:
			return
		p = _inside(c, p, r + 2.0)
	draw_circle(p, r + 1.5, Color(0, 0, 0, 0.8))
	draw_circle(p, r, col)


func _inside(c: Vector2, p: Vector2, margin: float = 2.0) -> Vector2:
	var d := p - c
	if d.length() > R - margin:
		return c + d.normalized() * (R - margin)
	return p


func _clip(c: Vector2, a: Vector2, b: Vector2) -> bool:
	return a.distance_to(c) < R * 1.4 or b.distance_to(c) < R * 1.4
