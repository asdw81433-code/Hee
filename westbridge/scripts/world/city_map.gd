class_name CityMap
extends RefCounted
## WESTBRIDGE world layout: one big island in the sea.
##
## The world is a grid of 58 m cells (48 m lot + 10 m road). The original 5x4 town
## (cells gi 0..4, gj 0..3) is preserved unchanged in the middle; the rest of the
## world is described by district rectangles around it. Everything is surrounded by
## sea, so the whole map is an island:
##
##   WEST (mainland, Westbridge)
##     north : Calder Cliffs (sea cliffs, lighthouse), Fort Calder military base (NW),
##             Hillside (elevated) with the summit park
##     middle: Route 9 highway corridor (gj = -1) from coast to coast,
##             Countryside, Pine Grove suburbs, the original town, Sunset Coast beaches (W)
##     south : Harbor Industrial + container port (SW), Westbridge Beach town + beach
##   the Calder River (gi = 5) from the Calder Dam in the north to the sea
##   EAST (Ardent Island, a dense island borough inspired by big-city grids)
##     Ardent Heights (uptown rowhouses), Grand Park (a 4x4 cell park with a pond),
##     Parkside, Neon Row + Midtown (towers, Meridian Spire, Neon Square),
##     Downtown, Lantern Quarter, Financial District, Harbor Point (ferry, waterfront)
##
## Coordinates: cell (gi, gj) centre = ((gi-2)*58, 0, (gj-1.5)*58). North = -Z.

const BLOCK := 48.0
const ROAD := 10.0
const PITCH := BLOCK + ROAD
const SIDEWALK := 3.0
const CURB_H := 0.15
const COLS := 5          ## original town (kept for compatibility)
const ROWS := 4
const GI_MIN := -9
const GI_MAX := 13
const GJ_MIN := -12
const GJ_MAX := 7
const SEA_LEVEL := -0.8
const RIVER_LEVEL := -1.8
const RIVER_X := 174.0
const RIVER_NORTH := -462.0      ## the river ends at the Calder Dam (sea beyond)
const RIVER_SOUTH := 176.0       ## ...and meets the sea under the coastal bridge
const POND_C := Vector2(435.0, -522.0)   ## Grand Park pond (ellipse)
const POND_R := Vector2(44.0, 30.0)
const POND_LEVEL := -0.6
const HIGHWAY_Z := -145.0
const HIGHWAY_W := 20.0
const HIGHWAY_X0 := -551.0       ## Route 9 runs from the west coast...
const HIGHWAY_X1 := 609.0        ## ...to the east shore of Ardent Island
## Horizontal grid lines (index b) where a bridge crosses the river.
const BRIDGE_LINES := [-2, 1, 3, 5]
## Vertical grid lines (index a) with a Route 9 node; streets cross where they
## continue on both sides. -7 and 13 are the two ends of the highway.
const HIGHWAY_JUNCTIONS := [-7, -5, -3, 0, 2, 4, 7, 9, 11, 13]

## [col][row] block types of the original town
const LAYOUT := [
	["houses", "houses", "apartments", "houses"],
	["houses", "park", "houses", "sports_park"],
	["market", "diner_block", "town_plaza", "warehouse"],
	["shops", "quickstop", "shops2", "garage_yard"],
	["offices", "bank_hotel", "parking", "offices2"],
]

const DISTRICTS := ["Maple Heights", "Maple Heights", "Old Town", "Old Town", "Downtown"]
const STREETS_NS := ["Cedar Ln", "Birch Ave", "Main St", "Mill Rd", "Harbor Rd", "Lake Dr"]
const STREETS_EW := ["Pine St", "Oak St", "Elm St", "Market St", "Quarry Rd"]
const _NS_POOL := ["Ridge Rd", "Fort Rd", "Sawmill Ln", "Hollow Rd", "Linden Ave", "Aspen Way", "Willow Ln",
	"River Rd", "Grand Ave", "Bay St", "Lighthouse Rd", "Canal St", "Summit Rd"]
const _EW_POOL := ["Vista Dr", "Crest Rd", "Overlook Rd", "Hillcrest Ave", "Route 9 South", "Sycamore St",
	"Shore Dr", "Beach Blvd", "Dock St", "Pier Rd", "Highland Ave", "Neon Blvd"]
## Ardent Island: avenues run north-south, numbered streets east-west.
const ISLAND_AVENUES := ["Westshore Dr", "Lexford Ave", "Park West", "Meridian Ave", "Grand Ave", "Park East", "Harbor Ave", "Eastshore Dr"]

## Colour of each district on the map.
const DISTRICT_COLORS := {
	"Maple Heights": Color(0.55, 0.75, 0.45), "Old Town": Color(0.85, 0.62, 0.42), "Downtown": Color(0.45, 0.6, 0.85),
	"Pine Grove": Color(0.6, 0.8, 0.55), "Hillside": Color(0.5, 0.65, 0.4), "Neon Row": Color(0.85, 0.4, 0.75),
	"Westbridge Beach": Color(0.95, 0.85, 0.55), "Harbor Industrial": Color(0.6, 0.6, 0.62), "Fort Calder": Color(0.45, 0.5, 0.35),
	"Countryside": Color(0.7, 0.75, 0.4), "Route 9": Color(0.4, 0.4, 0.42), "Calder River": Color(0.3, 0.5, 0.75), "Sea": Color(0.25, 0.45, 0.7),
	"Sunset Coast": Color(0.96, 0.78, 0.5), "Calder Cliffs": Color(0.42, 0.55, 0.38),
	"Ardent Heights": Color(0.78, 0.55, 0.45), "Grand Park": Color(0.35, 0.68, 0.35), "Parkside": Color(0.7, 0.72, 0.55),
	"Midtown": Color(0.55, 0.55, 0.85), "Lantern Quarter": Color(0.9, 0.35, 0.3), "Financial District": Color(0.35, 0.5, 0.7),
	"Harbor Point": Color(0.5, 0.75, 0.8),
}

static var _types: Dictionary = {}


# ------------------------------------------------------------------ cells
static func _init_types() -> void:
	if not _types.is_empty():
		return
	var t := _types
	# Original town
	for i in COLS:
		for j in ROWS:
			t[Vector2i(i, j)] = LAYOUT[i][j]
	# Pine Grove suburbs (gi -4..-1, gj 0..3)
	var sub := [["sub_houses", "sub_houses", "sub_park", "sub_houses"],
		["sub_houses", "school", "sub_houses", "church"],
		["supermarket", "sub_houses", "sub_houses", "water_tower"],
		["sub_houses", "community_pool", "sub_houses", "sub_houses"]]
	for k in 4:
		for j in 4:
			t[Vector2i(-4 + k, j)] = sub[k][j]
	# Hillside (gi -1..4, gj -4..-2) + summit (gj -5)
	var hill := {-2: ["villas", "villas", "hill_cafe", "villas", "villas", "villas"],
		-3: ["villas", "mansion", "villas", "villas", "vineyard", "villas"],
		-4: ["mansion", "villas", "villas", "observatory", "villas", "mansion"],
		-5: ["hill_park", "hill_park", "lookout", "hill_park", "hill_park", "radio_tower"]}
	for j in hill.keys():
		for k in 6:
			t[Vector2i(-1 + k, j)] = hill[j][k]
	# Neon Row entertainment (gi 6..8, gj -4..-2)
	var ent := {-2: ["nightlife", "cinema", "nightlife"], -3: ["arcade_bowling", "arena", "nightlife"], -4: ["concert_hall", "nightlife", "fun_park"]}
	for j in ent.keys():
		for k in 3:
			t[Vector2i(6 + k, j)] = ent[j][k]
	# Downtown CBD (gi 6..8, gj 0..3)
	var dt := [["towers", "police_hq", "towers", "city_mall"],
		["central_plaza", "towers_tall", "central_station", "towers"],
		["towers", "hospital", "towers", "res_towers"]]
	for k in 3:
		for j in 4:
			t[Vector2i(6 + k, j)] = dt[k][j]
	# Beach town (gj 4) and beach (gj 5)
	var beach_town := {0: "beach_houses", 1: "beach_shops", 2: "pier_plaza", 3: "beach_shops", 4: "beach_houses", 6: "resort", 7: "marina", 8: "lighthouse_park", 9: "beach_houses"}
	for gi in beach_town.keys():
		t[Vector2i(gi, 4)] = beach_town[gi]
	for gi in [0, 1, 2, 3, 4, 6, 7, 8, 9, 10, 11, 12, -7, -6, -5]:
		t[Vector2i(gi, 5)] = "beach"
	t[Vector2i(2, 5)] = "beach_pier"
	t[Vector2i(7, 5)] = "beach_marina"
	t[Vector2i(10, 5)] = "beach_pier"
	# Harbor Industrial (gi -4..-1, gj 4..5)
	var ind := {4: ["factory", "warehouses", "rail_yard", "scrapyard"], 5: ["fuel_depot", "container_port", "container_port", "fish_docks"]}
	for j in ind.keys():
		for k in 4:
			t[Vector2i(-4 + k, j)] = ind[j][k]
	# Fort Calder military base (gi -7..-4, gj -5..-3)
	var mil := {-5: ["mil_runway", "mil_runway", "mil_runway", "mil_runway"],
		-4: ["mil_hangar", "mil_hangar", "mil_tower", "mil_motorpool"],
		-3: ["mil_barracks", "mil_hq", "mil_training", "mil_gate"]}
	for j in mil.keys():
		for k in 4:
			t[Vector2i(-7 + k, j)] = mil[j][k]
	# Countryside
	var rural := {
		Vector2i(-7, 0): "forest", Vector2i(-6, 0): "rural_gas", Vector2i(-5, 0): "farm",
		Vector2i(-7, 1): "field", Vector2i(-6, 1): "farm", Vector2i(-5, 1): "field",
		Vector2i(-7, 2): "orchard", Vector2i(-6, 2): "windmill_farm", Vector2i(-5, 2): "field",
		Vector2i(-7, 3): "forest", Vector2i(-6, 3): "campground", Vector2i(-5, 3): "farm",
		Vector2i(-7, 4): "forest", Vector2i(-6, 4): "field", Vector2i(-5, 4): "forest",
		Vector2i(-7, -2): "field", Vector2i(-6, -2): "farm", Vector2i(-5, -2): "field", Vector2i(-4, -2): "field",
		Vector2i(-3, -5): "forest", Vector2i(-2, -5): "forest", Vector2i(-3, -4): "orchard", Vector2i(-2, -4): "farm",
		Vector2i(-3, -3): "field", Vector2i(-2, -3): "field", Vector2i(-3, -2): "farm", Vector2i(-2, -2): "field",
	}
	for k in rural.keys():
		t[k] = rural[k]
	# Sunset Coast: the west shore (gi -8) - woods in the north, beaches south of Route 9.
	for gj in range(-5, 6):
		t[Vector2i(-8, gj)] = "beach_west" if gj >= -1 else ("field" if gj == -5 else "forest")
	# Calder Cliffs: the plateau north of the summit ends in sea cliffs (gj -6).
	for gi in range(-8, 5):
		t[Vector2i(gi, -6)] = "field" if gi in [-7, -6] else "forest"
	t[Vector2i(0, -6)] = "cliff_lighthouse"
	for gi in [-5, 2]:
		t[Vector2i(gi, -6)] = "cliff_trail"
	# Ardent Island (gi 6..12): rows north -> south, columns west -> east.
	var island := {
		-11: ["shore_park", "shore_park", "shore_park", "beach_north", "shore_park", "shore_park", "shore_park"],
		-10: ["rowhouses", "rowhouses", "uptown_shops", "church", "rowhouses", "school", "res_towers"],
		-9: ["res_towers", "rowhouses", "uptown_shops", "rowhouses", "supermarket", "rowhouses", "rowhouses"],
		-8: ["rowhouses", "art_museum", "gp_meadow", "gp_lake", "gp_lake", "gp_fields", "res_towers"],
		-7: ["res_towers", "res_towers", "gp_woods", "gp_lake", "gp_boathouse", "gp_carousel", "history_museum"],
		-6: ["rowhouses", "grand_hotel", "gp_lawn", "gp_terrace", "gp_terrace", "gp_play", "res_towers"],
		-5: ["res_towers", "towers", "gp_bandshell", "gp_meadow", "gp_meadow", "gp_play", "rowhouses"],
	}
	for j in island.keys():
		for k in 7:
			t[Vector2i(6 + k, j)] = island[j][k]
	var east := {   # gi 9..12 beside Neon Row / Downtown / the beach town
		-4: ["towers_tall", "towers", "towers", "convention_center"],
		-3: ["neon_square", "meridian_spire", "towers_tall", "grand_hotel"],
		-2: ["playhouse", "towers_tall", "towers", "res_towers"],
		0: ["lantern_market", "lofts", "lofts", "res_towers"],
		1: ["lantern_quarter", "city_hall", "towers_tall", "towers"],
		2: ["lantern_quarter", "exchange", "towers_tall", "towers_tall"],
		3: ["towers", "towers_tall", "towers", "res_towers"],
	}
	for j in east.keys():
		for k in 4:
			t[Vector2i(9 + k, j)] = east[j][k]
	t[Vector2i(10, 4)] = "ferry_terminal"
	t[Vector2i(11, 4)] = "harbor_park"
	t[Vector2i(12, 4)] = "harbor_park"
	# Calder river (with the dam at its north end), Route 9 highway corridor
	for j in range(-11, 6):
		t[Vector2i(5, j)] = "river"
	for gi in range(-7, 13):
		t[Vector2i(gi, -1)] = "highway"


## Cells that belong to the island (everything else is open sea).
static func _is_land(gi: int, gj: int) -> bool:
	if gi >= -8 and gi <= 4:
		return gj >= -6 and gj <= 5
	if gi == 5 or (gi >= 6 and gi <= 12):
		return gj >= -11 and gj <= 5
	return false


static func cell_type(gi: int, gj: int) -> String:
	_init_types()
	if gi < GI_MIN or gi > GI_MAX or gj < GJ_MIN or gj > GJ_MAX or not _is_land(gi, gj):
		return "sea"
	return _types.get(Vector2i(gi, gj), "forest")


## block = raised urban block with sidewalks; rural = open land with paths;
## water / corridor / beach / outside handled specially.
static func cell_kind(gi: int, gj: int) -> String:
	var t := cell_type(gi, gj)
	match t:
		"sea", "river", "lake":
			return "water"
		"highway":
			return "corridor"
		"beach", "beach_pier", "beach_marina", "beach_west", "beach_north":
			return "beach"
		"outside":
			return "outside"
		"forest", "field", "farm", "orchard", "windmill_farm", "campground", "rural_gas", "hill_park", "lookout", "radio_tower", "shore_park", "cliff_lighthouse", "cliff_trail":
			return "rural"
	if t.begins_with("gp_"):
		return "rural"
	return "block"


## Rural cells that people travel to (they get dirt roads).
static func is_rural_destination(gi: int, gj: int) -> bool:
	return cell_type(gi, gj) in ["farm", "windmill_farm", "campground", "rural_gas", "lookout", "radio_tower", "orchard", "cliff_lighthouse", "cliff_trail"]


static func is_grand_park(gi: int, gj: int) -> bool:
	return cell_type(gi, gj).begins_with("gp_")


static func cell_district(gi: int, gj: int) -> String:
	var t := cell_type(gi, gj)
	if gi >= 0 and gi <= 4 and gj >= 0 and gj <= 3:
		if t in ["warehouse", "garage_yard"]:
			return "Harbor Industrial"
		return DISTRICTS[gi]
	if t == "highway":
		return "Route 9"
	if t in ["river", "lake"]:
		return "Calder River"
	if t == "sea":
		return "Sea"
	if t.begins_with("mil_"):
		return "Fort Calder"
	if gi >= 6 and gi <= 12:
		if gj <= -9:
			return "Ardent Heights"
		if gj <= -5:
			return "Grand Park" if gi >= 8 and gi <= 11 else "Parkside"
		if gj <= -2:
			return "Neon Row" if gi <= 8 else "Midtown"
		if gj >= 0 and gj <= 3:
			if gi <= 8:
				return "Downtown"
			if (gi == 9 and gj <= 2) or (gj == 0 and gi <= 11):
				return "Lantern Quarter"
			return "Financial District"
		if gi >= 10:
			return "Harbor Point"
		return "Westbridge Beach"
	if gj == -6:
		return "Calder Cliffs"
	if gi == -8:
		return "Sunset Coast"
	if gj >= 4:
		if gi >= -4 and gi <= -1:
			return "Harbor Industrial"
		return "Westbridge Beach" if gi >= 0 else "Countryside"
	if gi >= -4 and gi <= -1 and gj >= 0:
		return "Pine Grove"
	if gi >= -1 and gi <= 4 and gj <= -2:
		return "Hillside"
	return "Countryside"


## Street name of vertical grid line a (x = (a-2.5)*58) / horizontal line b.
static func street_ns(a: int) -> String:
	if a >= 6 and a <= 13:
		return ISLAND_AVENUES[a - 6]
	if a >= 0 and a < STREETS_NS.size():
		return STREETS_NS[a]
	return _NS_POOL[posmod(a + 7, _NS_POOL.size())]

static func street_ew(b: int) -> String:
	if b >= 0 and b < STREETS_EW.size():
		return STREETS_EW[b]
	return _EW_POOL[posmod(b + 5, _EW_POOL.size())]


## Numbered cross streets of Ardent Island (higher numbers further north).
static func island_street(b: int) -> String:
	var n := (6 - b) * 8 + 2
	var suf := "th"
	if n % 100 < 11 or n % 100 > 13:
		suf = ["th", "st", "nd", "rd", "th", "th", "th", "th", "th", "th"][n % 10]
	return "%d%s St" % [n, suf]


## Every cell of the playable grid (row-major, north to south).
static func all_cells() -> Array:
	var out: Array = []
	for gj in range(GJ_MIN, GJ_MAX + 1):
		for gi in range(GI_MIN, GI_MAX + 1):
			out.append(Vector2i(gi, gj))
	return out


static func is_original_town(gi: int, gj: int) -> bool:
	return gi >= 0 and gi < COLS and gj >= 0 and gj < ROWS


## Deterministic per-cell seed so the data pass and the streamed visual pass of a
## cell replay exactly the same random sequence.
static func cell_seed(world_seed: int, gi: int, gj: int) -> int:
	return hash([world_seed, gi, gj])


## Number of urban blocks (raised blocks with sidewalks) in the world.
static func urban_block_count() -> int:
	var n := 0
	for c in all_cells():
		if cell_kind(c.x, c.y) == "block":
			n += 1
	return n


## All district names that contain at least one cell.
static func district_names() -> Array:
	var d := {}
	for c in all_cells():
		var k := cell_kind(c.x, c.y)
		if k == "water" or k == "outside":
			continue
		d[cell_district(c.x, c.y)] = true
	return d.keys()


static func block_center(i: int, j: int) -> Vector3:
	return Vector3((i - (COLS - 1) * 0.5) * PITCH, 0.0, (j - (ROWS - 1) * 0.5) * PITCH)


## Cell centre including terrain height.
static func cell_center(gi: int, gj: int) -> Vector3:
	var p := block_center(gi, gj)
	p.y = height_at(p.x, p.z)
	return p


static func cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(int(round(pos.x / PITCH + (COLS - 1) * 0.5)), int(round(pos.z / PITCH + (ROWS - 1) * 0.5)))


static func block_type(i: int, j: int) -> String:
	return cell_type(i, j)


static func district_at(pos: Vector3) -> String:
	var c := cell_of(pos)
	if absf(pos.z - HIGHWAY_Z) < HIGHWAY_W * 0.5 + 1.0 and pos.x > HIGHWAY_X0 - 2.0 and pos.x < HIGHWAY_X1 + 2.0:
		return "Route 9"
	return cell_district(c.x, c.y)


## Intersection (a, b) world position (flat).
static func intersection(a: int, b: int) -> Vector3:
	return Vector3((a - 2.5) * PITCH, 0.0, (b - 2.0) * PITCH)


## Half extent of the original town incl. the outer ring roads (compatibility).
static func half_extent() -> Vector2:
	return Vector2(COLS * PITCH * 0.5 + ROAD * 0.5, ROWS * PITCH * 0.5 + ROAD * 0.5)


## World bounds (x0, z0, x1, z1) of the whole grid.
static func world_rect() -> Rect2:
	var a := intersection(GI_MIN, GJ_MIN)
	var b := intersection(GI_MAX + 1, GJ_MAX + 1)
	return Rect2(a.x, a.z, b.x - a.x, b.z - a.z)


static func road_xs() -> Array:
	var out: Array = []
	for i in COLS + 1:
		out.append((i - COLS * 0.5) * PITCH)
	return out


static func road_zs() -> Array:
	var out: Array = []
	for j in ROWS + 1:
		out.append((j - ROWS * 0.5) * PITCH)
	return out


# ------------------------------------------------------------------ roads
## Road kind on the vertical grid edge between cells (a-1, b) and (a, b).
## "" = no road, "street", "dirt", "crossing" (N-S road through the highway corridor)
static func vedge(a: int, b: int) -> String:
	if cell_type(a - 1, b) == "mil_runway" and cell_type(a, b) == "mil_runway":
		return ""          # the airfield runway runs straight through
	var w := cell_kind(a - 1, b)
	var e := cell_kind(a, b)
	if w == "corridor" and e == "corridor":
		# Route 9 junctions: only on chosen lines where streets continue on both sides.
		if a in HIGHWAY_JUNCTIONS and vedge(a, b - 1) != "" and vedge(a, b + 1) != "":
			return "crossing"
		return ""
	if _is_sea(a - 1, b) or _is_sea(a, b):
		return ""
	if w == "block" or e == "block":
		if w == "water" and e == "water":
			return ""
		return "street"
	if (w == "rural" and is_rural_destination(a - 1, b)) or (e == "rural" and is_rural_destination(a, b)):
		if w != "water" and e != "water" and w != "outside" and e != "outside" and w != "beach" and e != "beach":
			return "dirt"
	return ""


static func _is_sea(gi: int, gj: int) -> bool:
	return cell_type(gi, gj) == "sea"


## Road kind on the horizontal grid edge between cells (a, b-1) and (a, b).
static func hedge(a: int, b: int) -> String:
	if b == -6 and is_grand_park(a, b - 1) and is_grand_park(a, b):
		return "street"    # Grand Park transverse road
	var n := cell_kind(a, b - 1)
	var s := cell_kind(a, b)
	if n == "water" and s == "water":
		return "bridge" if a == 5 and b in BRIDGE_LINES else ""
	if _is_sea(a, b - 1) or _is_sea(a, b):
		return ""
	if n == "block" or s == "block":
		if n == "water" and s == "water":
			return ""
		return "street"
	if n == "corridor" or s == "corridor":
		var other_gj := b - 1 if s == "corridor" else b
		if cell_kind(a, other_gj) == "rural" and is_rural_destination(a, other_gj):
			return "dirt"
		return ""
	if (n == "rural" and is_rural_destination(a, b - 1)) or (s == "rural" and is_rural_destination(a, b)):
		if n != "water" and s != "water" and n != "outside" and s != "outside" and n != "beach" and s != "beach":
			return "dirt"
	return ""


static func road_width(kind: String) -> float:
	return 6.0 if kind == "dirt" else ROAD


# ------------------------------------------------------------------ terrain
## Distance from (x, z) to the rectangle [x0, x1] x [z0, z1] (0 inside).
static func _rect_d(x: float, z: float, x0: float, z0: float, x1: float, z1: float) -> float:
	var dx := maxf(maxf(x0 - x, x - x1), 0.0)
	var dz := maxf(maxf(z0 - z, z - z1), 0.0)
	return sqrt(dx * dx + dz * dz)


## 0..1 inside the Grand Park pond ellipse (1 at the centre).
static func _pond(x: float, z: float) -> float:
	return Vector2((x - POND_C.x) / POND_R.x, (z - POND_C.y) / POND_R.y).length()


## Ground height (metres) anywhere in the world. Smooth, analytic, cheap.
##  - hills north of Route 9 (west of the river) rising to the summit, ending in sea cliffs
##  - the Calder river valley from the dam to the sea, the Grand Park pond
##  - coasts: "soft" shores (beaches, sand slopes) and "hard" ones (quay walls of the
##    harbour and of Ardent Island). Everything outside the island drops to the sea floor.
static func height_at(x: float, z: float) -> float:
	var h := 0.0
	var hill_n := smoothstep(-172.0, -355.0, z)
	var hill_x := smoothstep(-300.0, -205.0, x) * (1.0 - smoothstep(118.0, 150.0, x))
	h += hill_n * 20.0 * hill_x
	var summit := smoothstep(-352.0, -395.0, z) * hill_x
	h += summit * (6.0 + 3.0 * sin(x * 0.021 + 0.6))
	h *= 1.0 - smoothstep(-440.0, -474.0, z)          # Calder Cliffs
	if z < 236.0 and z > -472.0:
		var valley := 1.0 - smoothstep(19.0, 20.5, absf(x - RIVER_X))
		h = lerpf(h, -3.8, valley)
	var pr := _pond(x, z)
	if pr < 1.0:
		h = lerpf(h, -2.6, 1.0 - smoothstep(0.8, 1.0, pr))
	# Soft shores: the mainland, the south beaches of the island, the north tip beach.
	var soft := minf(minf(_rect_d(x, z, -555.0, -440.0, 300.0, 178.0), _rect_d(x, z, 196.0, -300.0, 520.0, 178.0)),
		minf(_rect_d(x, z, 520.0, 140.0, 600.0, 178.0), _rect_d(x, z, 330.0, -740.0, 470.0, -600.0)))
	var drop := smoothstep(0.0, 56.0, soft) * 1.7 + smoothstep(54.0, 142.0, soft) * 5.5
	if drop > 0.0:
		# Quay walls: Harbor Industrial and Ardent Island stay flat right up to the water.
		var hard := minf(_rect_d(x, z, -377.0, 100.0, -145.0, 232.0), _rect_d(x, z, 196.0, -740.0, 615.0, 178.0))
		drop = minf(drop, smoothstep(0.0, 1.5, hard) * 3.0 + smoothstep(1.5, 30.0, hard) * 4.2)
	return h - drop


## Height used for road surfaces: bridges stay level over the river.
static func road_height_at(x: float, z: float) -> float:
	var h := height_at(x, z)
	if absf(x - RIVER_X) < 26.0 and z < 236.0 and z > -472.0:
		return maxf(h, 0.0)
	return h


## Walkable surface height of a lot/sidewalk at (x, z): terrain + curb.
static func ground_y(x: float, z: float) -> float:
	return height_at(x, z) + CURB_H


static func is_water(x: float, z: float) -> bool:
	var lvl := water_level_at(x, z)
	return lvl > -50.0 and height_at(x, z) < lvl - 0.2


## Water surface height at (x, z): the pond, the river (between the dam and the coastal
## bridge) or the sea. -100 on dry land well above any water.
static func water_level_at(x: float, z: float) -> float:
	var lvl := SEA_LEVEL
	if _pond(x, z) < 1.05:
		lvl = POND_LEVEL
	elif absf(x - RIVER_X) < 21.0 and z > RIVER_NORTH and z < RIVER_SOUTH:
		lvl = RIVER_LEVEL
	if height_at(x, z) > lvl + 0.5:
		return -100.0
	return lvl
