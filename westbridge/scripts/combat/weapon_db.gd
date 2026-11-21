class_name WeaponDB
extends RefCounted
## Weapons. damage per bullet (pellet), rate = shots per second, spread in degrees,
## force = knock-back impulse, mag = magazine size, auto = hold to fire.

const WEAPONS := {
	"fists": {"name": "Fists", "kind": "melee", "damage": 8.0, "rate": 2.2, "range": 1.6, "force": 75.0, "hold": "none", "aim_hold": "none"},
	"bat": {"name": "Baseball bat", "kind": "melee", "damage": 22.0, "rate": 1.4, "range": 2.0, "force": 190.0, "hold": "hold_bat", "aim_hold": "hold_bat", "price": 45},
	"pistol": {"name": "M9 Pistol", "kind": "gun", "damage": 18.0, "rate": 3.5, "range": 70.0, "spread": 1.2, "force": 70.0, "mag": 12, "reload": 1.3, "auto": false,
		"recoil": 0.18, "hold": "hold_gun_low", "aim_hold": "hold_aim_pistol", "ammo": "ammo_pistol", "price": 380, "sound": 1.0},
	"smg": {"name": "Vector SMG", "kind": "gun", "damage": 12.0, "rate": 11.0, "range": 55.0, "spread": 3.0, "force": 45.0, "mag": 30, "reload": 1.8, "auto": true,
		"recoil": 0.1, "hold": "hold_rifle_low", "aim_hold": "hold_aim_rifle", "ammo": "ammo_smg", "price": 1450, "sound": 1.3},
	"shotgun": {"name": "Pump shotgun", "kind": "gun", "damage": 9.0, "rate": 1.2, "range": 28.0, "spread": 6.5, "pellets": 8, "force": 40.0, "mag": 6, "reload": 2.4, "auto": false,
		"recoil": 0.45, "hold": "hold_rifle_low", "aim_hold": "hold_aim_rifle", "ammo": "ammo_shotgun", "price": 900, "sound": 0.65},
	"rifle": {"name": "Carbine rifle", "kind": "gun", "damage": 26.0, "rate": 7.0, "range": 120.0, "spread": 1.0, "force": 110.0, "mag": 30, "reload": 2.0, "auto": true,
		"recoil": 0.16, "hold": "hold_rifle_low", "aim_hold": "hold_aim_rifle", "ammo": "ammo_rifle", "price": 2600, "sound": 0.85},
}
const AMMO := {"ammo_pistol": 24, "ammo_smg": 60, "ammo_shotgun": 12, "ammo_rifle": 60}   ## rounds per box
const ORDER := ["fists", "bat", "pistol", "smg", "shotgun", "rifle"]


static func get_def(id: String) -> Dictionary:
	return WEAPONS.get(id, WEAPONS.fists)
