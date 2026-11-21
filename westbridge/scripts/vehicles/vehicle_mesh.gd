class_name VehicleMesh
extends RefCounted
## Builds vehicle geometry in code (lofted bodies, cabins with real pillars and
## separate glass panes, interiors, lights, bumpers, wheels, rotors, props).
## Local frame: y = 0 is the ground under the vehicle, forward is -Z.
##
## Returns a "parts" dictionary:
##   body: VMesh (deformable)          glass: [{name, mesh: VMesh, center}]
##   bumpers: [{name, mesh: VMesh, center}]   lights_front/lights_rear: [Vector3]
##   wheels: [{pos, radius, width, steer, drive}]   seat: Vector3 (driver hip point)
##   exit: Vector3 (driver door, outside)   shapes: [{center, size}] collision boxes
##   spinners: [{name, mesh: VMesh, pos, axis}] (propeller, rotors)   extra: {...}

const TRIM := Color(0.08, 0.08, 0.09)
const CHROME := Color(0.72, 0.73, 0.75)
const SEAT := Color(0.18, 0.17, 0.16)
const DASH := Color(0.12, 0.12, 0.13)
const PLATE := Color(0.93, 0.93, 0.88)

# style -> profile fractions along the length (0 = front bumper, 1 = rear bumper)
#  ws: windshield base, ra/rb: roof start/end, rw: rear window base, nose: hood reaches full height
#  hf: front top (fraction of height), belt: beltline, deck: rear deck, roof_w: roof half-width factor,
#  win: side windows per side, solid_after: side glass stops after this fraction (vans), axle: axle positions
const STYLES := {
	"sedan": {"ws": 0.31, "ra": 0.45, "rb": 0.71, "rw": 0.83, "hf": 0.5, "belt": 0.63, "deck": 0.64, "roof_w": 0.8, "win": 2, "axle": [0.18, 0.79]},
	"hatch": {"ws": 0.28, "ra": 0.41, "rb": 0.83, "rw": 0.97, "hf": 0.52, "belt": 0.62, "deck": 0.62, "roof_w": 0.82, "win": 2, "axle": [0.16, 0.82]},
	"suv": {"ws": 0.25, "ra": 0.36, "rb": 0.93, "rw": 0.99, "hf": 0.55, "belt": 0.58, "deck": 0.58, "roof_w": 0.86, "win": 3, "axle": [0.17, 0.8]},
	"pickup": {"ws": 0.26, "ra": 0.36, "rb": 0.55, "rw": 0.57, "hf": 0.55, "belt": 0.58, "deck": 0.58, "roof_w": 0.86, "win": 1, "axle": [0.16, 0.78], "bed": 0.6},
	"van": {"ws": 0.11, "ra": 0.24, "rb": 0.99, "rw": 1.0, "hf": 0.42, "belt": 0.48, "deck": 0.48, "roof_w": 0.93, "win": 1, "solid_after": 0.36, "axle": [0.16, 0.8]},
	"sports": {"ws": 0.38, "ra": 0.53, "rb": 0.69, "rw": 0.85, "hf": 0.45, "belt": 0.62, "deck": 0.66, "roof_w": 0.72, "win": 1, "axle": [0.18, 0.8]},
	"bus": {"ws": 0.02, "ra": 0.04, "rb": 0.99, "rw": 1.0, "hf": 0.4, "belt": 0.38, "deck": 0.38, "roof_w": 0.97, "win": 7, "axle": [0.13, 0.76]},
}


static func build(id: String, paint: Color) -> Dictionary:
	var d := VehicleDB.get_def(id)
	match String(d.get("class", "car")):
		"bike":
			return _bike(id, d, paint)
		"boat":
			return _boat(id, d, paint)
		"plane":
			return _plane(d, paint)
		"heli":
			return _heli(d, paint)
	return _car(id, d, paint)


static func _lerp_table(t: Array, x: float) -> float:
	for k in t.size() - 1:
		var a: Vector2 = t[k]
		var b: Vector2 = t[k + 1]
		if x <= b.x:
			return lerpf(a.y, b.y, clampf((x - a.x) / maxf(b.x - a.x, 1e-5), 0.0, 1.0))
	return (t[t.size() - 1] as Vector2).y


# ------------------------------------------------------------------ cars
static func _car(id: String, d: Dictionary, paint: Color) -> Dictionary:
	var st: Dictionary = STYLES[d.style]
	var L: float = d.len
	var W: float = d.wid * 0.5
	var H: float = d.hgt
	var is_bus: bool = d.style == "bus"
	var wheel_r: float = 0.5 if is_bus else (0.38 if d.style in ["suv", "pickup"] else (0.36 if d.style == "van" else 0.33))
	var sill := wheel_r * 0.85
	var zf := func(f: float) -> float: return -L * 0.5 + f * L
	var body := VMesh.new()
	var lower := paint.darkened(0.05)
	# Station list: dense around the wheel arches so the openings are round.
	var fr: Array = [0.0, 0.025, 0.06, 0.1]
	for ax in st.axle:
		for o in [-0.11, -0.085, -0.055, -0.02, 0.02, 0.055, 0.085, 0.11]:
			fr.append(float(ax) + o * (4.6 / L) * (0.75 if is_bus else 1.0))
	fr.append_array([st.ws, st.rw, 0.94, 0.975, 1.0])
	if st.has("bed"):
		fr.append(st.bed)
	fr.sort()
	var tops := [Vector2(0.0, st.hf * 0.82), Vector2(0.04, st.hf), Vector2(st.ws, st.belt * 0.97), Vector2(st.rw, st.belt), Vector2(0.96, st.deck), Vector2(1.0, st.deck * 0.84)]
	var widths := [Vector2(0.0, 0.86), Vector2(0.06, 0.97), Vector2(0.2, 1.0), Vector2(0.86, 1.0), Vector2(0.97, 0.97), Vector2(1.0, 0.9)]
	var rings: Array = []
	var last := -1.0
	for f in fr:
		if f - last < 0.004:
			continue
		last = f
		var arch := 0.0
		for ax in st.axle:
			var dz: float = absf(f - float(ax)) * L
			var rr := wheel_r + 0.06
			if dz < rr:
				arch = maxf(arch, sqrt(rr * rr - dz * dz))
		var y0 := maxf(sill * (0.85 if f < 0.03 or f > 0.97 else 1.0), wheel_r + arch * 0.98 if arch > 0.0 else 0.0)
		var yt: float = _lerp_table(tops, f) * H
		y0 = minf(y0, yt - 0.12)
		var w: float = _lerp_table(widths, f) * W
		var ym := y0 + (yt - y0) * 0.45
		var z: float = zf.call(f)
		rings.append(PackedVector3Array([Vector3(w * 0.985, y0, z), Vector3(w, ym, z), Vector3(w * 0.97, yt - 0.06, z), Vector3(w * 0.87, yt, z),
			Vector3(-w * 0.87, yt, z), Vector3(-w * 0.97, yt - 0.06, z), Vector3(-w, ym, z), Vector3(-w * 0.985, y0, z)]))
	body.loft(rings, paint, false, true)
	# floor pan + inner wheel wells (so you can't see through the car from low angles)
	body.abox(Vector3(0, sill + 0.02, 0), Vector3(W * 1.9, 0.05, L * 0.94), TRIM)
	# cabin / greenhouse
	var yb: float = st.belt * H
	var yr := H
	var wb := W * 0.95
	var wr: float = W * st.roof_w
	var zws: float = zf.call(st.ws)
	var zra: float = zf.call(st.ra)
	var zrb: float = zf.call(st.rb)
	var zrw: float = zf.call(st.rw)
	var pw := 0.08 if not is_bus else 0.12
	var glass: Array = []
	# roof (double sided so it is not see-through from inside)
	body.quad(Vector3(wr, yr, zra), Vector3(-wr, yr, zra), Vector3(-wr, yr, zrb), Vector3(wr, yr, zrb), paint, true)
	# windshield + rear window frames (pillars) and glass
	for s in [-1.0, 1.0]:
		_pillar(body, Vector3(s * wb, yb, zws), Vector3(s * wr, yr, zra), Vector3(0, 0, pw), paint)
		if st.rw - st.rb > 0.005:
			_pillar(body, Vector3(s * wb, yb, zrw), Vector3(s * wr, yr, zrb), Vector3(0, 0, -pw), paint)
		else:
			_pillar(body, Vector3(s * wb, yb, zrw), Vector3(s * wr, yr, zrb), Vector3(0, 0, -pw), paint)
	glass.append(_pane("windshield", [Vector3(wb - 0.05, yb + 0.02, zws + 0.03), Vector3(-wb + 0.05, yb + 0.02, zws + 0.03), Vector3(-wr + 0.05, yr - 0.02, zra + 0.02), Vector3(wr - 0.05, yr - 0.02, zra + 0.02)]))
	if d.style == "van" or is_bus:
		# solid back with a small window
		body.quad(Vector3(-wb, yb, zrw), Vector3(wb, yb, zrw), Vector3(wr, yr, zrb), Vector3(-wr, yr, zrb), paint, true)
		glass.append(_pane("rear", [Vector3(-wb * 0.6, yb + 0.25, zrw + 0.01), Vector3(wb * 0.6, yb + 0.25, zrw + 0.01), Vector3(wr * 0.6, yr - 0.15, zrb + 0.01), Vector3(-wr * 0.6, yr - 0.15, zrb + 0.01)]))
	else:
		glass.append(_pane("rear", [Vector3(-wb + 0.05, yb + 0.02, zrw - 0.03), Vector3(wb - 0.05, yb + 0.02, zrw - 0.03), Vector3(wr - 0.05, yr - 0.02, zrb - 0.02), Vector3(-wr + 0.05, yr - 0.02, zrb - 0.02)]))
	# side windows split by B/C pillars
	var n: int = st.win
	var solid_after: float = st.get("solid_after", 2.0)
	for s in [-1.0, 1.0]:
		for k in n:
			var t0 := float(k) / n
			var t1 := float(k + 1) / n
			var zb0 := lerpf(zws, zrw, t0)
			var zb1 := lerpf(zws, zrw, t1)
			var zt0 := lerpf(zra, zrb, t0)
			var zt1 := lerpf(zra, zrb, t1)
			if k > 0:
				_pillar(body, Vector3(s * wb, yb, zb0), Vector3(s * wr, yr, zt0), Vector3(0, 0, pw * 0.5), paint)
				_pillar(body, Vector3(s * wb, yb, zb0), Vector3(s * wr, yr, zt0), Vector3(0, 0, -pw * 0.5), paint)
			var a := Vector3(s * wb, yb + 0.03, zb0 + pw * 0.6)
			var b := Vector3(s * wb, yb + 0.03, zb1 - pw * 0.6)
			var c := Vector3(s * wr, yr - 0.04, zt1 - pw * 0.6)
			var e := Vector3(s * wr, yr - 0.04, zt0 + pw * 0.6)
			if t0 >= solid_after - 0.01:
				body.quad(a, b, c, e, paint, true)
			else:
				glass.append(_pane("%s%d" % ["R" if s > 0 else "L", k], [a, b, c, e] if s > 0 else [b, a, e, c]))
	# pickup bed walls
	if st.has("bed"):
		var z0: float = zf.call(st.bed)
		var z1 := L * 0.5 - 0.06
		for s in [-1.0, 1.0]:
			body.abox(Vector3(s * (W - 0.05), yb + 0.18, (z0 + z1) * 0.5), Vector3(0.08, 0.36, z1 - z0), paint)
		body.abox(Vector3(0, yb + 0.18, z1), Vector3(W * 1.9, 0.36, 0.08), paint)
		body.abox(Vector3(0, yb - 0.02, (z0 + z1) * 0.5), Vector3(W * 1.85, 0.04, z1 - z0), TRIM)
	# interior: dashboard, seats, steering wheel (visible through the glass)
	var front_z := lerpf(zws, zrw, 0.36 if not is_bus else 0.04)
	body.abox(Vector3(0, yb - 0.08, zws + 0.22), Vector3(wb * 1.85, 0.26, 0.42), DASH)
	var seat_x := -W * 0.42 if not is_bus else -W * 0.55
	var rows: Array = [front_z]
	if int(d.seats) > 2 and not is_bus:
		rows.append(lerpf(zws, zrw, 0.8))
	for rz in rows:
		var xs: Array = [seat_x, -seat_x] if rz == front_z else [-W * 0.4, 0.0, W * 0.4]
		for sx in xs:
			body.abox(Vector3(sx, sill + 0.28, rz), Vector3(0.48 if rz == front_z else 0.42, 0.14, 0.5), SEAT)
			body.box(Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(sx, sill + 0.62, rz + 0.26)), Vector3(0.48 if rz == front_z else 0.42, 0.62, 0.12), SEAT)
	if is_bus:
		for k in 8:
			for sx in [-W * 0.55, W * 0.55]:
				var bz := lerpf(zws, zrw, 0.2 + k * 0.095)
				body.abox(Vector3(sx, sill + 0.3, bz), Vector3(0.8, 0.14, 0.45), Color(0.2, 0.3, 0.55))
				body.abox(Vector3(sx, sill + 0.65, bz + 0.22), Vector3(0.8, 0.6, 0.1), Color(0.2, 0.3, 0.55))
	var wheel_c := Vector3(seat_x, yb + 0.02, front_z - 0.42)
	var wax := Vector3(0, 0.45, -1).normalized()
	body.cylinder(wheel_c + Vector3(0, -0.12, -0.2), wax, 0.03, 0.03, 0.4, TRIM, 6, false)
	var sw := VMesh.new()
	sw.cylinder(Vector3.ZERO, wax, 0.19, 0.19, 0.035, TRIM, 16, false)
	sw.cylinder(Vector3.ZERO, wax, 0.165, 0.165, 0.036, TRIM, 16, false)
	sw.cylinder(Vector3.ZERO, wax, 0.05, 0.05, 0.05, Color(0.2, 0.2, 0.22), 10, true)
	var wu := wax.cross(Vector3.RIGHT).normalized()
	for k in 3:
		var a := PI * 0.5 + k * TAU / 3.0
		var dirv := (Vector3.RIGHT * cos(a) + wu * sin(a)).normalized()
		sw.box(Transform3D(Basis(dirv, wax.cross(dirv).normalized(), wax).orthonormalized(), dirv * 0.1), Vector3(0.2, 0.025, 0.02), TRIM)
	# details: grille, plates, mirrors, door seams, handles
	var zfront: float = -L * 0.5
	var zrear: float = L * 0.5
	body.abox(Vector3(0, st.hf * H * 0.66, zfront - 0.005), Vector3(W * 0.9, H * 0.12, 0.03), TRIM)
	body.abox(Vector3(0, st.hf * H * 0.4, zfront - 0.012), Vector3(0.52, 0.12, 0.02), PLATE)
	body.abox(Vector3(0, st.deck * H * 0.6, zrear + 0.012), Vector3(0.52, 0.12, 0.02), PLATE)
	for s in [-1.0, 1.0]:
		body.abox(Vector3(s * (wb + 0.12), yb + 0.08, zws + 0.12), Vector3(0.18, 0.12, 0.08), paint.darkened(0.25))
		var doors := 2 if int(d.seats) > 2 and not d.style in ["van", "bus"] else 1
		for k in doors + 1:
			var dz := lerpf(zws + 0.02, lerpf(zws, zrw, 0.98 if doors == 2 else 0.62), float(k) / doors)
			body.quad(Vector3(s * (W + 0.004), sill + 0.06, dz - 0.008), Vector3(s * (W + 0.004), sill + 0.06, dz + 0.008),
				Vector3(s * (W * 0.98 + 0.004), yb - 0.02, dz + 0.008), Vector3(s * (W * 0.98 + 0.004), yb - 0.02, dz - 0.008), TRIM, true)
			if k < doors:
				body.abox(Vector3(s * (W + 0.01), yb - 0.12, dz + 0.22 if k == 0 else dz + 0.2), Vector3(0.02, 0.03, 0.14), CHROME)
	# special roofs
	var extra := {"steering": {"mesh": sw, "pos": wheel_c, "axis": wax}, "cluster": Vector3(seat_x, yb + 0.07, zws + 0.4),
		"mirror": Vector3(0, yr - 0.14, zra + 0.3)}
	if d.get("police", false) or id == "ambulance":
		extra["lightbar"] = Vector3(0, yr + 0.08, lerpf(zra, zrb, 0.45))
		if id == "police":
			for s in [-1.0, 1.0]:
				body.quad(Vector3(s * (W + 0.006), sill + 0.1, zws + 0.1), Vector3(s * (W + 0.006), sill + 0.1, zrw - 0.3),
					Vector3(s * (W * 0.985 + 0.006), yb - 0.08, zrw - 0.3), Vector3(s * (W * 0.985 + 0.006), yb - 0.08, zws + 0.1), Color(0.93, 0.93, 0.93), true)
	if id == "taxi":
		body.abox(Vector3(0, yr + 0.12, lerpf(zra, zrb, 0.4)), Vector3(0.6, 0.2, 0.25), Color(1.0, 0.95, 0.6))
	if id == "ambulance":
		for s in [-1.0, 1.0]:
			body.quad(Vector3(s * (W + 0.006), yb - 0.3, zws), Vector3(s * (W + 0.006), yb - 0.3, zrear - 0.2),
				Vector3(s * (W + 0.006), yb - 0.1, zrear - 0.2), Vector3(s * (W + 0.006), yb - 0.1, zws), Color(0.85, 0.12, 0.12), true)
	# bumpers (detachable)
	var bumpers: Array = []
	for which in [-1.0, 1.0]:
		var bm := VMesh.new()
		var bz: float = which * (L * 0.5 + 0.03)
		bm.abox(Vector3(0, sill + 0.12, bz), Vector3(W * 1.96, 0.22, 0.16), Color(0.2, 0.2, 0.22) if d.style != "sports" else paint)
		bumpers.append({"name": "BumperF" if which < 0 else "BumperR", "mesh": bm, "center": Vector3(0, sill + 0.12, bz)})
	var lf: Array = [Vector3(-W * 0.68, st.hf * H * 0.82, zfront + 0.02), Vector3(W * 0.68, st.hf * H * 0.82, zfront + 0.02)]
	var lr: Array = [Vector3(-W * 0.74, st.deck * H * 0.82, zrear - 0.02), Vector3(W * 0.74, st.deck * H * 0.82, zrear - 0.02)]
	var wheels: Array = []
	for k in 2:
		var az: float = zf.call(float(st.axle[k]))
		for s in [-1.0, 1.0]:
			wheels.append({"pos": Vector3(s * (W - 0.11), wheel_r, az), "radius": wheel_r, "width": 0.24 if not is_bus else 0.32, "steer": k == 0, "drive": k == 1 or d.style in ["suv", "pickup", "jeep"]})
	var shapes: Array = [{"center": Vector3(0, (sill + yb) * 0.5 + 0.05, 0), "size": Vector3(W * 1.94, yb - sill + 0.1, L * 0.97)}]
	if not st.has("bed") or true:
		shapes.append({"center": Vector3(0, (yb + yr) * 0.5, (zra + zrb) * 0.5), "size": Vector3(wr * 2.0, yr - yb, maxf(zrb - zra, 0.5) + 0.3)})
	return {"body": body, "glass": glass, "bumpers": bumpers, "lights_front": lf, "lights_rear": lr, "wheels": wheels,
		"seat": Vector3(seat_x, sill + 0.36, front_z + 0.05), "exit": Vector3(-W - 0.8, 0.0, front_z), "shapes": shapes,
		"spinners": [], "extra": extra, "height": H}


## A pillar strip from a (belt) to b (roof), `off` gives its width direction.
static func _pillar(m: VMesh, a: Vector3, b: Vector3, off: Vector3, col: Color) -> void:
	var out := Vector3(signf(a.x) * 0.02, 0, 0)
	m.quad(a + out, a + off + out, b + off + out, b + out, col, true)


static func _pane(pname: String, pts: Array) -> Dictionary:
	var g := VMesh.new()
	g.quad(pts[0], pts[1], pts[2], pts[3], Color(1, 1, 1), true)
	var c: Vector3 = (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25
	return {"name": pname, "mesh": g, "center": c}


# ------------------------------------------------------------------ bikes
## Motorbike / bicycle. Physics uses two narrow wheel pairs (stable raycast vehicle);
## visually they read as single wheels. Handlebars are the "steering" part.
static func _bike(id: String, d: Dictionary, paint: Color) -> Dictionary:
	var L: float = d.len
	var moto: bool = d.style == "moto"
	var r := 0.31 if moto else 0.34
	var body := VMesh.new()
	var metal := Color(0.55, 0.56, 0.58)
	var zf := -L * 0.5 + r + 0.05
	var zr := L * 0.5 - r - 0.05
	var head := Vector3(0, r + 0.55 if moto else r + 0.48, zf + 0.16)
	if moto:
		# frame, tank, engine, seat, exhaust, fenders, headlight
		body.cylinder((head + Vector3(0, r, zf)) * 0.5, (head - Vector3(0, r, zf)).normalized(), 0.025, 0.025, head.distance_to(Vector3(0, r, zf)), metal, 8, false)
		body.box(Transform3D(Basis(Vector3.RIGHT, -0.15), Vector3(0, r + 0.5, -0.12)), Vector3(0.26, 0.2, 0.5), paint)
		body.abox(Vector3(0, r + 0.18, 0.05), Vector3(0.24, 0.3, 0.42), Color(0.18, 0.18, 0.2))
		body.box(Transform3D(Basis(Vector3.RIGHT, 0.08), Vector3(0, r + 0.5, 0.32)), Vector3(0.24, 0.08, 0.55), Color(0.08, 0.08, 0.09))
		body.cylinder(Vector3(0.16, r + 0.05, 0.35), Vector3(0, 0.25, 1).normalized(), 0.045, 0.04, 0.7, metal, 8, true)
		body.box(Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3(0, r + 0.28, zr + 0.05)), Vector3(0.16, 0.04, 0.5), paint)
		body.abox(Vector3(0, r + 0.32, zf), Vector3(0.12, 0.04, 0.4), paint)
		body.abox(Vector3(0, r, (zf + zr) * 0.5 + 0.1), Vector3(0.05, 0.05, zr - zf - 0.3), metal)
	else:
		# diamond frame
		var bb := Vector3(0, r, 0.0)
		var seat := Vector3(0, r + 0.5, 0.12)
		var rear := Vector3(0, r, zr)
		for pair in [[bb, seat], [bb, head], [seat, head], [seat, rear], [bb, rear]]:
			var a: Vector3 = pair[0]
			var b: Vector3 = pair[1]
			body.cylinder((a + b) * 0.5, (b - a).normalized(), 0.018, 0.018, a.distance_to(b), paint, 6, false)
		body.cylinder((head + Vector3(0, r, zf)) * 0.5, (head - Vector3(0, r, zf)).normalized(), 0.016, 0.016, head.distance_to(Vector3(0, r, zf)), metal, 6, false)
		body.abox(seat + Vector3(0, 0.04, 0), Vector3(0.14, 0.05, 0.24), Color(0.1, 0.1, 0.1))
		body.cylinder(bb, Vector3.RIGHT, 0.07, 0.07, 0.03, metal, 10, true)
	# handlebars (turn with the steering)
	var bars := VMesh.new()
	bars.cylinder(Vector3(0, 0.0, 0.0), Vector3.RIGHT, 0.014, 0.014, 0.62 if moto else 0.5, Color(0.1, 0.1, 0.1), 6, true)
	bars.cylinder(Vector3(0, -0.12, -0.02), Vector3.UP, 0.02, 0.02, 0.24, metal, 6, false)
	var wheels: Array = []
	for z in [zf, zr]:
		for s in [-1.0, 1.0]:
			wheels.append({"pos": Vector3(s * 0.045, r, z), "radius": r, "width": 0.07 if moto else 0.035, "steer": z == zf, "drive": z == zr})
	var lf: Array = [Vector3(0, r + 0.5, zf - 0.12)] if moto else []
	var lr: Array = [Vector3(0, r + 0.45, zr + 0.25)] if moto else [Vector3(0, r + 0.42, zr + 0.05)]
	var shapes: Array = [{"center": Vector3(0, r + 0.32, 0), "size": Vector3(0.36, 0.55, L * 0.9)}]
	return {"body": body, "glass": [], "bumpers": [], "lights_front": lf if not lf.is_empty() else [Vector3(0, r + 0.4, zf)], "lights_rear": lr, "wheels": wheels,
		"seat": Vector3(0, r + 0.62 if moto else r + 0.58, 0.22 if moto else 0.12), "exit": Vector3(-0.9, 0.0, 0.0), "shapes": shapes, "spinners": [],
		"extra": {"steering": {"mesh": bars, "pos": head + Vector3(0, 0.06, 0), "axis": Vector3(0, 1, -0.25).normalized()}}, "height": d.hgt}


# ------------------------------------------------------------------ boats
static func _boat(id: String, d: Dictionary, paint: Color) -> Dictionary:
	var L: float = d.len
	var W: float = d.wid * 0.5
	var H: float = d.hgt
	var body := VMesh.new()
	var stations := [[0.0, 0.04, 1.05, 0.75], [0.07, 0.42, 1.0, 0.32], [0.2, 0.78, 0.96, 0.12], [0.4, 0.97, 0.92, 0.02], [0.7, 1.0, 0.9, 0.0], [1.0, 0.95, 0.9, 0.06]]
	var rings: Array = []
	var cols: Array = []
	for s in stations:
		var z: float = -L * 0.5 + float(s[0]) * L
		var w: float = W * float(s[1])
		var yt: float = H * float(s[2])
		var yk: float = H * float(s[3])
		var yc := yk + (yt - yk) * 0.3
		rings.append(PackedVector3Array([Vector3(-w, yt, z), Vector3(-w * 0.93, yc, z), Vector3(0, yk, z), Vector3(w * 0.93, yc, z), Vector3(w, yt, z)]))
	body.loft(rings, paint, false, true)
	# waterline stripe + deck
	for k in rings.size() - 1:
		var A: PackedVector3Array = rings[k]
		var B: PackedVector3Array = rings[k + 1]
		body.quad(A[3] + Vector3(0.01, 0, 0), B[3] + Vector3(0.01, 0, 0), B[3] + Vector3(0.01, 0.12, 0), A[3] + Vector3(0.01, 0.12, 0), Color(0.15, 0.25, 0.5))
		body.quad(B[1] - Vector3(0.01, 0, 0), A[1] - Vector3(0.01, 0, 0), A[1] + Vector3(-0.01, 0.12, 0), B[1] + Vector3(-0.01, 0.12, 0), Color(0.15, 0.25, 0.5))
		var y := H * 0.62
		var wa: float = (A[4].x) * 0.94
		var wbb: float = (B[4].x) * 0.94
		body.quad(Vector3(wa, y, A[0].z), Vector3(-wa, y, A[0].z), Vector3(-wbb, y, B[0].z), Vector3(wbb, y, B[0].z), Color(0.78, 0.7, 0.55))
	var glass: Array = []
	var seat := Vector3(-W * 0.3, H * 0.62 + 0.3, L * 0.1)
	var spinners: Array = []
	if d.get("open", false):
		body.abox(Vector3(0, H * 0.75, L * 0.12), Vector3(0.45, 0.22, 1.1), Color(0.1, 0.1, 0.12))
		body.cylinder(Vector3(0, H * 0.95, -L * 0.12), Vector3.RIGHT, 0.03, 0.03, 0.7, TRIM, 6)
		seat = Vector3(0, H * 0.75 + 0.1, L * 0.12)
	elif d.get("cabin", false):
		var cz := -L * 0.05
		body.abox(Vector3(0, H * 0.62 + 1.05, cz), Vector3(W * 1.5, 2.1, 2.4), Color(0.95, 0.95, 0.93))
		body.abox(Vector3(0, H * 0.62 + 2.15, cz), Vector3(W * 1.6, 0.1, 2.6), paint)
		glass.append(_pane("windshield", [Vector3(W * 0.7, H * 0.62 + 1.2, cz - 1.21), Vector3(-W * 0.7, H * 0.62 + 1.2, cz - 1.21), Vector3(-W * 0.7, H * 0.62 + 1.95, cz - 1.21), Vector3(W * 0.7, H * 0.62 + 1.95, cz - 1.21)]))
		for s in [-1.0, 1.0]:
			var x: float = s * (W * 0.75 + 0.01)
			var pts := [Vector3(x, H * 0.62 + 1.2, cz - 0.9), Vector3(x, H * 0.62 + 1.2, cz + 0.6), Vector3(x, H * 0.62 + 1.9, cz + 0.6), Vector3(x, H * 0.62 + 1.9, cz - 0.9)]
			glass.append(_pane("L0" if s < 0 else "R0", pts if s > 0 else [pts[1], pts[0], pts[3], pts[2]]))
		body.cylinder(Vector3(0, H + 3.4, cz + 1.6), Vector3.UP, 0.06, 0.04, 4.2, Color(0.85, 0.85, 0.82), 6)
		body.abox(Vector3(0, H * 0.62 + 0.5, L * 0.36), Vector3(W * 1.4, 0.35, 1.4), Color(0.4, 0.35, 0.3))
		seat = Vector3(-W * 0.3, H * 0.62 + 0.35, cz - 0.4)
	else:
		# speedboat: console, raked windshield, bench seats
		var cz2 := -L * 0.08
		body.abox(Vector3(-W * 0.3, H * 0.62 + 0.4, cz2), Vector3(0.7, 0.8, 0.5), Color(0.9, 0.9, 0.9))
		body.cylinder(Vector3(-W * 0.3, H * 0.62 + 0.85, cz2 + 0.15), Vector3(0, 0.6, 1).normalized(), 0.17, 0.17, 0.04, TRIM, 12)
		glass.append(_pane("windshield", [Vector3(W * 0.85, H * 0.95, cz2 - 0.35), Vector3(-W * 0.85, H * 0.95, cz2 - 0.35), Vector3(-W * 0.75, H * 0.95 + 0.42, cz2 - 0.05), Vector3(W * 0.75, H * 0.95 + 0.42, cz2 - 0.05)]))
		for bz in [cz2 + 0.8, L * 0.32]:
			body.abox(Vector3(0, H * 0.62 + 0.2, bz), Vector3(W * 1.6, 0.25, 0.6), Color(0.92, 0.88, 0.8))
			body.abox(Vector3(0, H * 0.62 + 0.5, bz + 0.3), Vector3(W * 1.6, 0.5, 0.1), Color(0.92, 0.88, 0.8))
		seat = Vector3(-W * 0.3, H * 0.62 + 0.35, cz2 + 0.75)
	# outboard / stern drive
	body.abox(Vector3(0, H * 0.6, L * 0.5 + 0.15), Vector3(0.45, 0.8, 0.4), Color(0.12, 0.12, 0.14))
	var shapes: Array = [{"center": Vector3(0, H * 0.5, 0), "size": Vector3(W * 1.9, H, L * 0.95)}]
	return {"body": body, "glass": glass, "bumpers": [], "lights_front": [Vector3(0, H * 1.0, -L * 0.45)], "lights_rear": [Vector3(0, H * 0.9, L * 0.48)],
		"wheels": [], "seat": seat, "exit": Vector3(-W - 1.2, H * 0.6, 0), "shapes": shapes, "spinners": spinners, "extra": {}, "height": H}


# ------------------------------------------------------------------ aircraft
static func _plane(d: Dictionary, paint: Color) -> Dictionary:
	var L: float = d.len
	var body := VMesh.new()
	var stripe := Color(0.15, 0.3, 0.6)
	# fuselage: stations [z frac, half width, bottom y, top y]
	var st := [[0.0, 0.32, 1.05, 1.6], [0.08, 0.5, 0.95, 1.75], [0.25, 0.58, 0.9, 2.15], [0.48, 0.58, 0.92, 2.2], [0.62, 0.42, 1.1, 2.0], [0.85, 0.2, 1.45, 1.85], [1.0, 0.1, 1.6, 1.78]]
	var rings: Array = []
	for s in st:
		var z: float = -L * 0.5 + float(s[0]) * L
		var w: float = s[1]
		var y0: float = s[2]
		var y1: float = s[3]
		var ym := (y0 + y1) * 0.5
		rings.append(PackedVector3Array([Vector3(w * 0.7, y0, z), Vector3(w, ym - (y1 - y0) * 0.2, z), Vector3(w, ym + (y1 - y0) * 0.2, z), Vector3(w * 0.7, y1, z),
			Vector3(-w * 0.7, y1, z), Vector3(-w, ym + (y1 - y0) * 0.2, z), Vector3(-w, ym - (y1 - y0) * 0.2, z), Vector3(-w * 0.7, y0, z)]))
	body.loft(rings, paint, true, true)
	# cheat line stripe along both sides
	body.abox(Vector3(0.585, 1.45, -L * 0.1), Vector3(0.02, 0.12, L * 0.55), stripe)
	body.abox(Vector3(-0.585, 1.45, -L * 0.1), Vector3(0.02, 0.12, L * 0.55), stripe)
	# high wing with struts
	var wz := -L * 0.5 + 0.3 * L
	body.box(Transform3D(Basis.IDENTITY, Vector3(0, 2.28, wz + 0.55)), Vector3(d.wid, 0.14, 1.5), paint)
	for s in [-1.0, 1.0]:
		body.abox(Vector3(s * (float(d.wid) * 0.5 - 0.3), 2.28, wz + 0.55), Vector3(0.6, 0.16, 1.52), stripe)
		body.cylinder(Vector3(s * 1.5, 1.6, wz + 0.6), Vector3(s * 1.9, 1.25, 0).normalized(), 0.035, 0.035, 2.3, Color(0.7, 0.7, 0.72), 6, false)
	# tail
	var tz := L * 0.5 - 0.45
	body.abox(Vector3(0, 1.78, tz), Vector3(3.4, 0.09, 0.9), paint)
	body.box(Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0, 2.35, tz + 0.05)), Vector3(0.08, 1.25, 1.0), paint)
	body.abox(Vector3(0, 2.5, tz + 0.2), Vector3(0.1, 0.5, 0.6), stripe)
	# cabin interior + panel
	body.abox(Vector3(0, 1.6, -L * 0.5 + 0.25 * L), Vector3(1.0, 0.3, 0.3), DASH)
	for sx in [-0.3, 0.3]:
		body.abox(Vector3(sx, 1.15, -L * 0.5 + 0.4 * L), Vector3(0.45, 0.12, 0.45), SEAT)
		body.abox(Vector3(sx, 1.45, -L * 0.5 + 0.44 * L + 0.2), Vector3(0.45, 0.6, 0.1), SEAT)
	# landing gear
	var gear := [Vector3(0, 0.28, -L * 0.5 + 0.9), Vector3(-1.1, 0.32, wz + 0.9), Vector3(1.1, 0.32, wz + 0.9)]
	for g in gear:
		body.cylinder(g, Vector3.RIGHT, 0.28 if g.x != 0.0 else 0.22, 0.28 if g.x != 0.0 else 0.22, 0.16, TRIM, 12)
		body.cylinder((g + Vector3(g.x * -0.45, 0.95, 0)) * 0.5 + Vector3(0, 0.15, 0), (Vector3(g.x * -0.45, 0.95, 0) - g).normalized(), 0.04, 0.04, (Vector3(g.x * -0.45, 0.95, 0) - g).length(), Color(0.6, 0.6, 0.62), 6, false)
	# glass: windshield + side windows
	var z0 := -L * 0.5 + 0.25 * L
	var z1 := -L * 0.5 + 0.48 * L
	var glass: Array = [_pane("windshield", [Vector3(0.52, 1.75, z0 + 0.05), Vector3(-0.52, 1.75, z0 + 0.05), Vector3(-0.5, 2.18, z0 + 0.45), Vector3(0.5, 2.18, z0 + 0.45)])]
	for s in [-1.0, 1.0]:
		var x: float = s * 0.6
		var pts := [Vector3(x, 1.62, z0 + 0.35), Vector3(x, 1.62, z1), Vector3(x, 2.05, z1), Vector3(x, 2.05, z0 + 0.5)]
		glass.append(_pane("L0" if s < 0 else "R0", pts if s > 0 else [pts[1], pts[0], pts[3], pts[2]]))
	# propeller (spins)
	var prop := VMesh.new()
	prop.cylinder(Vector3(0, 0, -0.12), Vector3.FORWARD, 0.0, 0.16, 0.3, Color(0.8, 0.8, 0.82), 10, true)
	prop.box(Transform3D(Basis(Vector3.FORWARD, 0.0), Vector3(0, 0, 0)), Vector3(0.12, 1.85, 0.04), TRIM)
	var shapes: Array = [{"center": Vector3(0, 1.55, 0), "size": Vector3(1.2, 1.2, L * 0.92)}, {"center": Vector3(0, 2.28, wz + 0.55), "size": Vector3(d.wid, 0.18, 1.5)},
		{"center": Vector3(0, 1.8, tz), "size": Vector3(3.4, 0.15, 0.9)}]
	return {"body": body, "glass": glass, "bumpers": [], "lights_front": [Vector3(-float(d.wid) * 0.5, 2.28, wz), Vector3(float(d.wid) * 0.5, 2.28, wz)], "lights_rear": [Vector3(0, 2.9, tz + 0.4)],
		"wheels": [], "gear": gear, "seat": Vector3(-0.3, 1.25, -L * 0.5 + 0.4 * L), "exit": Vector3(-1.6, 0.0, -L * 0.1), "shapes": shapes,
		"spinners": [{"name": "Prop", "mesh": prop, "pos": Vector3(0, 1.35, -L * 0.5 - 0.05), "axis": Vector3.FORWARD, "rpm": 2400.0}], "extra": {"cluster": Vector3(-0.3, 1.78, -L * 0.5 + 0.25 * L + 0.18)}, "height": 2.9}


static func _heli(d: Dictionary, paint: Color) -> Dictionary:
	var body := VMesh.new()
	var st := [[-2.4, 0.25, 0.85, 1.4], [-2.1, 0.62, 0.65, 2.05], [-1.2, 0.8, 0.6, 2.45], [0.4, 0.8, 0.62, 2.5], [1.3, 0.55, 0.9, 2.3], [1.9, 0.25, 1.5, 2.1]]
	var rings: Array = []
	for s in st:
		var z: float = s[0]
		var w: float = s[1]
		var y0: float = s[2]
		var y1: float = s[3]
		var ym := (y0 + y1) * 0.5
		rings.append(PackedVector3Array([Vector3(w * 0.7, y0, z), Vector3(w, ym - (y1 - y0) * 0.25, z), Vector3(w, ym + (y1 - y0) * 0.25, z), Vector3(w * 0.6, y1, z),
			Vector3(-w * 0.6, y1, z), Vector3(-w, ym + (y1 - y0) * 0.25, z), Vector3(-w, ym - (y1 - y0) * 0.25, z), Vector3(-w * 0.7, y0, z)]))
	body.loft(rings, paint, true, true)
	# tail boom, fin, stabilizer
	body.cylinder(Vector3(0, 1.85, 3.6), Vector3.BACK, 0.25, 0.12, 3.6, paint, 10)
	body.box(Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 2.4, 5.35)), Vector3(0.08, 1.1, 0.7), paint)
	body.abox(Vector3(0, 1.85, 4.6), Vector3(1.4, 0.06, 0.4), paint)
	# mast + engine cowl
	body.abox(Vector3(0, 2.6, 0.2), Vector3(0.9, 0.3, 1.6), paint.darkened(0.2))
	body.cylinder(Vector3(0, 2.9, 0.0), Vector3.UP, 0.08, 0.08, 0.4, CHROME, 8)
	# skids
	for s in [-1.0, 1.0]:
		body.cylinder(Vector3(s * 0.95, 0.08, -0.2), Vector3.BACK, 0.05, 0.05, 3.6, Color(0.25, 0.25, 0.27), 8)
		for zz in [-1.0, 0.7]:
			body.cylinder(Vector3(s * 0.8, 0.38, zz), Vector3(-s * 0.4, 1.0, 0).normalized(), 0.04, 0.04, 0.72, Color(0.25, 0.25, 0.27), 6, false)
	# interior
	for sx in [-0.38, 0.38]:
		body.abox(Vector3(sx, 0.95, -0.8), Vector3(0.45, 0.12, 0.45), SEAT)
		body.abox(Vector3(sx, 1.3, -0.55), Vector3(0.45, 0.6, 0.1), SEAT)
	body.abox(Vector3(0, 1.3, -1.75), Vector3(1.1, 0.3, 0.25), DASH)
	var glass: Array = [
		_pane("windshield", [Vector3(0.6, 1.5, -2.08), Vector3(-0.6, 1.5, -2.08), Vector3(-0.62, 2.4, -1.25), Vector3(0.62, 2.4, -1.25)]),
		_pane("chin", [Vector3(-0.5, 0.75, -2.3), Vector3(0.5, 0.75, -2.3), Vector3(0.6, 1.45, -2.1), Vector3(-0.6, 1.45, -2.1)])]
	for s in [-1.0, 1.0]:
		var x: float = s * 0.81
		var pts := [Vector3(x, 1.2, -1.2), Vector3(x, 1.2, 0.3), Vector3(x, 2.2, 0.3), Vector3(x, 2.2, -1.2)]
		glass.append(_pane("L0" if s < 0 else "R0", pts if s > 0 else [pts[1], pts[0], pts[3], pts[2]]))
	var rotor := VMesh.new()
	rotor.cylinder(Vector3.ZERO, Vector3.UP, 0.18, 0.18, 0.15, CHROME, 10)
	for k in 4:
		var a := k * PI * 0.5
		rotor.box(Transform3D(Basis(Vector3.UP, a), Vector3(cos(a), 0, -sin(a)) * 2.6), Vector3(5.0, 0.04, 0.28), Color(0.12, 0.12, 0.13))
	var trot := VMesh.new()
	for k in 2:
		trot.box(Transform3D(Basis(Vector3.RIGHT, k * PI * 0.5), Vector3.ZERO), Vector3(0.04, 1.2, 0.12), Color(0.12, 0.12, 0.13))
	var shapes: Array = [{"center": Vector3(0, 1.55, -0.3), "size": Vector3(1.6, 1.9, 4.2)}, {"center": Vector3(0, 1.85, 3.6), "size": Vector3(0.5, 0.5, 3.6)},
		{"center": Vector3(0, 0.1, -0.2), "size": Vector3(2.0, 0.2, 3.6)}]
	return {"body": body, "glass": glass, "bumpers": [], "lights_front": [Vector3(0, 0.7, -2.2)], "lights_rear": [Vector3(0, 2.9, 5.6)], "wheels": [],
		"seat": Vector3(-0.38, 1.05, -0.8), "exit": Vector3(-1.8, 0.0, -0.6), "shapes": shapes,
		"spinners": [{"name": "Rotor", "mesh": rotor, "pos": Vector3(0, 3.15, 0.0), "axis": Vector3.UP, "rpm": 380.0},
			{"name": "TailRotor", "mesh": trot, "pos": Vector3(0.18, 2.05, 5.45), "axis": Vector3.RIGHT, "rpm": 1800.0}], "extra": {"cluster": Vector3(-0.38, 1.5, -1.6)}, "height": 3.2}


# ------------------------------------------------------------------ wheels
static var _wheel_cache: Dictionary = {}


static func wheel_mesh(radius: float, width: float) -> ArrayMesh:
	var key := "%.2f_%.2f" % [radius, width]
	if _wheel_cache.has(key):
		return _wheel_cache[key]
	var m := VMesh.new()
	m.cylinder(Vector3.ZERO, Vector3.RIGHT, radius, radius, width, Color(0.07, 0.07, 0.075), 16, false)
	m.cylinder(Vector3.ZERO, Vector3.RIGHT, radius * 0.8, radius * 0.8, width * 0.9, Color(0.1, 0.1, 0.1), 16, false)
	for s in [-1.0, 1.0]:
		# rim face with 5 spokes
		m.cylinder(Vector3(s * width * 0.46, 0, 0), Vector3.RIGHT, radius * 0.62, radius * 0.62, 0.02, Color(0.62, 0.63, 0.66), 14, true)
		m.cylinder(Vector3(s * width * 0.49, 0, 0), Vector3.RIGHT, radius * 0.18, radius * 0.18, 0.03, Color(0.4, 0.4, 0.42), 8, true)
		for k in 5:
			var a := k * TAU / 5.0
			m.box(Transform3D(Basis(Vector3.RIGHT, a), Vector3(s * width * 0.5, cos(a) * radius * 0.35, sin(a) * radius * 0.35)), Vector3(0.02, radius * 0.5, 0.05), Color(0.3, 0.3, 0.32))
	var mesh := m.commit()
	_wheel_cache[key] = mesh
	return mesh
