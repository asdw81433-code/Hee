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
	"knife": {"name": "Combat knife", "kind": "melee", "damage": 30.0, "rate": 2.2, "range": 1.5, "force": 55.0, "hold": "none", "aim_hold": "none", "price": 60, "cut": true},
	"revolver": {"name": ".44 Revolver", "kind": "gun", "damage": 42.0, "rate": 1.6, "range": 80.0, "spread": 0.8, "force": 150.0, "mag": 6, "reload": 2.2, "auto": false,
		"recoil": 0.42, "hold": "hold_gun_low", "aim_hold": "hold_aim_pistol", "ammo": "ammo_revolver", "price": 650, "sound": 0.75},
	"sniper": {"name": "Marksman rifle", "kind": "gun", "damage": 95.0, "rate": 0.8, "range": 280.0, "spread": 0.12, "force": 240.0, "mag": 5, "reload": 2.8, "auto": false,
		"recoil": 0.6, "hold": "hold_rifle_low", "aim_hold": "hold_aim_rifle", "ammo": "ammo_sniper", "price": 4200, "sound": 0.55, "zoom": 2.4},
	"grenade": {"name": "Grenade", "kind": "throw", "damage": 120.0, "rate": 0.9, "range": 30.0, "force": 0.0, "hold": "none", "aim_hold": "none", "price": 150, "pack": 3, "fuse": 2.6, "radius": 8.0},
	"molotov": {"name": "Molotov cocktail", "kind": "throw", "damage": 6.0, "rate": 0.9, "range": 25.0, "force": 0.0, "hold": "none", "aim_hold": "none", "price": 80, "pack": 3, "radius": 4.5},
	"rpg": {"name": "RPG launcher", "kind": "launcher", "damage": 160.0, "rate": 0.5, "range": 300.0, "spread": 0.3, "force": 0.0, "mag": 1, "reload": 3.0, "auto": false,
		"recoil": 0.7, "hold": "hold_rifle_low", "aim_hold": "hold_aim_rifle", "ammo": "ammo_rocket", "price": 9500, "sound": 0.5, "radius": 9.0},
}
const AMMO := {"ammo_pistol": 24, "ammo_smg": 60, "ammo_shotgun": 12, "ammo_rifle": 60, "ammo_revolver": 18, "ammo_sniper": 10, "ammo_rocket": 2}   ## rounds per box
const ORDER := ["fists", "knife", "bat", "pistol", "revolver", "smg", "shotgun", "rifle", "sniper", "grenade", "molotov", "rpg"]


static func get_def(id: String) -> Dictionary:
	return WEAPONS.get(id, WEAPONS.fists)
