class_name IslandBlocks
extends DistrictBlocks
## Generators for Ardent Island and the new coasts (0.6 map):
##   blocks : rowhouses (brownstones with stoops), uptown shop corners, two museums,
##            grand hotels, convention center, Neon Square, the Meridian Spire,
##            the Playhouse theatre, Lantern Quarter + its market gate, cast-iron lofts,
##            City Hall, the Ardent Exchange, the ferry terminal, Harbor Point parks
##   open   : Grand Park (16 cells: pond, paths, ballfields, terrace, bandshell...),
##            the north-tip shore parks and the Calder Point lighthouse on the cliffs.
## Ground floors marked "enterable" are real rooms (shell + automatic door + furniture
## + NPC spots); the player walks in and NPCs sit, shop and work inside.

const BROWNSTONE := [Color(0.5, 0.32, 0.25), Color(0.58, 0.38, 0.28), Color(0.45, 0.3, 0.26), Color(0.62, 0.45, 0.34),
	Color(0.7, 0.6, 0.5), Color(0.55, 0.42, 0.38), Color(0.66, 0.52, 0.42), Color(0.42, 0.36, 0.34)]
const LIMESTONE := Color(0.86, 0.83, 0.76)
const PATH_COL := Color(0.74, 0.71, 0.64)
const SHOP_UNITS := [
	["Corner Deli & Grocery", "store", "shop", ["groceries", "food", "shop", "work"], [["Deli clerk", 14]]],
	["Slice Palace Pizza", "restaurant", "restaurant", ["food", "social", "work"], [["Pizza cook", 15], ["Cashier", 13]]],
	["Fresh Cuts Barbershop", "shop", "barber", ["shop", "work", "social"], [["Barber", 17]]],
	["Suds Laundromat", "shop", "laundry", ["shop", "work"], [["Attendant", 12]]],
	["Morning Brew Coffee", "cafe", "cafe", ["coffee", "food", "social", "work"], [["Barista", 14]]],
	["Parkside Books", "shop", "shop", ["shop", "leisure", "work"], [["Bookseller", 14]]],
	["Lucky 8 Noodle Bar", "restaurant", "restaurant", ["food", "social", "work"], [["Cook", 15], ["Server", 13]]],
	["Night Owl Tavern", "bar", "bar", ["nightlife", "social", "food", "work"], [["Bartender", 16]]],
]


# ------------------------------------------------------------------ dispatch
func _build_type(tt: String) -> bool:
	match tt:
		"rowhouses": _rowhouses()
		"uptown_shops": _uptown_shops()
		"art_museum": _museum("Ardent Museum of Art", false)
		"history_museum": _museum("Calder Natural History Museum", true)
		"grand_hotel": _grand_hotel()
		"convention_center": _convention_center()
		"neon_square": _neon_square()
		"meridian_spire": _spire()
		"playhouse": _playhouse()
		"lantern_market": _lantern_market()
		"lantern_quarter": _lantern_quarter()
		"lofts": _lofts()
		"city_hall": _city_hall()
		"exchange": _exchange()
		"ferry_terminal": _ferry_terminal()
		"harbor_park": _harbor_park()
		_:
			return super(tt)
	return true


func _build_open_type(tt: String) -> bool:
	if tt.begins_with("gp_"):
		_grand_park(tt.substr(3))
		return true
	match tt:
		"shore_park": _shore_park()
		"cliff_lighthouse": _cliff_lighthouse()
		"cliff_trail": _cliff_trail()
		_:
			return super(tt)
	return true


# ------------------------------------------------------------------ Ardent Heights
## Brownstone rowhouses with stoops on both street sides; gardens in between.
func _rowhouses() -> void:
	_lot_ground(Color(0.36, 0.5, 0.27), K.GRASS)
	var k := 0
	for side in [1.0, -1.0]:
		var yaw: float = 0.0 if side > 0 else PI
		var b_line := j + 1 if side > 0 else j
		var street := CityMap.island_street(b_line)
		var floors := 3 + rng.randi() % 2
		for lx in [-17.0, -8.5, 0.0, 8.5, 17.0]:
			var w := 8.3
			var d := 13.0
			var lz: float = side * (21.0 - 3.2 - d * 0.5)
			var xf := X(Vector3(lx, 0, lz), yaw)
			var wall: Color = BROWNSTONE[rng.randi() % BROWNSTONE.size()]
			var raised := 1.3
			var h := raised + floors * 3.2
			b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), Vector3(w, h, d), wall, K.BRICK, rng.randf())
			cols.add(xf * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), Vector3(w, h, d))
			b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, raised * 0.5, d * 0.5 + 0.03)), Vector3(w, raised, 0.1), wall.darkened(0.25), K.CONCRETE)
			# cornice + brackets
			b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, h + 0.3, d * 0.5 - 0.1)), Vector3(w + 0.2, 0.6, 1.0), wall.darkened(0.45), K.WOOD)
			for bx in [-3.6, -1.2, 1.2, 3.6]:
				b.box(xf * Transform3D(Basis.IDENTITY, Vector3(bx, h - 0.15, d * 0.5 + 0.2)), Vector3(0.25, 0.4, 0.4), wall.darkened(0.45), K.WOOD)
			# windows: 3 per floor, the door bay on the stoop side
			for f in floors:
				for wx in [-2.6, 0.0, 2.6]:
					if f == 0 and wx == 2.6:
						continue
					BuildingKit._win(b, xf, Vector3(wx, raised + f * 3.2 + 1.5, d * 0.5), Vector2(1.15, 1.8), Color(0.92, 0.9, 0.82), rng.randf())
					b.box(xf * Transform3D(Basis.IDENTITY, Vector3(wx, raised + f * 3.2 + 2.55, d * 0.5 + 0.08)), Vector3(1.5, 0.18, 0.16), LIMESTONE, K.CONCRETE)
			# stoop up to the raised door
			var door_x := 2.6
			BuildingKit._door(b, xf, Vector3(door_x, raised, d * 0.5), Color(0.25, 0.15, 0.1), LIMESTONE, 1.15)
			b.box(xf * Transform3D(Basis.IDENTITY, Vector3(door_x, raised - 0.05, d * 0.5 + 0.65)), Vector3(1.8, 0.1, 1.3), LIMESTONE, K.CONCRETE)
			for st in 6:
				var sh := raised * (6 - st) / 6.0
				var sxf := xf * Transform3D(Basis.IDENTITY, Vector3(door_x, sh * 0.5, d * 0.5 + 1.3 + st * 0.32))
				b.box(sxf, Vector3(1.6, sh, 0.32), LIMESTONE.darkened(0.08), K.CONCRETE)
				cols.add(sxf, Vector3(1.6, sh, 0.32))
			for sx in [-0.85, 0.85]:
				var rxf := xf * Transform3D(Basis(Vector3.RIGHT, -atan2(raised, 1.92)), Vector3(door_x + sx, raised * 0.5 + 0.55, d * 0.5 + 2.2))
				b.box(rxf, Vector3(0.06, 0.06, 2.3), Color(0.1, 0.1, 0.1), K.METAL)
			# iron fence in front of the garden level
			b.box(xf * Transform3D(Basis.IDENTITY, Vector3(-1.4, 0.5, d * 0.5 + 1.6)), Vector3(5.2, 0.06, 0.06), Color(0.08, 0.08, 0.08), K.METAL)
			var number := 200 + posmod(i, 13) * 20 + posmod(j, 9) * 6 + k * 2
			var who: String = SURNAMES[posmod(i * 7 + j * 3 + k * 5, SURNAMES.size())]
			var entry := (xf * Transform3D(Basis.IDENTITY, Vector3(door_x, 0, d * 0.5 + 3.4))).origin
			var p := _place("home", "%s family, %d %s" % [who, number, street], entry, {"tags": ["home", "sleep", "food"], "capacity": 5, "price": 2})
			p.inside_pos = xf.origin + Vector3(0, raised, 0)
			_sky(xf, Vector3(w, h + 0.6, d), wall, K.BRICK)
			if rng.randf() < 0.55:
				PropsKit.trash_bin(b, cols, (xf * Transform3D(Basis.IDENTITY, Vector3(-2.8, 0, d * 0.5 + 2.4))).origin, Color(0.2, 0.22, 0.24))
			k += 1
		# street trees
		for tx in [-12.0, 4.5, 21.0]:
			cb.tree_spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * 0.85), W(Vector3(tx, 0, side * 22.6))))


## Shop corner: enterable units on the south street, apartments above, apartments north.
func _uptown_shops() -> void:
	_lot_ground(Color(0.6, 0.6, 0.58), K.CONCRETE)
	for k in 3:
		var u: Array = SHOP_UNITS[posmod(i * 3 + j * 5 + k, SHOP_UNITS.size())]
		var lx := -14.0 + k * 14.0
		var xf := X(Vector3(lx, 0, 14.0), 0.0)
		var wall: Color = BROWNSTONE[rng.randi() % BROWNSTONE.size()]
		var jobs: Array = []
		for jb in u[4]:
			jobs.append(_job(jb[0], jb[1], 8.0, 16.0, 1))
			jobs.append(_job(jb[0] + " (late)", int(jb[1]) + 1, 15.0, 23.0, 1))
		var opts := {"tags": u[3], "open": 7.0, "close": 23.0, "capacity": 12, "price": 1, "jobs": jobs, "sign": u[0], "sign_bg": Color.from_hsv(rng.randf(), 0.6, 0.45)}
		_unit(xf, 13.0, 12.0, 4.0, wall, K.BRICK, u[2], u[1], u[0], opts)
		_upper(xf, 13.0, 12.0, 4.0, 3, wall, K.BRICK, k != 1)
		_sky(xf, Vector3(13, 14.2, 12), wall, K.BRICK)
		# awning
		b.box(xf * Transform3D(Basis(Vector3.RIGHT, 0.32), Vector3(0, 3.0, 6.8)), Vector3(12.0, 0.06, 1.6), Color.from_hsv(rng.randf(), 0.55, 0.6), K.PAINT)
	var axf := X(Vector3(0, 0, -13.5), PI)
	var e := BuildingKit.apartment(b, cols, axf, 40.0, 13.0, 6, BROWNSTONE[rng.randi() % BROWNSTONE.size()].lightened(0.1), rng)
	_sky(axf, Vector3(40, 19.6, 13), Color(0.6, 0.45, 0.36), K.BRICK)
	_place("apartment", "The %s Apartments" % SURNAMES[posmod(i + j * 3, SURNAMES.size())], e, {"tags": ["home", "sleep", "food"], "capacity": 30, "price": 1})
	PropsKit.dumpster(b, cols, X(Vector3(16, 0, -3), PI * 0.5), Color(0.18, 0.4, 0.25))
	PropsKit.hydrant(b, W(Vector3(-20.5, 0, 21.5)))


# ------------------------------------------------------------------ Parkside / Midtown
func _museum(pname: String, history: bool) -> void:
	_lot_ground(Color(0.78, 0.75, 0.68), K.TILES)
	var yaw := PI * 0.5 if CityMap.is_grand_park(i + 1, j) else -PI * 0.5   # faces the park
	if not CityMap.is_grand_park(i + 1, j) and not CityMap.is_grand_park(i - 1, j):
		yaw = 0.0
	var xf := X(Vector3(0, 0, 0), yaw) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -5.0))
	var w := 38.0
	var d := 22.0
	var h := 12.0
	var hall := _unit(xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)), w, d, h, LIMESTONE, K.CONCRETE, "hall" if history else "gallery", "museum", pname,
		{"tags": ["leisure", "social", "shelter", "work"], "open": 9.0, "close": 19.0, "capacity": 60, "price": 1,
		"jobs": [_job("Museum guard", 16, 9.0, 19.0, 2), _job("Tour guide", 17, 10.0, 18.0, 2), _job("Night guard", 18, 19.0, 7.0, 1)]})
	# colonnade + pediment
	for k in 8:
		var cx := -15.75 + k * 4.5
		var cp := (xf * Transform3D(Basis.IDENTITY, Vector3(cx, h * 0.5, d * 0.5 + 2.4))).origin
		b.cylinder(cp, 0.55, 0.62, h, LIMESTONE.lightened(0.05), K.CONCRETE, 12)
		cols.add_box(cp, Vector3(1.2, h, 1.2))
	b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, h + 0.5, d * 0.5 + 1.4)), Vector3(w + 1.0, 1.0, 3.6), LIMESTONE, K.CONCRETE)
	b.gable_roof(xf * Transform3D(Basis.IDENTITY, Vector3(0, h + 1.0, d * 0.5 + 1.4)), Vector3(w + 1.0, 0, 3.6), 3.2, LIMESTONE.darkened(0.1), LIMESTONE)
	for st in 4:
		var sxf := xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.1 + st * 0.0, d * 0.5 + 4.6 + st * 0.6))
		b.box(sxf, Vector3(w - st * 2.0, 0.2, 0.6), LIMESTONE.darkened(0.05), K.CONCRETE, 0.0, [])
	for sx in [-1.0, 1.0]:
		b.box(xf * Transform3D(Basis.IDENTITY, Vector3(sx * 9.0, 7.0, d * 0.5 + 3.05)), Vector3(2.2, 5.0, 0.05), Color(0.75, 0.15, 0.2) if not history else Color(0.15, 0.4, 0.3), K.SIGN)
	cb.sign_label(node, pname.to_upper(), (xf * Transform3D(Basis.IDENTITY, Vector3(0, h + 0.5, d * 0.5 + 3.25))).origin, xf.basis.get_euler().y, 90, Color(0.25, 0.22, 0.18))
	_sky(xf, Vector3(w, h + 4.0, d + 5.0), LIMESTONE, K.CONCRETE)
	if history:
		# skeleton of a long-necked dinosaur in the hall (cylinders + spheres)
		var sk := xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, -3.0))
		for k in 14:
			var sx2 := -7.0 + k * 1.0
			var sy := 3.2 + sin(k * 0.35) * 0.6
			b.sphere((sk * Transform3D(Basis.IDENTITY, Vector3(sx2, sy, 0))).origin, Vector3(0.45, 0.4, 0.45), Color(0.88, 0.85, 0.78), K.PAINT, 8)
			if k % 2 == 0:
				b.cylinder((sk * Transform3D(Basis.IDENTITY, Vector3(sx2, sy - 0.9, 0))).origin, 0.05, 0.05, 1.6, Color(0.86, 0.82, 0.74), K.PAINT, 5, sk.basis * Basis(Vector3.RIGHT, PI * 0.5))
		for lk in [-4.0, -2.5, 2.5, 4.0]:
			b.cylinder((sk * Transform3D(Basis.IDENTITY, Vector3(lk, 1.5, 0.6 if lk < 0 else -0.6))).origin, 0.15, 0.18, 3.0, Color(0.88, 0.85, 0.78), K.PAINT, 8)
		for nk in 6:
			b.sphere((sk * Transform3D(Basis.IDENTITY, Vector3(7.5 + nk * 0.6, 3.6 + nk * 0.7, 0))).origin, Vector3(0.28, 0.28, 0.28), Color(0.88, 0.85, 0.78), K.PAINT, 8)
		b.sphere((sk * Transform3D(Basis.IDENTITY, Vector3(11.4, 8.0, 0))).origin, Vector3(0.55, 0.4, 0.4), Color(0.88, 0.85, 0.78), K.PAINT, 8)
		cols.add(sk * Transform3D(Basis.IDENTITY, Vector3(0, 2.0, 0)), Vector3(14.0, 4.0, 2.0))
	if hall.name != "":
		for k in 4:
			cb.tree_spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * 0.9), W(Vector3(-18.0 + k * 12.0, 0, -19.0))))


func _grand_hotel() -> void:
	_lot_ground(Color(0.7, 0.68, 0.62), K.TILES)
	var names := ["The Ardent Grand", "Hotel Meridian", "The Parkview", "Calder Plaza Hotel"]
	var nm: String = names[posmod(i * 3 + j, names.size())]
	var xf := X(Vector3(0, 0, -2.0), 0.0)
	var lobby := _unit(xf, 30.0, 20.0, 6.0, Color(0.42, 0.36, 0.3), K.CONCRETE, "lobby", "hotel", nm,
		{"tags": ["shelter", "sleep", "work", "food"], "capacity": 80, "price": 3, "sign": nm.to_upper(), "sign_color": Color(1.0, 0.85, 0.5), "sign_size": 80,
		"jobs": [_job("Receptionist", 16, 7.0, 15.0, 2), _job("Night receptionist", 18, 23.0, 7.0, 1), _job("Bellhop", 13, 8.0, 16.0, 2), _job("Housekeeper", 14, 8.0, 16.0, 3)]})
	var floors := 14 + rng.randi() % 8
	var tw := xf * Transform3D(Basis.IDENTITY, Vector3(0, 6.2, -1.0))
	var th := floors * 3.2
	var tower_col := Color(0.76, 0.7, 0.6).lerp(Color(0.6, 0.5, 0.42), rng.randf())
	b.box(tw * Transform3D(Basis.IDENTITY, Vector3(0, th * 0.5, 0)), Vector3(26.0, th, 16.0), tower_col, K.BRICK, rng.randf())
	cols.add(tw * Transform3D(Basis.IDENTITY, Vector3(0, th * 0.5, 0)), Vector3(26.0, th, 16.0))
	_bands(tw, 26.0, 16.0, 0.0, floors, 3.2, tower_col.lightened(0.2), true)
	for k in 5:
		b.box(tw * Transform3D(Basis.IDENTITY, Vector3(-10.4 + k * 5.2, th * 0.5, 8.12)), Vector3(0.6, th, 0.2), tower_col.darkened(0.12), K.CONCRETE, 0.0, ["bottom"])
	b.box(tw * Transform3D(Basis.IDENTITY, Vector3(0, th + 1.0, 0)), Vector3(18.0, 2.0, 10.0), tower_col.darkened(0.2), K.CONCRETE)
	b.cylinder((tw * Transform3D(Basis.IDENTITY, Vector3(0, th + 4.5, 0))).origin, 0.0, 4.0, 5.0, Color(0.3, 0.5, 0.45), K.METAL, 4)
	cb.sign_label(node, nm, (tw * Transform3D(Basis.IDENTITY, Vector3(0, th - 2.0, 8.1))).origin, 0.0, 220, Color(1.0, 0.85, 0.5))
	_sky(tw, Vector3(26, th + 7.0, 16), tower_col, K.BRICK)
	# canopy + doormen posts
	b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 3.4, 13.0)), Vector3(5.0, 0.2, 6.0), Color(0.55, 0.12, 0.12), K.PAINT)
	for sx in [-2.3, 2.3]:
		b.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(sx, 1.7, 15.8))).origin, 0.06, 0.06, 3.4, Color(0.85, 0.7, 0.3), K.METAL, 6)
	lobby.price_level = 3
	var occ := OccluderInstance3D.new()
	var bo := BoxOccluder3D.new()
	bo.size = Vector3(25.0, th, 15.0)
	occ.occluder = bo
	occ.position = tw.origin + Vector3(0, th * 0.5, 0)
	node.add_child(occ)


func _convention_center() -> void:
	_lot_ground(Color(0.62, 0.62, 0.6), K.TILES)
	var xf := X(Vector3(0, 0, -4.0), 0.0)
	var p := _unit(xf, 40.0, 28.0, 11.0, Color(0.7, 0.74, 0.78), K.CONCRETE, "hall", "convention", "Ardent Convention Center",
		{"tags": ["work", "leisure", "social", "shelter"], "open": 8.0, "close": 22.0, "capacity": 120, "sign": "ARDENT CONVENTION CENTER", "sign_size": 90,
		"jobs": [_job("Event staff", 15, 9.0, 17.0, 4), _job("Security", 16, 14.0, 22.0, 2), _job("AV technician", 20, 10.0, 18.0, 1)]})
	# glass curtain wall in front + space frame roof
	b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 6.5, 14.2)), Vector3(40.0, 7.0, 0.1), Color(0.35, 0.48, 0.58), K.GLASS)
	for k in 9:
		b.box(xf * Transform3D(Basis.IDENTITY, Vector3(-20.0 + k * 5.0, 5.5, 14.3)), Vector3(0.2, 11.0, 0.2), Color(0.8, 0.82, 0.85), K.METAL)
	for k in 6:
		b.box(xf * Transform3D(Basis(Vector3.BACK, 0.35 * (1 if k % 2 == 0 else -1)), Vector3(-17.0 + k * 6.8, 12.4, 0)), Vector3(7.0, 0.4, 28.5), Color(0.78, 0.8, 0.84), K.METAL)
	_sky(xf, Vector3(40, 13, 28), Color(0.7, 0.74, 0.78), K.GLASS)
	for k in 4:
		var fp := W(Vector3(-15.0 + k * 10.0, 0, 18.0))
		b.cylinder(fp + Vector3(0, 4.0, 0), 0.05, 0.06, 8.0, Color(0.85, 0.85, 0.85), K.METAL, 6)
		b.box(Transform3D(Basis.IDENTITY, fp + Vector3(0.6, 7.3, 0)), Vector3(1.2, 0.8, 0.03), Color.from_hsv(float(k) / 4.0, 0.7, 0.8), K.PAINT)
	p.capacity = 120


## Midtown's bright heart: a pedestrian square walled by giant screens and signs.
const ADS := ["DRINK FIZZ", "LUMEN PHONES", "WESTBRIDGE POP 98.1", "ARDENT BANK", "VEXA GT - DRIVE FAST", "SKYLARK AIR", "NEON FM 104.5", "CALDER ROCK 101", "SLICE PALACE", "THE PLAYHOUSE: TONIGHT"]


func _neon_square() -> void:
	_lot_ground(Color(0.36, 0.36, 0.4), K.TILES)
	# four corner buildings carrying the screens
	var k := 0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var lp := Vector3(sx * 14.0, 0, sz * 14.0)
			var yaw := atan2(-sx, -sz)
			var xf := X(lp, yaw)
			var floors := 10 + rng.randi() % 10
			var h := floors * 3.3
			b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), Vector3(12.0, h, 12.0), Color(0.3, 0.29, 0.3), K.CONCRETE, rng.randf())
			cols.add(xf * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), Vector3(12.0, h, 12.0))
			_bands(xf, 12.0, 12.0, 4.0, floors - 1, 3.3, Color(0.45, 0.44, 0.45), true)
			_sky(xf, Vector3(12, h, 12), Color(0.25, 0.26, 0.3), K.GLASS)
			# stacked billboards facing the square, side screens facing the streets
			var y := 6.0
			var n := 0
			while y < h - 4.0 and n < 4:
				var bh := rng.randf_range(4.0, 7.0)
				var col: Color = NEON[posmod(k + n, NEON.size())].lerp(Color(1, 1, 1), rng.randf() * 0.3)
				var bxf := xf * Transform3D(Basis.IDENTITY, Vector3(0, y + bh * 0.5, 6.15))
				b.box(bxf, Vector3(11.6, bh, 0.3), Color(0.05, 0.05, 0.06), K.METAL)
				b.box(bxf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.17)), Vector3(11.0, bh - 0.6, 0.02), col, K.SIGN)
				cb.sign_label(node, ADS[posmod(i * 5 + j * 3 + k * 4 + n, ADS.size())], (bxf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.25))).origin, xf.basis.get_euler().y, 150, Color(1, 1, 1))
				var side_xf := xf * Transform3D(Basis(Vector3.UP, PI * 0.5 * sx * sz), Vector3(sx * sz * 6.15, y + bh * 0.5, 0))
				b.box(side_xf, Vector3(11.0, bh - 0.6, 0.2), NEON[posmod(k + n + 2, NEON.size())], K.SIGN)
				y += bh + 1.2
				n += 1
			# ground-floor shop
			var u: Array = SHOP_UNITS[posmod(k + i, SHOP_UNITS.size())]
			b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.0, 6.1)), Vector3(10.0, 3.0, 0.08), Color(0.9, 0.85, 0.6), K.SIGN)
			_place("shop" if u[1] != "restaurant" else "restaurant", "%s Neon Square" % u[0].split(" ")[0], (xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 7.5))).origin,
				{"tags": u[3], "open": 8.0, "close": 2.0, "capacity": 15, "price": 2, "jobs": [_job("Clerk", 15, 10.0, 18.0, 1), _job("Clerk (late)", 17, 18.0, 2.0, 1)]})
			k += 1
	# red seating steps in the middle
	var sp: Array = []
	for st in 7:
		var sxf := X(Vector3(0, st * 0.4 + 0.2, -3.0 + st * 0.9), 0.0)
		b.box(sxf, Vector3(9.0, 0.4, 0.9), Color(0.75, 0.08, 0.1), K.PAINT)
		cols.add(sxf, Vector3(9.0, 0.4, 0.9))
		if st % 2 == 1:
			for kx in [-3.0, 0.0, 3.0]:
				var seat := Seat.new()
				seat.transform = X(Vector3(kx, st * 0.4 + 0.4, -3.0 + st * 0.9 - 0.2), PI)
				node.add_child(seat)
				sp.append({"pos": seat.transform.origin, "yaw": PI, "kind": "seat", "seat": seat})
	b.box(X(Vector3(0, 1.4, 3.6)), Vector3(9.0, 2.8, 0.2), Color(0.75, 0.08, 0.1), K.PAINT)
	cb.sign_label(node, "NEON SQUARE", W(Vector3(0, 7.5, -8.0)), 0.0, 200, Color(1, 0.9, 0.3))
	for kx in [-6.0, 6.0]:
		cb.lamp_positions.append(PropsKit.lamp(b, cols, W(Vector3(kx, 0, 0)), 0.0))
	var p := _place("plaza", "Neon Square", W(Vector3(0, 0, -10.0)), {"tags": ["social", "free", "outdoor", "leisure", "nightlife"], "capacity": 60, "price": 0})
	if cb.data_mode:
		p.spots.append_array(sp)


## The Meridian Spire: Westbridge's tallest tower (lobby enterable).
func _spire() -> void:
	_lot_ground(Color(0.55, 0.56, 0.58), K.TILES)
	var xf := X(Vector3(0, 0, 0), 0.0)
	var lobby := _unit(xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 4.0)), 34.0, 26.0, 9.0, Color(0.55, 0.52, 0.46), K.CONCRETE, "lobby", "office", "Meridian Spire",
		{"tags": ["work", "leisure", "shelter"], "open": 0.0, "close": 24.0, "capacity": 150, "price": 2, "sign": "MERIDIAN SPIRE", "sign_size": 96, "sign_color": Color(1, 0.86, 0.5),
		"jobs": [_job("Office worker", 23, 9.0, 17.0, 8), _job("Concierge", 17, 7.0, 15.0, 1), _job("Window cleaner", 21, 8.0, 15.0, 2), _job("Night security", 18, 22.0, 6.0, 1)]})
	var stone := Color(0.72, 0.7, 0.64)
	var y := 9.2
	var sections := [[26.0, 26.0, 40], [20.0, 20.0, 14], [14.0, 14.0, 8]]
	for s in sections:
		var sw: float = s[0]
		var sd: float = s[1]
		var fl: int = s[2]
		var sh := fl * 3.4
		var sxf := xf * Transform3D(Basis.IDENTITY, Vector3(0, y, 2.0))
		b.box(sxf * Transform3D(Basis.IDENTITY, Vector3(0, sh * 0.5, 0)), Vector3(sw, sh, sd), Color(0.34, 0.4, 0.46), K.GLASS, rng.randf())
		cols.add(sxf * Transform3D(Basis.IDENTITY, Vector3(0, sh * 0.5, 0)), Vector3(sw, sh, sd))
		# art-deco stone fins on all four faces
		var fins := 7
		for kx in fins:
			var px := -sw * 0.5 + (kx + 0.5) * sw / fins
			for face in 4:
				var fb := Basis(Vector3.UP, PI * 0.5 * face)
				b.box(sxf * Transform3D(fb, fb.inverse() * Vector3.ZERO + Vector3(0, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(px, sh * 0.5, sd * 0.5 + 0.25)), Vector3(0.7, sh, 0.5), stone, K.CONCRETE, 0.0, ["bottom", "top"])
		b.box(sxf * Transform3D(Basis.IDENTITY, Vector3(0, sh + 0.3, 0)), Vector3(sw + 1.0, 0.6, sd + 1.0), stone.darkened(0.15), K.CONCRETE)
		_sky(sxf, Vector3(sw, sh + 0.6, sd), Color(0.42, 0.47, 0.52), K.GLASS)
		y += sh + 0.6
	# crown, observation deck railing, mast with a red beacon
	var top := xf * Transform3D(Basis.IDENTITY, Vector3(0, y, 2.0))
	b.box(top * Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 0)), Vector3(9.0, 6.0, 9.0), Color(0.82, 0.8, 0.72), K.METAL)
	b.cylinder((top * Transform3D(Basis.IDENTITY, Vector3(0, 9.0, 0))).origin, 2.0, 4.0, 6.0, Color(0.85, 0.82, 0.72), K.METAL, 8)
	b.cylinder((top * Transform3D(Basis.IDENTITY, Vector3(0, 26.0, 0))).origin, 0.25, 0.8, 28.0, Color(0.8, 0.8, 0.82), K.METAL, 6)
	b.sphere((top * Transform3D(Basis.IDENTITY, Vector3(0, 40.3, 0))).origin, Vector3(0.5, 0.5, 0.5), Color(1.0, 0.15, 0.1), K.SIGN, 8)
	cb.lamp_positions.append((top * Transform3D(Basis.IDENTITY, Vector3(0, 40.3, 0))).origin)
	_sky(xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 4.0)), Vector3(34.0, 9.2, 26.0), stone, K.CONCRETE)
	_sky(top, Vector3(6.0, 40.0, 6.0), Color(0.82, 0.8, 0.72), K.METAL)
	var occ := OccluderInstance3D.new()
	var bo := BoxOccluder3D.new()
	bo.size = Vector3(24.0, y - 10.0, 24.0)
	occ.occluder = bo
	occ.position = xf.origin + Vector3(0, 10.0 + bo.size.y * 0.5, 2.0)
	node.add_child(occ)
	lobby.price_level = 2


func _playhouse() -> void:
	_lot_ground(Color(0.34, 0.32, 0.35), K.TILES)
	var xf := X(Vector3(0, 0, -1.0), 0.0)
	var w := 30.0
	var d := 30.0
	var h := 10.0
	var info := BuildingKit.hollow(b, cols, xf, w, d, h, Color(0.48, 0.2, 0.2), K.BRICK, Color(0.45, 0.12, 0.14), 2.4, 0.0)
	var door := Door.new()
	door.auto = true
	door.width = 1.4
	door.color = Color(0.85, 0.7, 0.35)
	door.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, d * 0.5 - 0.1))
	node.add_child(door)
	# marquee with bulbs
	b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 4.4, d * 0.5 + 1.6)), Vector3(16.0, 1.8, 3.2), Color(0.95, 0.88, 0.6), K.SIGN)
	for k in 16:
		b.sphere((xf * Transform3D(Basis.IDENTITY, Vector3(-7.5 + k, 3.4, d * 0.5 + 3.25))).origin, Vector3(0.12, 0.12, 0.12), Color(1, 0.95, 0.7), K.SIGN, 6)
	cb.sign_label(node, "THE PLAYHOUSE", (xf * Transform3D(Basis.IDENTITY, Vector3(0, 4.5, d * 0.5 + 3.25))).origin, 0.0, 110, Color(0.6, 0.05, 0.08))
	var vxf := xf * Transform3D(Basis.IDENTITY, Vector3(-11.0, 9.0, d * 0.5 + 0.6))
	b.box(vxf, Vector3(2.0, 10.0, 0.6), Color(0.1, 0.1, 0.12), K.METAL)
	b.box(vxf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.32)), Vector3(1.6, 9.4, 0.04), Color(1.0, 0.75, 0.25), K.SIGN)
	# auditorium: stage, curtains, rows of seats facing it
	b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.6, -d * 0.5 + 4.0)), Vector3(w - 4.0, 1.2, 7.0), Color(0.35, 0.25, 0.18), K.WOOD)
	cols.add(xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.6, -d * 0.5 + 4.0)), Vector3(w - 4.0, 1.2, 7.0))
	for sx in [-1.0, 1.0]:
		b.box(xf * Transform3D(Basis.IDENTITY, Vector3(sx * (w * 0.5 - 4.0), 5.0, -d * 0.5 + 7.4)), Vector3(5.0, 8.0, 0.3), Color(0.65, 0.05, 0.1), K.PAINT)
	b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 8.4, -d * 0.5 + 7.4)), Vector3(w - 1.0, 1.2, 0.3), Color(0.65, 0.05, 0.1), K.PAINT)
	var spots: Array = []
	for r in 5:
		for c2 in 8:
			var sx2 := -8.75 + c2 * 2.5
			var sz := -1.0 + r * 1.6
			var chair_xf := xf * Transform3D(Basis(Vector3.UP, PI), Vector3(sx2, 0, sz))
			b.box(chair_xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)), Vector3(0.6, 0.12, 0.55), Color(0.6, 0.08, 0.1), K.PAINT)
			b.box(chair_xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.8, -0.27)), Vector3(0.6, 0.7, 0.08), Color(0.55, 0.07, 0.09), K.PAINT)
			if (r + c2) % 3 == 0:
				spots.append(_seat_at(xf, Vector3(sx2, 0, sz + 0.05), PI))
	for k in 4:
		BuildingKit.ceiling_light(b, (xf * Transform3D(Basis.IDENTITY, Vector3(-9.0 + k * 6.0, h - 0.06, 2.0))).origin)
	cb.interior_light_positions.append((xf * Transform3D(Basis.IDENTITY, Vector3(0, h - 1.0, -4.0))).origin)
	spots.append({"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.2, -d * 0.5 + 4.0))).origin, "kind": "work"})
	spots.append({"pos": (xf * Transform3D(Basis.IDENTITY, Vector3(3.0, 1.2, -d * 0.5 + 3.0))).origin, "kind": "work"})
	_sky(xf, Vector3(w, h + 1.0, d), Color(0.48, 0.2, 0.2), K.BRICK)
	var p := cb.add_place("theater", "The Playhouse", info["door_world"], ring, {"tags": ["leisure", "social", "nightlife", "work"], "open": 12.0, "close": 24.0, "capacity": 60, "price": 2, "enterable": true,
		"jobs": [_job("Actor", 22, 17.0, 23.0, 3), _job("Usher", 13, 17.0, 24.0, 2), _job("Box office clerk", 14, 12.0, 20.0, 1)]})
	cb.add_interior(p, info["door_inside"], spots)
	door.place = p


# ------------------------------------------------------------------ Lantern Quarter
const LANTERN_SHOPS := [
	["Jade Dumpling House", "restaurant", "restaurant", ["food", "social", "work"]],
	["Red Lantern Noodles", "restaurant", "restaurant", ["food", "social", "work"]],
	["Golden Leaf Tea Room", "cafe", "cafe", ["coffee", "food", "social", "work"]],
	["Lucky Star Bakery", "cafe", "cafe", ["coffee", "food", "work"]],
	["Silk & Thread Tailors", "shop", "shop", ["shop", "work"]],
	["Harmony Herbs & Goods", "store", "shop", ["groceries", "shop", "work"]],
	["Phoenix Karaoke", "bar", "bar", ["nightlife", "social", "work"]],
	["Bamboo Garden", "restaurant", "restaurant", ["food", "social", "work"]],
]
const LANTERN_WALLS := [Color(0.72, 0.18, 0.16), Color(0.9, 0.78, 0.5), Color(0.25, 0.4, 0.32), Color(0.85, 0.82, 0.76), Color(0.55, 0.12, 0.12)]


func _lantern_quarter() -> void:
	_lot_ground(Color(0.55, 0.52, 0.48), K.TILES)
	# A pedestrian lane through the block (east-west) lined with enterable shops.
	var k := 0
	for side in [1.0, -1.0]:
		for lx in [-14.0, 0.0, 14.0]:
			var s: Array = LANTERN_SHOPS[posmod(i * 5 + j * 3 + k, LANTERN_SHOPS.size())]
			var yaw: float = PI if side > 0 else 0.0     # face the lane in the middle
			var xf := X(Vector3(lx, 0, side * 12.5), yaw)
			var wall: Color = LANTERN_WALLS[rng.randi() % LANTERN_WALLS.size()]
			_unit(xf, 13.0, 14.0, 4.0, wall, K.PAINT, s[2], s[1], s[0], {"tags": s[3], "open": 9.0 if s[1] != "bar" else 17.0, "close": 23.0 if s[1] != "bar" else 3.0,
				"capacity": 14, "price": 1, "sign": s[0], "sign_bg": Color(0.6, 0.06, 0.06), "sign_color": Color(1.0, 0.85, 0.3),
				"jobs": [_job("Cook" if s[1] == "restaurant" else "Clerk", 14, 9.0, 17.0, 1), _job("Server" if s[1] != "shop" else "Clerk (late)", 13, 15.0, 23.0, 1)]})
			_upper(xf, 13.0, 14.0, 4.0, 2 + rng.randi() % 2, wall.lerp(Color(0.85, 0.82, 0.76), 0.5), K.PAINT, rng.randf() < 0.5)
			# tiled roof eaves over the shop front
			b.box(xf * Transform3D(Basis(Vector3.RIGHT, 0.4), Vector3(0, 4.1, 7.6)), Vector3(13.4, 0.12, 1.6), Color(0.15, 0.3, 0.25), K.ROOF)
			# hanging vertical sign
			b.box(xf * Transform3D(Basis.IDENTITY, Vector3(5.6, 6.0, 7.4)), Vector3(0.12, 3.0, 0.9), Color(0.95, 0.75, 0.2), K.SIGN)
			_sky(xf, Vector3(13, 12, 14), wall, K.PAINT)
			k += 1
	# lantern strings across the lane
	for lx in [-18.0, -9.0, 0.0, 9.0, 18.0]:
		var a := W(Vector3(lx, 6.5, -5.4))
		var e := W(Vector3(lx, 6.5, 5.4))
		b.box(Transform3D(Basis.IDENTITY, (a + e) * 0.5), Vector3(0.03, 0.03, 10.8), Color(0.1, 0.1, 0.1), K.METAL)
		for n in 5:
			var lp := a.lerp(e, (n + 0.5) / 5.0) + Vector3(0, -0.4 - 0.25 * sin(PI * (n + 0.5) / 5.0), 0)
			b.sphere(lp, Vector3(0.32, 0.4, 0.32), Color(1.0, 0.25, 0.12), K.SIGN, 8)
			b.cylinder(lp + Vector3(0, -0.45, 0), 0.03, 0.03, 0.3, Color(1.0, 0.8, 0.2), K.SIGN, 4)
	cb.lamp_positions.append(W(Vector3(0, 5.5, 0)))


func _lantern_market() -> void:
	_lot_ground(Color(0.6, 0.55, 0.5), K.TILES)
	# the Lantern Gate (facing south, over the main path)
	var g := X(Vector3(0, 0, 18.0), 0.0)
	for sx in [-4.5, 4.5]:
		var pxf := g * Transform3D(Basis.IDENTITY, Vector3(sx, 3.5, 0))
		b.box(pxf, Vector3(0.9, 7.0, 0.9), Color(0.7, 0.1, 0.1), K.PAINT)
		cols.add(pxf, Vector3(0.9, 7.0, 0.9))
		b.box(g * Transform3D(Basis.IDENTITY, Vector3(sx, 0.3, 0)), Vector3(1.4, 0.6, 1.4), Color(0.5, 0.48, 0.45), K.CONCRETE)
	b.box(g * Transform3D(Basis.IDENTITY, Vector3(0, 6.2, 0)), Vector3(11.0, 0.7, 0.7), Color(0.7, 0.1, 0.1), K.PAINT)
	b.box(g * Transform3D(Basis.IDENTITY, Vector3(0, 7.3, 0)), Vector3(8.0, 1.2, 0.3), Color(0.2, 0.35, 0.3), K.PAINT)
	b.gable_roof(g * Transform3D(Basis.IDENTITY, Vector3(0, 7.9, 0)), Vector3(13.0, 0, 2.6), 1.2, Color(0.12, 0.32, 0.25), Color(0.7, 0.1, 0.1))
	cb.sign_label(node, "LANTERN QUARTER", (g * Transform3D(Basis.IDENTITY, Vector3(0, 7.3, 0.2))).origin, 0.0, 120, Color(1.0, 0.85, 0.3))
	_sky(g, Vector3(13, 9.5, 2.6), Color(0.7, 0.1, 0.1), K.PAINT)
	# market stalls with canopies
	var sp: Array = []
	for k in 8:
		var lx := -15.0 + (k % 4) * 10.0
		var lz := -12.0 + (k / 4) * 14.0
		var sxf := X(Vector3(lx, 0, lz), 0.0)
		b.box(sxf * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)), Vector3(3.6, 0.9, 1.6), Color(0.55, 0.4, 0.28), K.WOOD)
		cols.add(sxf * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)), Vector3(3.6, 0.9, 1.6))
		for kk in 6:
			b.sphere((sxf * Transform3D(Basis.IDENTITY, Vector3(-1.4 + kk * 0.56, 1.0, 0))).origin, Vector3(0.22, 0.16, 0.22), Color.from_hsv(rng.randf(), 0.7, 0.85), K.PAINT, 6)
		for px in [-1.7, 1.7]:
			b.box(sxf * Transform3D(Basis.IDENTITY, Vector3(px, 1.2, -0.7)), Vector3(0.08, 2.4, 0.08), Color(0.3, 0.3, 0.3), K.METAL)
		b.box(sxf * Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0, 2.5, 0)), Vector3(4.0, 0.06, 2.6), [Color(0.8, 0.15, 0.1), Color(0.95, 0.75, 0.2), Color(0.2, 0.5, 0.35)][k % 3], K.PAINT)
		sp.append({"pos": (sxf * Transform3D(Basis.IDENTITY, Vector3(0, 0, -1.3))).origin, "kind": "work"})
		sp.append({"pos": (sxf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 1.6))).origin, "kind": "browse"})
	for k in 6:
		sp.append(_bench_seat(Vector3(-17.0 + k * 6.8, 0, 3.5), PI))
	var p := _place("market", "Lantern Night Market", W(Vector3(0, 0, 21.0)), {"tags": ["food", "groceries", "shop", "social", "work", "outdoor"], "open": 10.0, "close": 24.0, "capacity": 40, "price": 1,
		"jobs": [_job("Stall vendor", 13, 10.0, 18.0, 4), _job("Night stall vendor", 15, 17.0, 24.0, 3)]})
	if cb.data_mode:
		p.spots.append_array(sp)
	for lx in [-12.0, 12.0]:
		cb.lamp_positions.append(PropsKit.lamp(b, cols, W(Vector3(lx, 0, 8.0)), 0.0))


# ------------------------------------------------------------------ Financial District
func _lofts() -> void:
	_lot_ground(Color(0.55, 0.55, 0.55), K.CONCRETE)
	var k := 0
	for side in [1.0, -1.0]:
		var yaw: float = 0.0 if side > 0 else PI
		var xf := X(Vector3(0, 0, side * 12.0), yaw)
		var wall := Color(0.8, 0.78, 0.72).lerp(Color(0.55, 0.5, 0.45), rng.randf())
		var styles := ["gallery", "cafe"]
		var names := [["Foundry Gallery", "gallery", ["leisure", "social", "work"]], ["Ironworks Coffee", "cafe", ["coffee", "food", "social", "work"]]]
		var u: Array = names[(k + i) % 2]
		_unit(xf * Transform3D(Basis.IDENTITY, Vector3(-9.0, 0, 0)), 20.0, 16.0, 5.0, wall, K.CONCRETE, styles[(k + i) % 2], u[1], u[0],
			{"tags": u[2], "open": 8.0, "close": 21.0, "capacity": 16, "price": 2, "sign": u[0], "jobs": [_job("Gallery assistant" if u[1] == "gallery" else "Barista", 15, 9.0, 17.0, 1)]})
		_unit(xf * Transform3D(Basis.IDENTITY, Vector3(11.0, 0, 0)), 20.0, 16.0, 5.0, wall, K.CONCRETE, "shop", "shop", ["Loft Supply Co.", "Canal Street Records", "Studio Vintage"][posmod(i + j + k, 3)],
			{"tags": ["shop", "work"], "open": 10.0, "close": 20.0, "capacity": 10, "price": 2, "sign": ["LOFT SUPPLY CO.", "CANAL ST RECORDS", "STUDIO VINTAGE"][posmod(i + j + k, 3)], "jobs": [_job("Shop assistant", 14, 10.0, 18.0, 1)]})
		var floors := 5 + rng.randi() % 3
		_upper(xf * Transform3D(Basis.IDENTITY, Vector3(1.0, 0, 0)), 40.0, 16.0, 5.0, floors, wall, K.CONCRETE, true)
		# cast-iron columns on the facade
		for cx in 11:
			b.box(xf * Transform3D(Basis.IDENTITY, Vector3(-19.0 + cx * 4.0, 5.2 + floors * 1.6, 8.12)), Vector3(0.35, floors * 3.2, 0.25), wall.darkened(0.2), K.METAL)
		_sky(xf, Vector3(40, 5.2 + floors * 3.2, 16), wall, K.CONCRETE)
		_place("apartment", ["Foundry Lofts", "The Ironworks", "Canal Lofts", "Mercer House"][posmod(i * 2 + j + k, 4)], (xf * Transform3D(Basis.IDENTITY, Vector3(1.0, 0, 9.4))).origin,
			{"tags": ["home", "sleep", "food"], "capacity": 20, "price": 3})
		k += 1


func _city_hall() -> void:
	_lot_ground(Color(0.38, 0.55, 0.3), K.GRASS)
	var xf := X(Vector3(0, 0, -6.0), 0.0)
	var p := _unit(xf, 34.0, 16.0, 10.0, LIMESTONE, K.CONCRETE, "hall", "city_hall", "Westbridge City Hall",
		{"tags": ["work", "services", "shelter"], "open": 8.0, "close": 18.0, "capacity": 60, "sign": "CITY HALL", "sign_color": Color(0.2, 0.18, 0.15),
		"jobs": [_job("City clerk", 18, 8.0, 16.0, 3), _job("Records officer", 19, 9.0, 17.0, 2), _job("Security", 16, 18.0, 2.0, 1)]})
	for k in 6:
		var cp := (xf * Transform3D(Basis.IDENTITY, Vector3(-7.5 + k * 3.0, 5.0, 9.6))).origin
		b.cylinder(cp, 0.45, 0.5, 10.0, LIMESTONE.lightened(0.05), K.CONCRETE, 12)
		cols.add_box(cp, Vector3(1.0, 10.0, 1.0))
	b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 10.5, 9.0)), Vector3(18.0, 1.0, 3.0), LIMESTONE, K.CONCRETE)
	# cupola with clock
	var cxf := xf * Transform3D(Basis.IDENTITY, Vector3(0, 10.2, 0))
	b.cylinder((cxf * Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 0))).origin, 3.0, 3.4, 6.0, LIMESTONE, K.CONCRETE, 16)
	b.sphere((cxf * Transform3D(Basis.IDENTITY, Vector3(0, 6.2, 0))).origin, Vector3(3.2, 3.0, 3.2), Color(0.35, 0.55, 0.48), K.METAL, 14)
	b.cylinder((cxf * Transform3D(Basis.IDENTITY, Vector3(0, 3.5, 3.3))).origin, 1.2, 1.2, 0.1, Color(0.95, 0.93, 0.85), K.SIGN, 16, xf.basis * Basis(Vector3.RIGHT, PI * 0.5))
	b.box(cxf * Transform3D(Basis.IDENTITY, Vector3(0, 9.6, 0)), Vector3(0.6, 1.4, 0.6), Color(0.85, 0.7, 0.3), K.METAL)
	_sky(xf, Vector3(34, 20, 16), LIMESTONE, K.CONCRETE)
	# fountain + flags in front
	b.cylinder(W(Vector3(0, 0.35, 12.0)), 4.0, 4.2, 0.7, Color(0.7, 0.68, 0.64), K.CONCRETE, 20)
	b.cylinder(W(Vector3(0, 0.62, 12.0)), 3.6, 3.6, 0.1, Color(0.28, 0.5, 0.62), K.WATER, 20)
	b.cylinder(W(Vector3(0, 1.6, 12.0)), 0.3, 0.5, 2.0, Color(0.7, 0.68, 0.64), K.CONCRETE, 10)
	cols.add_box(W(Vector3(0, 0.35, 12.0)), Vector3(8.0, 0.7, 8.0))
	for k in 3:
		var fp := W(Vector3(-14.0 + k * 3.0, 0, 16.0))
		b.cylinder(fp + Vector3(0, 5.0, 0), 0.06, 0.08, 10.0, Color(0.85, 0.85, 0.85), K.METAL, 6)
		b.box(Transform3D(Basis.IDENTITY, fp + Vector3(0.8, 9.2, 0)), Vector3(1.6, 1.0, 0.03), [Color(0.15, 0.3, 0.6), Color(0.85, 0.2, 0.2), Color(0.95, 0.95, 0.9)][k], K.PAINT)
	var sp: Array = []
	for k in 4:
		sp.append(_bench_seat(Vector3(-12.0 + k * 8.0, 0, 19.0), 0.0))
	if cb.data_mode:
		p.spots.append_array(sp)


func _exchange() -> void:
	_lot_ground(Color(0.66, 0.64, 0.6), K.TILES)
	var xf := X(Vector3(0, 0, -4.0), 0.0)
	_unit(xf, 36.0, 22.0, 13.0, LIMESTONE, K.CONCRETE, "office", "office", "Ardent Exchange",
		{"tags": ["work"], "open": 7.0, "close": 20.0, "capacity": 80, "price": 3, "sign": "ARDENT EXCHANGE", "sign_color": Color(0.2, 0.18, 0.15), "sign_size": 70,
		"jobs": [_job("Floor trader", 34, 8.0, 17.0, 6), _job("Market analyst", 30, 7.0, 16.0, 3), _job("Runner", 15, 8.0, 16.0, 2), _job("Night security", 18, 20.0, 6.0, 1)]})
	for k in 6:
		var cp := (xf * Transform3D(Basis.IDENTITY, Vector3(-12.5 + k * 5.0, 6.5, 13.5))).origin
		b.cylinder(cp, 0.75, 0.85, 13.0, LIMESTONE.lightened(0.06), K.CONCRETE, 14)
		cols.add_box(cp, Vector3(1.6, 13.0, 1.6))
	b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 13.6, 12.5)), Vector3(32.0, 1.2, 4.0), LIMESTONE, K.CONCRETE)
	b.gable_roof(xf * Transform3D(Basis.IDENTITY, Vector3(0, 14.2, 12.5)), Vector3(32.0, 0, 4.0), 3.5, LIMESTONE.darkened(0.08), LIMESTONE)
	b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 7.0, 11.1)), Vector3(24.0, 4.0, 0.1), Color(0.15, 0.25, 0.45), K.PAINT)
	cb.sign_label(node, "ARDENT EXCHANGE", (xf * Transform3D(Basis.IDENTITY, Vector3(0, 13.6, 14.55))).origin, 0.0, 110, Color(0.2, 0.18, 0.15))
	for k in 4:
		b.box(xf * Transform3D(Basis.IDENTITY, Vector3(-9.0 + k * 6.0, 9.5, 11.2)), Vector3(4.6, 1.2, 0.06), [Color(0.2, 0.85, 0.3), Color(0.9, 0.2, 0.2)][k % 2], K.SIGN)
	_sky(xf, Vector3(36, 18, 26), LIMESTONE, K.CONCRETE)
	# a bronze bull-like statue? keep it original: a big bronze globe on a plinth
	b.box(X(Vector3(14.0, 0.75, 17.0)), Vector3(3.0, 1.5, 3.0), Color(0.5, 0.48, 0.45), K.CONCRETE)
	cols.add(X(Vector3(14.0, 0.75, 17.0)), Vector3(3.0, 1.5, 3.0))
	b.sphere(W(Vector3(14.0, 3.0, 17.0)), Vector3(1.5, 1.5, 1.5), Color(0.55, 0.4, 0.2), K.METAL, 14)


# ------------------------------------------------------------------ Harbor Point
func _ferry_terminal() -> void:
	_lot_ground(Color(0.62, 0.62, 0.6), K.TILES)
	var xf := X(Vector3(0, 0, 2.0), 0.0)
	var p := _unit(xf, 36.0, 20.0, 9.0, Color(0.85, 0.87, 0.9), K.METAL, "hall", "transit", "Harbor Point Ferry Terminal",
		{"tags": ["transit", "shelter", "work"], "capacity": 60, "sign": "FERRY TERMINAL", "sign_color": Color(0.15, 0.35, 0.65),
		"jobs": [_job("Ticket agent", 16, 6.0, 14.0, 2), _job("Deckhand", 17, 7.0, 15.0, 2), _job("Ferry captain", 28, 7.0, 17.0, 1)]})
	b.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 5.0, 10.15)), Vector3(30.0, 6.0, 0.1), Color(0.35, 0.5, 0.62), K.GLASS)
	for k in 5:
		b.box(xf * Transform3D(Basis(Vector3.RIGHT, 0.0) * Basis(Vector3.BACK, 0.0), Vector3(-16.0 + k * 8.0, 9.6, 0)), Vector3(7.6, 0.3, 21.0), Color(0.9, 0.92, 0.95), K.METAL)
	b.cylinder((xf * Transform3D(Basis.IDENTITY, Vector3(0, 11.0, 0))).origin, 0.0, 3.0, 3.0, Color(0.2, 0.35, 0.6), K.METAL, 4)
	_sky(xf, Vector3(36, 12, 20), Color(0.85, 0.87, 0.9), K.METAL)
	var sp: Array = []
	for k in 4:
		sp.append(_bench_seat(Vector3(-12.0 + k * 8.0, 0, 15.0), PI))
	if cb.data_mode:
		p.spots.append_array(sp)


func _harbor_park() -> void:
	_lot_ground(Color(0.36, 0.53, 0.28), K.GRASS)
	# paths crossing the lawn
	b.floor_quad(W(Vector3(0, 0.02, 0)), Vector2(4.0, 42.0), PATH_COL, K.TILES)
	b.floor_quad(W(Vector3(0, 0.02, 0)), Vector2(42.0, 4.0), PATH_COL, K.TILES)
	b.cylinder(W(Vector3(0, 0.03, 0)), 6.5, 6.5, 0.02, PATH_COL, K.TILES, 20)
	var sp: Array = []
	var east := CityMap.cell_type(i + 1, j) == "sea"
	if east:
		# sea wall memorial: tall stone pylons
		for k in 3:
			var pp := W(Vector3(14.0, 0, -12.0 + k * 12.0))
			b.box(Transform3D(Basis.IDENTITY, pp + Vector3(0, 4.0, 0)), Vector3(1.6, 8.0, 1.6), Color(0.6, 0.6, 0.62), K.CONCRETE)
			cols.add_box(pp + Vector3(0, 4.0, 0), Vector3(1.6, 8.0, 1.6))
		cb.sign_label(node, "HARBOR POINT", W(Vector3(14.0, 8.5, 0.9)), 0.0, 90)
	else:
		# round stone fort walls (a ring of short wall segments) with a gate
		for k in 18:
			var a := TAU * k / 18.0
			if k == 4:
				continue
			var wp := Vector3(cos(a) * 12.0, 0, sin(a) * 12.0)
			var wxf := X(wp + Vector3(0, 2.0, 0), -a + PI * 0.5)
			b.box(wxf, Vector3(4.3, 4.0, 1.4), Color(0.62, 0.5, 0.42), K.BRICK)
			cols.add(wxf, Vector3(4.3, 4.0, 1.4))
		cb.sign_label(node, "CASTLE GARDENS", W(Vector3(0, 4.8, 12.9)), 0.0, 80)
	for k in 6:
		var a := TAU * k / 6.0 + 0.3
		var lp := Vector3(cos(a) * 17.0, 0, sin(a) * 17.0)
		sp.append(_bench_seat(lp, face_yaw(lp, Vector3.ZERO)))
	_trees(10, 19.0, 13.0, Vector2(0.9, 1.3))
	for lx in [-10.0, 10.0]:
		cb.lamp_positions.append(PropsKit.lamp(b, cols, W(Vector3(lx, 0, 2.5)), 0.0))
	var p := _place("park", "Harbor Point Park" if east else "Castle Gardens", W(Vector3(0, 0, -21.0)), {"tags": ["outdoor", "free", "leisure", "jog", "social"], "capacity": 40, "price": 0})
	if cb.data_mode:
		p.spots.append_array(sp)


# ------------------------------------------------------------------ Grand Park
## Paved path through local points (follows the ground), w metres wide.
func _path(pts: Array, w: float) -> void:
	for k in pts.size() - 1:
		var a: Vector3 = pts[k]
		var e: Vector3 = pts[k + 1]
		var dir := (e - a)
		dir.y = 0.0
		var n := Vector3(-dir.z, 0, dir.x).normalized() * w * 0.5
		var steps := maxi(1, int(dir.length() / 4.0))
		for s in steps:
			var p0 := a + dir * (float(s) / steps)
			var p1 := a + dir * (float(s + 1) / steps)
			b.quad_pts(W(p0 - n) + Vector3(0, 0.04, 0), W(p1 - n) + Vector3(0, 0.04, 0), W(p1 + n) + Vector3(0, 0.04, 0), W(p0 + n) + Vector3(0, 0.04, 0), PATH_COL, K.TILES)


## Low stone wall + sidewalk along every side of a park cell that faces a street.
func _park_edges() -> void:
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nb: Vector2i = Vector2i(i, j) + d
		var street: bool = not CityMap.is_grand_park(nb.x, nb.y) or (d.y != 0 and ((d.y < 0 and j == -6) or (d.y > 0 and j == -7)))
		if not street:
			continue
		var out := Vector3(d.x, 0, d.y)
		var along := Vector3(absf(d.y), 0, absf(d.x))
		b.floor_quad(W(out * 22.5 + Vector3(0, 0.03, 0)), Vector2(along.x * 58.0 + absf(out.x) * 3.0, along.z * 58.0 + absf(out.z) * 3.0), Color(0.68, 0.67, 0.64), K.TILES)
		for half: float in [-1.0, 1.0]:
			var mid: Vector3 = out * 20.8 + along * half * 13.5
			var wxf := Transform3D(Basis.IDENTITY, W(mid + Vector3(0, 0.4, 0)))
			var size := Vector3(along.x * 23.0 + absf(out.x) * 0.5, 0.8, along.z * 23.0 + absf(out.z) * 0.5)
			b.box(wxf, size, Color(0.55, 0.52, 0.48), K.CONCRETE)
			cols.add(wxf, size)
		cb.lamp_positions.append(PropsKit.lamp(b, cols, W(out * 21.8 + along * 6.0), atan2(-out.x, -out.z)))


func _grand_park(kind: String) -> void:
	_park_edges()
	var sp: Array = []
	var pname := "Grand Park"
	var ptype := "park"
	var tags := ["outdoor", "free", "jog", "leisure", "social"]
	var jobs: Array = []
	match kind:
		"meadow", "lawn":
			_path([Vector3(-20, 0, 20), Vector3(-6, 0, 6), Vector3(4, 0, -2), Vector3(20, 0, -18)], 3.0)
			for k in 4:
				var lp := Vector3(-12.0 + k * 8.0, 0, -10.0 + (k % 2) * 4.0)
				sp.append(_bench_seat(lp, PI))
			for k in 5:
				b.floor_quad(W(Vector3(rng.randf_range(-15, 15), 0.03, rng.randf_range(4, 16))), Vector2(1.8, 1.4), Color.from_hsv(rng.randf(), 0.5, 0.9), K.PAINT, rng.randf() * TAU)
			_trees(12 if kind == "meadow" else 6, 19.0, 9.0, Vector2(1.0, 1.6))
			pname = "Grand Park Sheep Meadow" if kind == "meadow" else "The Great Lawn"
		"lake", "boathouse":
			# path ring around the pond + benches facing the water
			var segs := 40
			for k in segs:
				var a0 := TAU * k / segs
				var a1 := TAU * (k + 1) / segs
				var p0 := Vector3(CityMap.POND_C.x + cos(a0) * CityMap.POND_R.x * 1.22, 0, CityMap.POND_C.y + sin(a0) * CityMap.POND_R.y * 1.3) - Vector3(c.x, 0, c.z)
				var p1 := Vector3(CityMap.POND_C.x + cos(a1) * CityMap.POND_R.x * 1.22, 0, CityMap.POND_C.y + sin(a1) * CityMap.POND_R.y * 1.3) - Vector3(c.x, 0, c.z)
				var m := (p0 + p1) * 0.5
				if absf(m.x) > 29.0 or absf(m.z) > 29.0:
					continue
				_path([p0, p1], 2.6)
				if k % 5 == 0:
					var bp := m * 1.06
					if absf(bp.x) < 26.0 and absf(bp.z) < 26.0:
						sp.append(_bench_seat(bp, face_yaw(bp, Vector3(CityMap.POND_C.x - c.x, 0, CityMap.POND_C.y - c.z))))
				if k % 4 == 2:
					var tp := m * 1.18
					if absf(tp.x) < 27.0 and absf(tp.z) < 27.0 and CityMap.height_at(c.x + tp.x, c.z + tp.z) > 0.0:
						cb.tree_spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(1.0, 1.4)), W(tp)))
			if kind == "boathouse":
				var bxf := X(Vector3(12.0, 0, 14.0), PI * 0.75)
				_unit(bxf, 14.0, 9.0, 4.2, Color(0.9, 0.88, 0.8), K.WOOD, "restaurant", "restaurant", "The Boathouse",
					{"tags": ["food", "coffee", "social", "leisure", "work"], "open": 9.0, "close": 22.0, "capacity": 20, "price": 2, "sign": "THE BOATHOUSE",
					"jobs": [_job("Waiter", 15, 9.0, 17.0, 2), _job("Cook", 16, 11.0, 21.0, 1), _job("Boat rental clerk", 13, 9.0, 17.0, 1)]})
				b.gable_roof(bxf * Transform3D(Basis.IDENTITY, Vector3(0, 4.4, 0)), Vector3(15.0, 0, 10.0), 2.0, Color(0.25, 0.4, 0.35), Color(0.9, 0.88, 0.8))
				_sky(bxf, Vector3(14, 6.5, 9), Color(0.9, 0.88, 0.8), K.WOOD)
				for k in 4:
					var bp := Vector3(CityMap.POND_C.x - c.x + 6.0 + k * 3.2, CityMap.POND_LEVEL - 0.05, CityMap.POND_C.y - c.z + 12.0 + (k % 2) * 2.0)
					var boat := Transform3D(Basis(Vector3.UP, 0.4 + k * 0.3), c + Vector3(bp.x, 0, bp.z))
					boat.origin.y = CityMap.POND_LEVEL - 0.05
					b.box(boat * Transform3D(Basis.IDENTITY, Vector3(0, 0.2, 0)), Vector3(1.1, 0.4, 3.0), [Color(0.85, 0.2, 0.15), Color(0.95, 0.95, 0.92), Color(0.2, 0.45, 0.7)][k % 3], K.PAINT)
				pname = "Grand Park Boathouse Landing"
			else:
				pname = ["Reservoir Walk", "Reservoir North Shore", "Reservoir Overlook"][posmod(i + j, 3)]
		"fields":
			for k in 2:
				var cx := -11.0 + k * 22.0
				var dia := X(Vector3(cx, 0.02, 2.0), PI * 0.25)
				b.box(dia, Vector3(9.0, 0.02, 9.0), Color(0.68, 0.48, 0.32), K.DIRT, 0.0, ["bottom"])
				b.box(dia * Transform3D(Basis.IDENTITY, Vector3(0, 0.01, 0)), Vector3(7.0, 0.02, 7.0), Color(0.34, 0.55, 0.26), K.GRASS, 0.0, ["bottom"])
				for bk in 4:
					var a := PI * 0.5 * bk
					b.box(dia * Transform3D(Basis.IDENTITY, Vector3(cos(a) * 4.2, 0.04, sin(a) * 4.2)), Vector3(0.4, 0.06, 0.4), Color(0.95, 0.95, 0.95), K.PAINT)
				var bs := X(Vector3(cx, 0, 9.5), 0.0)
				b.box(bs * Transform3D(Basis.IDENTITY, Vector3(0, 2.0, 0)), Vector3(8.0, 4.0, 0.06), Color(0.25, 0.27, 0.28), K.METAL)
				cols.add(bs * Transform3D(Basis.IDENTITY, Vector3(0, 2.0, 0)), Vector3(8.0, 4.0, 0.2))
				for r in 3:
					b.box(X(Vector3(cx, 0.3 + r * 0.4, 13.0 + r * 0.8)), Vector3(7.0, 0.1, 0.6), Color(0.6, 0.62, 0.64), K.METAL)
				for kk in 2:
					sp.append(_seat_open(Vector3(cx - 1.5 + kk * 3.0, 0.4 + 0.4, 13.0 + 0.8), PI))
			ptype = "sports"
			tags = ["sports", "outdoor", "free", "leisure", "social"]
			jobs = [_job("Groundskeeper", 14, 7.0, 15.0, 1)]
			pname = "Grand Park Ballfields"
			_trees(6, 23.0, 18.0)
		"woods":
			_path([Vector3(-24, 0, -4), Vector3(-10, 0, 2), Vector3(-2, 0, -6), Vector3(8, 0, 4), Vector3(24, 0, -2)], 2.2)
			for k in 7:
				var rp := W(Vector3(rng.randf_range(-20, 20), 0.2, rng.randf_range(-20, 20)))
				b.sphere(rp, Vector3(rng.randf_range(1.0, 2.6), rng.randf_range(0.6, 1.4), rng.randf_range(1.0, 2.4)), Color(0.5, 0.5, 0.48), K.CONCRETE, 7)
			_trees(34, 23.0, 0.0, Vector2(1.0, 1.8))
			for k in 2:
				sp.append(_bench_seat(Vector3(-6.0 + k * 14.0, 0, 6.0), PI))
			pname = "The Rambles"
		"carousel":
			var cxf := X(Vector3(0, 0, 0), 0.0)
			b.cylinder(W(Vector3(0, 0.25, 0)), 7.0, 7.2, 0.5, Color(0.8, 0.75, 0.6), K.WOOD, 24)
			cols.add_box(W(Vector3(0, 0.25, 0)), Vector3(13.0, 0.5, 13.0))
			b.cylinder(W(Vector3(0, 2.8, 0)), 0.6, 0.6, 5.0, Color(0.95, 0.85, 0.4), K.PAINT, 12)
			for k in 12:
				var a := TAU * k / 12.0
				b.box(Transform3D(Basis(Vector3.UP, -a), W(Vector3(cos(a) * 6.0, 6.2, sin(a) * 6.0))), Vector3(3.4, 0.2, 2.0), [Color(0.85, 0.15, 0.15), Color(0.97, 0.95, 0.9)][k % 2], K.PAINT)
				var hp := Vector3(cos(a) * 5.0, 0, sin(a) * 5.0)
				b.cylinder(W(hp + Vector3(0, 3.0, 0)), 0.04, 0.04, 5.0, Color(0.9, 0.8, 0.4), K.METAL, 4)
				b.box(Transform3D(Basis(Vector3.UP, -a + PI * 0.5), W(hp + Vector3(0, 1.4, 0))), Vector3(0.35, 0.6, 1.3), Color.from_hsv(float(k) / 12.0, 0.4, 0.95), K.PAINT)
			b.cylinder(W(Vector3(0, 7.2, 0)), 0.0, 7.4, 2.0, Color(0.85, 0.2, 0.2), K.PAINT, 12)
			_sky(cxf, Vector3(14, 8, 14), Color(0.85, 0.2, 0.2), K.PAINT)
			for k in 4:
				sp.append(_bench_seat(Vector3(-15.0 + k * 10.0, 0, 15.0), PI))
			_trees(10, 22.0, 12.0)
			ptype = "fun_park"
			tags = ["leisure", "outdoor", "social", "work"]
			jobs = [_job("Carousel operator", 13, 10.0, 19.0, 1)]
			pname = "Grand Park Carousel"
		"terrace":
			b.floor_quad(W(Vector3(0, 0.03, 0)), Vector2(34.0, 26.0), Color(0.72, 0.66, 0.56), K.TILES)
			b.cylinder(W(Vector3(0, 0.4, 0)), 6.5, 6.8, 0.8, Color(0.66, 0.62, 0.56), K.CONCRETE, 28)
			b.cylinder(W(Vector3(0, 0.72, 0)), 6.1, 6.1, 0.1, Color(0.28, 0.5, 0.6), K.WATER, 28)
			b.cylinder(W(Vector3(0, 1.8, 0)), 0.8, 1.2, 2.2, Color(0.66, 0.62, 0.56), K.CONCRETE, 14)
			b.cylinder(W(Vector3(0, 3.0, 0)), 2.4, 1.6, 0.4, Color(0.66, 0.62, 0.56), K.CONCRETE, 14)
			b.sphere(W(Vector3(0, 4.4, 0)), Vector3(0.6, 1.4, 0.6), Color(0.45, 0.5, 0.42), K.METAL, 10)
			cols.add_box(W(Vector3(0, 0.45, 0)), Vector3(13.0, 0.9, 13.0))
			# colonnade arcade along the north side
			for k in 9:
				var ap := W(Vector3(-16.0 + k * 4.0, 0, -12.0))
				b.cylinder(ap + Vector3(0, 2.2, 0), 0.3, 0.32, 4.4, Color(0.75, 0.7, 0.6), K.CONCRETE, 10)
				cols.add_box(ap + Vector3(0, 2.2, 0), Vector3(0.6, 4.4, 0.6))
			b.box(X(Vector3(0, 4.7, -12.0)), Vector3(34.0, 0.6, 2.4), Color(0.72, 0.66, 0.56), K.CONCRETE)
			for k in 8:
				var a := TAU * k / 8.0
				var lp := Vector3(cos(a) * 9.5, 0, sin(a) * 9.5)
				sp.append(_bench_seat(lp, face_yaw(lp, Vector3.ZERO)))
			_trees(8, 23.0, 17.0, Vector2(1.0, 1.4))
			ptype = "plaza"
			pname = "Fountain Terrace"
		"play":
			# playground: swings, slide, sandbox
			for k in 3:
				b.box(X(Vector3(-14.0 + k * 1.6, 1.25, -8.0)), Vector3(0.06, 2.5, 0.06), Color(0.8, 0.2, 0.2), K.METAL)
			b.box(X(Vector3(-12.4, 2.5, -8.0)), Vector3(3.4, 0.1, 0.1), Color(0.8, 0.2, 0.2), K.METAL)
			b.box(X(Vector3(-6.0, 1.0, -8.0)), Vector3(1.0, 2.0, 1.0), Color(0.2, 0.5, 0.8), K.PAINT)
			b.box(X(Vector3(-6.0, 1.0, -5.8), 0.0) * Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3.ZERO), Vector3(0.8, 0.06, 3.6), Color(0.95, 0.8, 0.2), K.PAINT)
			b.floor_quad(W(Vector3(-10.0, 0.04, 0.0)), Vector2(8.0, 6.0), Color(0.88, 0.8, 0.58), K.DIRT)
			# tennis courts with fence + net
			b.floor_quad(W(Vector3(10.0, 0.03, 2.0)), Vector2(14.0, 24.0), Color(0.25, 0.45, 0.35), K.ASPHALT)
			b.floor_quad(W(Vector3(10.0, 0.04, 2.0)), Vector2(0.1, 22.0), Color(0.95, 0.95, 0.95), K.ROAD_PAINT)
			b.box(X(Vector3(10.0, 0.5, 2.0)), Vector3(12.0, 1.0, 0.04), Color(0.1, 0.1, 0.1), K.METAL)
			_fence(Vector3(3.0, 0, -10.0), Vector3(17.0, 0, -10.0), Color(0.3, 0.35, 0.3), 3.0)
			_fence(Vector3(3.0, 0, 14.0), Vector3(17.0, 0, 14.0), Color(0.3, 0.35, 0.3), 3.0)
			for k in 3:
				sp.append(_bench_seat(Vector3(-15.0 + k * 5.0, 0, 6.0), PI))
			_trees(6, 23.0, 0.0)
			ptype = "sports"
			tags = ["sports", "outdoor", "free", "leisure", "social"]
			pname = ["Grand Park Playground", "Grand Park Tennis Center"][posmod(j, 2)]
		"bandshell":
			var sxf := X(Vector3(0, 0, -12.0), 0.0)
			b.box(sxf * Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0)), Vector3(14.0, 1.2, 8.0), Color(0.82, 0.8, 0.74), K.CONCRETE)
			cols.add(sxf * Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0)), Vector3(14.0, 1.2, 8.0))
			for k in 7:
				var a := PI * k / 6.0
				var shell := sxf * Transform3D(Basis(Vector3.UP, a - PI * 0.5), Vector3(cos(a) * 6.0, 4.5, -sin(a) * 3.0 - 1.0))
				b.box(shell, Vector3(3.0, 7.0, 0.3), Color(0.92, 0.9, 0.85), K.CONCRETE)
			b.box(sxf * Transform3D(Basis.IDENTITY, Vector3(0, 8.2, -2.0)), Vector3(13.0, 0.4, 6.0), Color(0.9, 0.88, 0.82), K.CONCRETE)
			_sky(sxf, Vector3(14, 9, 8), Color(0.92, 0.9, 0.85), K.CONCRETE)
			for r in 4:
				for k in 3:
					var bp := Vector3(-8.0 + k * 8.0, 0, 0.0 + r * 3.2)
					if r % 2 == 0:
						sp.append(_bench_seat(bp, PI))
					else:
						PropsKit.bench(b, cols, X(bp, 0.0))
			_trees(10, 23.0, 15.0)
			ptype = "park"
			tags = ["leisure", "outdoor", "free", "social", "nightlife"]
			jobs = [_job("Musician", 20, 18.0, 22.0, 2)]
			pname = "Grand Park Bandshell"
	var entry := _park_entry()
	var p := _place(ptype, pname, entry, {"tags": tags, "capacity": 40, "price": 0, "jobs": jobs})
	if cb.data_mode:
		p.spots.append_array(sp)


## Seat on an open (rural) cell at local lp (y = height above ground).
func _seat_open(lp: Vector3, yaw: float) -> Dictionary:
	var seat := Seat.new()
	seat.transform = X(lp, yaw)
	node.add_child(seat)
	return {"pos": seat.transform.origin, "yaw": yaw, "kind": "seat", "seat": seat, "taken_by": -1}


## Park entrance on the side of the cell that has a street.
func _park_entry() -> Vector3:
	for d: Vector2i in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var nb: Vector2i = Vector2i(i, j) + d
		if not CityMap.is_grand_park(nb.x, nb.y) or (d.y < 0 and j == -6) or (d.y > 0 and j == -7):
			return W(Vector3(d.x, 0, d.y) * 22.0)
	return W(Vector3(0, 0, 22.0))


# ------------------------------------------------------------------ coasts
func _shore_park() -> void:
	var sp: Array = []
	_path([Vector3(-29, 0, 14), Vector3(-10, 0, 8), Vector3(10, 0, 10), Vector3(29, 0, 6)], 2.4)
	for k in 3:
		var lp := Vector3(-14.0 + k * 14.0, 0, 4.0)
		if CityMap.height_at(c.x + lp.x, c.z + lp.z) > CityMap.SEA_LEVEL + 0.5:
			sp.append(_bench_seat(lp, 0.0 if k != 1 else PI))
	_forest(10)
	_trees(8, 20.0, 0.0, Vector2(0.9, 1.4))
	var p := _place("park", ["Northpoint Park", "Tidewater Park", "Hollow Rock Park", "Ardent Bluffs"][posmod(i, 4)], W(Vector3(0, 0, 21)), {"tags": ["outdoor", "free", "jog", "leisure"], "capacity": 25, "price": 0})
	if cb.data_mode:
		p.spots.append_array(sp)


func _cliff_lighthouse() -> void:
	var base := W(Vector3(0, 0, -6.0))
	for k in 6:
		var r := 2.6 - k * 0.22
		b.cylinder(base + Vector3(0, 1.5 + k * 3.0, 0), r - 0.2, r, 3.0, Color(0.95, 0.95, 0.93) if k % 2 == 0 else Color(0.8, 0.12, 0.12), K.PAINT, 16)
	b.cylinder(base + Vector3(0, 18.8, 0), 1.5, 1.5, 1.6, Color(0.9, 0.95, 1.0), K.SIGN, 12)
	b.cylinder(base + Vector3(0, 20.2, 0), 0.0, 1.9, 1.4, Color(0.15, 0.15, 0.16), K.METAL, 12)
	b.cylinder(base + Vector3(0, 18.0, 0), 2.3, 2.3, 0.15, Color(0.15, 0.15, 0.16), K.METAL, 16)
	cols.add_box(base + Vector3(0, 9.5, 0), Vector3(5.0, 19.0, 5.0))
	cb.lamp_positions.append(base + Vector3(0, 18.8, 0))
	cb.add_to_skyline(base, Vector3(5.0, 21.0, 5.0), Color(0.95, 0.95, 0.93), K.PAINT)
	var hxf := pad(9.0, 6.0, 0.0, 9.0, 7.0)
	var e := BuildingKit.house(b, cols, hxf, 9.0, 7.0, 1, Color(0.96, 0.95, 0.9), Color(0.75, 0.15, 0.12), Color(0.98, 0.98, 0.96), rng)
	_fence(Vector3(-24, 0, -18), Vector3(24, 0, -18), Color(0.85, 0.85, 0.82), 1.1)
	var sp: Array = []
	for k in 3:
		sp.append(_bench_seat(Vector3(-12.0 + k * 6.0, 0, -15.0), 0.0))
	_forest(8)
	var p := _place("park", "Calder Point Lighthouse", e, {"tags": ["outdoor", "free", "leisure", "social", "work"], "capacity": 20, "price": 0, "jobs": [_job("Lighthouse keeper", 18, 18.0, 6.0, 1)]})
	if cb.data_mode:
		p.spots.append_array(sp)


## Viewpoint deck on the Calder Cliffs with a fence along the edge.
func _cliff_trail() -> void:
	var deck := X(Vector3(0, 0.5, -8.0))
	b.box(deck, Vector3(12.0, 0.3, 7.0), Color(0.55, 0.42, 0.3), K.WOOD)
	cols.add(deck, Vector3(12.0, 0.3, 7.0))
	for k in 6:
		b.box(deck * Transform3D(Basis.IDENTITY, Vector3(-5.5 + k * 2.2, -0.6, -3.2)), Vector3(0.2, 1.6, 0.2), Color(0.4, 0.3, 0.22), K.WOOD)
	_fence(Vector3(-18, 0, -12), Vector3(18, 0, -12), Color(0.5, 0.4, 0.3), 1.1)
	var sp: Array = []
	for k in 3:
		sp.append(_bench_seat(Vector3(-4.0 + k * 4.0, 0.65, -6.0), 0.0))
	b.box(X(Vector3(8.0, 1.0, 4.0)), Vector3(1.4, 0.9, 0.08), Color(0.35, 0.25, 0.15), K.WOOD)
	_forest(14)
	var pname: String = ["Gull Rock Overlook", "Eagle Point Trail", "Sea Cave Trailhead", "Cliffside Picnic Area"][posmod(i, 4)]
	cb.sign_label(node, pname, W(Vector3(8.0, 1.1, 4.06)), 0.0, 40, Color(1, 0.95, 0.85))
	var p := _place("park", pname, W(Vector3(0, 0, 21)), {"tags": ["outdoor", "free", "jog", "leisure", "social"], "capacity": 15, "price": 0})
	if cb.data_mode:
		p.spots.append_array(sp)
