class_name VMesh
extends RefCounted
## Small vertex-coloured mesh builder for vehicles (lofts, boxes, cylinders) that
## can also be dented in place: `dent()` moves vertices near an impact point and
## `commit()` re-uploads the surface, so crashes deform the real bodywork.

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var mesh: ArrayMesh
var _orig := PackedVector3Array()
var max_dent: float = 0.32          ## metres a vertex may move from its original spot


func _v(p: Vector3, n: Vector3, c: Color) -> int:
	verts.append(p)
	normals.append(n)
	colors.append(c)
	return verts.size() - 1


## Quad a-b-c-d (counter-clockwise seen from the front face).
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, double: bool = false) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		n = (c - a).cross(d - a)
	n = n.normalized()
	var i := _v(a, n, col)
	_v(b, n, col)
	_v(c, n, col)
	_v(d, n, col)
	indices.append_array([i, i + 3, i + 2, i, i + 2, i + 1])     # Godot: clockwise = front face
	if double:
		quad(d, c, b, a, col, false)


func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	var i := _v(a, n, col)
	_v(b, n, col)
	_v(c, n, col)
	indices.append_array([i, i + 2, i + 1])


## Oriented box from a transform (centre) and size.
func box(xf: Transform3D, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var p := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
	for k in 8:
		p[k] = xf * p[k]
	quad(p[4], p[5], p[6], p[7], col)   # +z
	quad(p[1], p[0], p[3], p[2], col)   # -z
	quad(p[5], p[1], p[2], p[6], col)   # +x
	quad(p[0], p[4], p[7], p[3], col)   # -x
	quad(p[3], p[7], p[6], p[2], col)   # +y
	quad(p[0], p[1], p[5], p[4], col)   # -y


func abox(center: Vector3, size: Vector3, col: Color) -> void:
	box(Transform3D(Basis.IDENTITY, center), size, col)


## Cylinder along `axis` (unit) centred at `c`.
func cylinder(c: Vector3, axis: Vector3, r0: float, r1: float, length: float, col: Color, segs: int = 12, caps: bool = true) -> void:
	var t := axis.normalized()
	var u := t.cross(Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := t.cross(u)
	var a := c - t * length * 0.5
	var b := c + t * length * 0.5
	for k in segs:
		var a0 := TAU * k / segs
		var a1 := TAU * (k + 1) / segs
		var d0 := u * cos(a0) + w * sin(a0)
		var d1 := u * cos(a1) + w * sin(a1)
		quad(a + d0 * r0, a + d1 * r0, b + d1 * r1, b + d0 * r1, col)
		if caps:
			tri(a, a + d1 * r0, a + d0 * r0, col)
			tri(b, b + d0 * r1, b + d1 * r1, col)


## Skins a list of cross-section rings (same point count). `closed` joins the last
## point of each ring to the first; `caps` fans the first/last ring shut.
func loft(rings: Array, col: Color, closed: bool = true, caps: bool = true, cols: Array = []) -> void:
	var n: int = (rings[0] as PackedVector3Array).size()
	var segs := n if closed else n - 1
	for r in rings.size() - 1:
		var A: PackedVector3Array = rings[r]
		var B: PackedVector3Array = rings[r + 1]
		var c: Color = cols[r] if r < cols.size() else col
		for k in segs:
			var k2 := (k + 1) % n
			quad(A[k], A[k2], B[k2], B[k], c)
	if caps:
		for which in [0, rings.size() - 1]:
			var R: PackedVector3Array = rings[which]
			var ctr := Vector3.ZERO
			for p in R:
				ctr += p
			ctr /= n
			for k in segs:
				var k2 := (k + 1) % n
				if which == 0:
					tri(ctr, R[k2], R[k], col)
				else:
					tri(ctr, R[k], R[k2], col)


func commit() -> ArrayMesh:
	if mesh == null:
		mesh = ArrayMesh.new()
		_orig = verts.duplicate()
	else:
		mesh.clear_surfaces()
	if verts.is_empty():
		return mesh
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## Pushes vertices within `radius` of `p` along `dir` (local space). Returns how
## many vertices moved. Falloff is smooth; each vertex is limited to `max_dent`.
func dent(p: Vector3, dir: Vector3, depth: float, radius: float) -> int:
	if mesh == null:
		return 0
	var moved := 0
	var r2 := radius * radius
	for k in verts.size():
		var d2 := verts[k].distance_squared_to(p)
		if d2 > r2:
			continue
		var f := 1.0 - sqrt(d2) / radius
		var nv := verts[k] + dir * depth * f * f
		var off := nv - _orig[k]
		if off.length() > max_dent:
			nv = _orig[k] + off.normalized() * max_dent
		verts[k] = nv
		moved += 1
	if moved > 0:
		commit()
	return moved


## Average distance the vertices moved (0 = pristine).
func deformation() -> float:
	if _orig.is_empty():
		return 0.0
	var s := 0.0
	for k in verts.size():
		s += verts[k].distance_to(_orig[k])
	return s / verts.size()


## Darken every colour (burnt wreck).
func scorch(amount: float) -> void:
	for k in colors.size():
		colors[k] = colors[k].darkened(amount)
	commit()
