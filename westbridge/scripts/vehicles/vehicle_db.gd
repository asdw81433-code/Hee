class_name VehicleDB
extends RefCounted
## Every drivable / sailable / flyable vehicle type.
##
## Dimensions are in metres (length along -Z = forward). Cars are VehicleBody3D,
## boats and aircraft are RigidBody3D with their own force models.
##   style: body silhouette used by VehicleMesh (sedan, hatch, pickup, van, sports, suv, bus)
##   power: engine force (N) per driven wheel pair, top: top speed (m/s)

const LAND := {
	"compact": {"name": "Bellmont Compact", "class": "car", "style": "hatch", "len": 3.9, "wid": 1.72, "hgt": 1.48, "mass": 1050.0, "power": 2300.0, "top": 46.0, "seats": 4, "price": 9000},
	"sedan": {"name": "Arden Sedan", "class": "car", "style": "sedan", "len": 4.6, "wid": 1.82, "hgt": 1.45, "mass": 1350.0, "power": 3000.0, "top": 55.0, "seats": 4, "price": 18000},
	"taxi": {"name": "Arden Cab", "class": "car", "style": "sedan", "len": 4.6, "wid": 1.82, "hgt": 1.45, "mass": 1380.0, "power": 2900.0, "top": 52.0, "seats": 4, "paint": Color(0.98, 0.78, 0.12), "price": 15000},
	"suv": {"name": "Ridgeway SUV", "class": "car", "style": "suv", "len": 4.8, "wid": 1.95, "hgt": 1.78, "mass": 1900.0, "power": 3900.0, "top": 50.0, "seats": 5, "price": 32000},
	"pickup": {"name": "Hauler Pickup", "class": "car", "style": "pickup", "len": 5.3, "wid": 1.98, "hgt": 1.82, "mass": 2000.0, "power": 4000.0, "top": 48.0, "seats": 2, "price": 27000},
	"van": {"name": "Courier Van", "class": "car", "style": "van", "len": 5.2, "wid": 2.0, "hgt": 2.2, "mass": 2200.0, "power": 3600.0, "top": 42.0, "seats": 2, "price": 24000},
	"sports": {"name": "Vexa GT", "class": "car", "style": "sports", "len": 4.4, "wid": 1.92, "hgt": 1.22, "mass": 1300.0, "power": 5600.0, "top": 78.0, "seats": 2, "price": 95000},
	"police": {"name": "Police Cruiser", "class": "car", "style": "sedan", "len": 4.9, "wid": 1.88, "hgt": 1.5, "mass": 1650.0, "power": 4400.0, "top": 64.0, "seats": 4, "paint": Color(0.12, 0.13, 0.16), "police": true, "price": 0},
	"ambulance": {"name": "Ambulance", "class": "car", "style": "van", "len": 5.6, "wid": 2.05, "hgt": 2.5, "mass": 2600.0, "power": 4200.0, "top": 46.0, "seats": 2, "paint": Color(0.95, 0.95, 0.93), "price": 0},
	"bus": {"name": "City Bus", "class": "car", "style": "bus", "len": 10.5, "wid": 2.5, "hgt": 3.0, "mass": 9000.0, "power": 11000.0, "top": 30.0, "seats": 1, "paint": Color(0.15, 0.45, 0.75), "price": 0},
	"motorbike": {"name": "Rapide 600", "class": "bike", "style": "moto", "len": 2.1, "wid": 0.8, "hgt": 1.15, "mass": 260.0, "power": 1500.0, "top": 52.0, "seats": 2, "price": 7000},
	"bicycle": {"name": "City Bicycle", "class": "bike", "style": "bicycle", "len": 1.75, "wid": 0.6, "hgt": 1.05, "mass": 95.0, "power": 260.0, "top": 9.5, "seats": 1, "price": 300},
	"jeep": {"name": "Army Jeep", "class": "car", "style": "suv", "len": 4.2, "wid": 1.9, "hgt": 1.75, "mass": 1700.0, "power": 4200.0, "top": 40.0, "seats": 4, "paint": Color(0.33, 0.37, 0.24), "price": 0},
	"limo": {"name": "Regent Limousine", "class": "car", "style": "sedan", "len": 6.6, "wid": 1.92, "hgt": 1.46, "mass": 2400.0, "power": 4400.0, "top": 50.0, "seats": 4, "paint": Color(0.05, 0.05, 0.06), "price": 120000},
	"muscle": {"name": "Brawler V8", "class": "car", "style": "sports", "len": 4.8, "wid": 1.92, "hgt": 1.3, "mass": 1550.0, "power": 6300.0, "top": 72.0, "seats": 2, "price": 48000},
	"supercar": {"name": "Zenith RS", "class": "car", "style": "sports", "len": 4.5, "wid": 2.0, "hgt": 1.12, "mass": 1250.0, "power": 7800.0, "top": 95.0, "seats": 2, "price": 380000},
	"truck": {"name": "Box Truck", "class": "car", "style": "van", "len": 7.4, "wid": 2.4, "hgt": 3.2, "mass": 6500.0, "power": 9800.0, "top": 32.0, "seats": 2, "paint": Color(0.92, 0.92, 0.9), "price": 60000},
	"firetruck": {"name": "Fire Engine", "class": "car", "style": "van", "len": 8.4, "wid": 2.5, "hgt": 3.1, "mass": 9000.0, "power": 12500.0, "top": 34.0, "seats": 2, "paint": Color(0.78, 0.08, 0.08), "price": 0},
	"scooter": {"name": "Zippy 125 Scooter", "class": "bike", "style": "moto", "len": 1.8, "wid": 0.7, "hgt": 1.1, "mass": 130.0, "power": 700.0, "top": 24.0, "seats": 2, "price": 2500},
	"dirtbike": {"name": "Trail 250", "class": "bike", "style": "moto", "len": 2.1, "wid": 0.75, "hgt": 1.2, "mass": 115.0, "power": 1350.0, "top": 40.0, "seats": 1, "price": 6000},
}
const WATER := {
	"speedboat": {"name": "Wavecutter Speedboat", "class": "boat", "len": 6.5, "wid": 2.3, "hgt": 1.3, "mass": 1400.0, "power": 26000.0, "top": 30.0, "seats": 4, "paint": Color(0.95, 0.95, 0.96)},
	"fishing": {"name": "Harbor Trawler", "class": "boat", "len": 8.0, "wid": 2.9, "hgt": 1.6, "mass": 3200.0, "power": 30000.0, "top": 15.0, "seats": 3, "paint": Color(0.85, 0.3, 0.2), "cabin": true},
	"jetski": {"name": "Splash Jet Ski", "class": "boat", "len": 3.0, "wid": 1.1, "hgt": 0.9, "mass": 380.0, "power": 9000.0, "top": 26.0, "seats": 1, "paint": Color(0.2, 0.55, 0.9), "open": true},
	"yacht": {"name": "Ocean Star Yacht", "class": "boat", "len": 13.5, "wid": 4.0, "hgt": 2.6, "mass": 11000.0, "power": 160000.0, "top": 17.0, "seats": 6, "paint": Color(0.97, 0.97, 0.98), "cabin": true},
}
const AIR := {
	"plane": {"name": "Skylark 2-seat", "class": "plane", "len": 7.6, "wid": 10.4, "hgt": 2.4, "mass": 1100.0, "power": 9500.0, "top": 75.0, "seats": 2, "paint": Color(0.95, 0.95, 0.96)},
	"jet": {"name": "Falcon Jet", "class": "plane", "len": 11.0, "wid": 9.6, "hgt": 2.8, "mass": 1600.0, "power": 21000.0, "top": 120.0, "seats": 1, "paint": Color(0.55, 0.58, 0.62)},
	"heli": {"name": "Hornet Helicopter", "class": "heli", "len": 9.0, "wid": 2.2, "hgt": 2.9, "mass": 1500.0, "power": 0.0, "top": 55.0, "seats": 4, "paint": Color(0.15, 0.2, 0.32)},
}
const PAINTS := [Color(0.72, 0.1, 0.1), Color(0.1, 0.2, 0.5), Color(0.92, 0.92, 0.9), Color(0.08, 0.08, 0.09), Color(0.55, 0.56, 0.58),
	Color(0.2, 0.42, 0.3), Color(0.85, 0.55, 0.12), Color(0.35, 0.18, 0.4), Color(0.6, 0.75, 0.85), Color(0.45, 0.3, 0.2)]


static func get_def(id: String) -> Dictionary:
	if LAND.has(id):
		return LAND[id]
	if WATER.has(id):
		return WATER[id]
	return AIR.get(id, {})


static func category(id: String) -> String:
	return "land" if LAND.has(id) else ("water" if WATER.has(id) else ("air" if AIR.has(id) else ""))


static func paint_for(id: String, rng: RandomNumberGenerator) -> Color:
	var d := get_def(id)
	if d.has("paint"):
		return d.paint
	return PAINTS[rng.randi() % PAINTS.size()]


## Weighted pick of ordinary street cars (what you see parked / in traffic).
static func random_street_car(rng: RandomNumberGenerator) -> String:
	var table := [["compact", 26], ["sedan", 30], ["suv", 16], ["pickup", 12], ["van", 7], ["taxi", 9], ["sports", 3], ["motorbike", 5], ["bicycle", 3],
		["muscle", 3], ["supercar", 1], ["limo", 1], ["truck", 4], ["scooter", 4], ["dirtbike", 1]]
	var total := 0
	for t in table:
		total += int(t[1])
	var r := rng.randi() % total
	for t in table:
		r -= int(t[1])
		if r < 0:
			return t[0]
	return "sedan"
