class_name WeaponMesh
extends RefCounted
## Gun / bat models built from boxes and cylinders, barrel along -Z, grip at the origin.
## Returns {mesh: ArrayMesh, muzzle: Vector3}.

static var _cache: Dictionary = {}


static func build(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var m := VMesh.new()
	var black := Color(0.09, 0.09, 0.1)
	var steel := Color(0.32, 0.33, 0.35)
	var wood := Color(0.42, 0.26, 0.13)
	var muzzle := Vector3(0, 0.06, -0.3)
	match id:
		"pistol":
			m.abox(Vector3(0, 0.07, -0.08), Vector3(0.035, 0.045, 0.2), steel)
			m.abox(Vector3(0, 0.035, -0.06), Vector3(0.032, 0.03, 0.17), black)
			m.box(Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(0, -0.02, 0.0)), Vector3(0.03, 0.1, 0.045), black)
			muzzle = Vector3(0, 0.07, -0.19)
		"smg":
			m.abox(Vector3(0, 0.06, -0.12), Vector3(0.05, 0.07, 0.3), black)
			m.cylinder(Vector3(0, 0.07, -0.31), Vector3.FORWARD, 0.012, 0.012, 0.1, steel, 8)
			m.abox(Vector3(0, -0.04, -0.06), Vector3(0.03, 0.14, 0.04), black)
			m.box(Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0, -0.02, 0.02)), Vector3(0.035, 0.1, 0.04), black)
			m.abox(Vector3(0, 0.05, 0.1), Vector3(0.03, 0.04, 0.16), black)
			muzzle = Vector3(0, 0.07, -0.37)
		"shotgun":
			m.cylinder(Vector3(0, 0.07, -0.3), Vector3.FORWARD, 0.016, 0.016, 0.62, steel, 10)
			m.cylinder(Vector3(0, 0.04, -0.22), Vector3.FORWARD, 0.022, 0.022, 0.3, wood, 10)
			m.abox(Vector3(0, 0.05, 0.02), Vector3(0.045, 0.06, 0.18), black)
			m.box(Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(0, 0.02, 0.24)), Vector3(0.045, 0.08, 0.3), wood)
			muzzle = Vector3(0, 0.07, -0.62)
		"rifle":
			m.abox(Vector3(0, 0.06, -0.08), Vector3(0.05, 0.08, 0.36), black)
			m.cylinder(Vector3(0, 0.07, -0.42), Vector3.FORWARD, 0.013, 0.013, 0.32, steel, 8)
			m.abox(Vector3(0, -0.04, -0.12), Vector3(0.035, 0.13, 0.06), black)
			m.box(Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0, -0.03, 0.03)), Vector3(0.035, 0.1, 0.045), black)
			m.abox(Vector3(0, 0.05, 0.24), Vector3(0.04, 0.08, 0.26), black)
			m.abox(Vector3(0, 0.125, -0.05), Vector3(0.025, 0.03, 0.12), steel)
			muzzle = Vector3(0, 0.07, -0.58)
		"bat":
			m.cylinder(Vector3(0, 0, -0.38), Vector3.FORWARD, 0.03, 0.018, 0.8, Color(0.75, 0.6, 0.4), 10)
			muzzle = Vector3(0, 0, -0.78)
		"knife":
			m.abox(Vector3(0, 0, 0.02), Vector3(0.028, 0.03, 0.12), black)
			m.abox(Vector3(0, 0, -0.045), Vector3(0.06, 0.012, 0.015), steel)
			m.abox(Vector3(0, 0.004, -0.14), Vector3(0.006, 0.028, 0.18), Color(0.78, 0.8, 0.82))
			muzzle = Vector3(0, 0, -0.23)
		"revolver":
			m.cylinder(Vector3(0, 0.075, -0.15), Vector3.FORWARD, 0.014, 0.014, 0.2, steel, 8)
			m.cylinder(Vector3(0, 0.065, -0.03), Vector3.FORWARD, 0.026, 0.026, 0.06, steel, 8)
			m.abox(Vector3(0, 0.07, 0.01), Vector3(0.03, 0.05, 0.08), steel)
			m.box(Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, -0.02, 0.04)), Vector3(0.032, 0.11, 0.045), wood)
			muzzle = Vector3(0, 0.075, -0.26)
		"sniper":
			m.abox(Vector3(0, 0.05, -0.02), Vector3(0.05, 0.07, 0.3), Color(0.25, 0.27, 0.2))
			m.cylinder(Vector3(0, 0.065, -0.48), Vector3.FORWARD, 0.012, 0.012, 0.6, black, 8)
			m.cylinder(Vector3(0, 0.13, -0.08), Vector3.FORWARD, 0.022, 0.022, 0.3, black, 10)
			m.abox(Vector3(0, -0.04, -0.06), Vector3(0.03, 0.1, 0.05), black)
			m.box(Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 0.03, 0.3)), Vector3(0.045, 0.1, 0.34), Color(0.25, 0.27, 0.2))
			for sx in [-0.04, 0.04]:
				m.box(Transform3D(Basis(Vector3.BACK, sx * 6.0), Vector3(sx, -0.06, -0.6)), Vector3(0.008, 0.16, 0.008), black)
			muzzle = Vector3(0, 0.065, -0.79)
		"grenade":
			m.cylinder(Vector3(0, 0, 0), Vector3.UP, 0.045, 0.05, 0.1, Color(0.25, 0.32, 0.2), 10)
			m.cylinder(Vector3(0, 0.065, 0), Vector3.UP, 0.016, 0.016, 0.03, steel, 6)
			m.abox(Vector3(0.025, 0.06, 0), Vector3(0.012, 0.05, 0.02), steel)
			muzzle = Vector3(0, 0.08, 0)
		"molotov":
			m.cylinder(Vector3(0, 0, 0), Vector3.UP, 0.04, 0.045, 0.16, Color(0.35, 0.55, 0.3), 10)
			m.cylinder(Vector3(0, 0.12, 0), Vector3.UP, 0.014, 0.025, 0.08, Color(0.35, 0.55, 0.3), 8)
			m.cylinder(Vector3(0, 0.18, 0), Vector3.UP, 0.012, 0.012, 0.06, Color(0.9, 0.85, 0.75), 6)
			muzzle = Vector3(0, 0.2, 0)
		"rpg":
			m.cylinder(Vector3(0, 0.07, -0.25), Vector3.FORWARD, 0.045, 0.045, 1.0, Color(0.3, 0.35, 0.22), 12)
			m.cylinder(Vector3(0, 0.07, -0.78), Vector3.FORWARD, 0.03, 0.06, 0.18, Color(0.32, 0.25, 0.18), 10)
			m.abox(Vector3(0, -0.04, -0.12), Vector3(0.03, 0.12, 0.05), black)
			m.abox(Vector3(0, -0.03, 0.08), Vector3(0.03, 0.1, 0.04), black)
			m.abox(Vector3(-0.06, 0.12, -0.15), Vector3(0.03, 0.05, 0.1), black)
			muzzle = Vector3(0, 0.07, -0.9)
		"rocket":
			m.cylinder(Vector3(0, 0, 0), Vector3.FORWARD, 0.04, 0.04, 0.5, Color(0.35, 0.38, 0.28), 10)
			m.cylinder(Vector3(0, 0, -0.32), Vector3.FORWARD, 0.0, 0.06, 0.16, Color(0.3, 0.32, 0.24), 10)
			for k in 4:
				m.box(Transform3D(Basis(Vector3.FORWARD, PI * 0.5 * k), Vector3(0, 0.05, 0.22)), Vector3(0.004, 0.06, 0.08), black)
			muzzle = Vector3(0, 0, -0.4)
	var out := {"mesh": m.commit(), "muzzle": muzzle}
	_cache[id] = out
	return out
