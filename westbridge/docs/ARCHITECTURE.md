# Westbridge — Architecture & Roadmap

## 1. Module map

```
                       ┌──────────────── Autoloads ────────────────┐
                       │ EventBus  GameTime  Settings  SaveSystem  Game │
                       └───────▲──────────▲─────────▲────────▲──────┘
            signals (decoupled)│          │ time    │ config │ save sections ("savable" group)
┌──────────────┐  ┌────────────┴──┐  ┌────┴─────────┐  ┌───┴──────────┐  ┌───────────────┐
│ World        │  │ Player        │  │ NPC          │  │ UI           │  │ Character     │
│ CityBuilder  │  │ PlayerCtrl ◄──┼──┤ NPCManager   │  │ HUD/Touch    │  │ Appearance    │
│ CityBlocks   │  │ Camera        │  │ NPCBrain (AI)│  │ Pause/Settings│ │ MeshFactory   │
│ PedGraph     │  │ Interactor    │  │ NPCBody      │  │ Creator      │  │ CharacterModel│
│ Places       │  └──────┬────────┘  │ Reactions    │  │ NPCDialog    │  │ FaceRig       │
│ Environment  │         │extends    │ Data/Memory/ │  └──────────────┘  └──────┬────────┘
└──────────────┘  ┌──────▼───────────┴─Emotion/Pers.┤                           │ builds
                  │ HumanoidBody (CharacterBody3D) ◄┘  movement, step-up, landing│
                  │   ├─ CharacterModel ── Skeleton3D ─┬─ skinned mesh (1 draw)  ◄┘
                  │   │                                ├─ CharacterAnimator (AnimationTree)
                  │   │                                ├─ ProceduralRig  (SkeletonModifier3D)
                  │   │                                ├─ FaceRig        (SkeletonModifier3D)
                  │   │                                └─ RagdollRig     (PhysicalBoneSimulator3D, lazy)
                  │   └─ HumanoidPhysics: BalanceController(PID) · impacts · partial/full ragdoll · recovery
                  └────────────────────────────────────────────────────────────────────────┘
```

* **Every human** (player and NPCs) is a `HumanoidBody`. Controllers only set intent
  (`move_dir`, `desired_speed`, `wants_jump`, `crouching`); the body handles physics,
  animation and reactions. This guarantees NPCs and the player use the same systems.
* Systems talk through **EventBus** signals (`world_event`, `character_impacted`,
  `money_changed`, `npc_action_changed`, ...) — new modules (police, phone, news) subscribe
  without touching existing code.
* **Save system**: any node in group `savable` implements `save_key()`, `save_state()`,
  `load_state()`. Current sections: `time`, `game` (profile/wallet), `player`, `environment`, `npcs`.

## 2. Character pipeline

1. **Modelling happens in Blender.** `tools/blender/build_characters.py` builds the base mesh
   (Skin modifier + Subdivision), head (deformed quad sphere), metaball hair/beards, garments
   fitted from the body surface (copied faces pushed along normals, so they share the body's
   shape keys and weights), shoes, hats, glasses and accessories, all rigged to one armature
   with the game's bone names. It also builds a LOD1 set (`*_LOD1`: hand-decimated body,
   low-poly head, decimated props) and writes a garment-coverage bitmask into the body's
   `CoverMask` colour attribute. Output: `assets/characters/westbridge_characters.glb`
   (+ the editable `.blend` and preview renders).
2. `CharacterAssetLibrary` loads the glb once and caches every part in skeleton space
   (vertices, normals, bone names + weights, blend-shape deltas, cover mask).
   `CharacterAssetBuilder` turns a `CharacterAppearance` into a part list, bakes the body/head
   shape keys (Female/Heavy/Thin/Muscular, HeadWide/HeadLong/JawWide/JawNarrow), applies face
   tweaks (eye size/spacing, nose, brows, mouth), drops body triangles under worn clothes,
   and merges everything into ONE vertex-coloured skinned surface → one draw call.
   `build_skeleton()` places identity-rotation rests at the asset joints (identical to
   `HumanoidDef`), so animation clips, FaceRig, ProceduralRig and ragdolls are unchanged.
   Fallback: if the asset is missing or `Settings.character_assets` is off, `HumanoidDef` +
   `CharacterMeshFactory` build the old procedural character.
3. Modifier order on the skeleton each frame:
   `AnimationTree` → `ProceduralRig` (springs, lean, balance tilt, look-at, foot IK) →
   `FaceRig` (lids, brows, mouth, eyes) → `PhysicalBoneSimulator3D` (only while a ragdoll is active).
4. `AnimLibraryBuilder` bakes 54 clips from pose dictionaries (Euler degrees per bone). The
   locomotion clips are all 1.0 s and phase aligned so the BlendSpace can blend walk↔run
   without foot sliding; playback speed follows the stride frequency of the current speed.

## 3. Physics reaction flow

```
ImpactData(pos, dir, impulse, source, mass/velocity)
   └─ HumanoidPhysics.receive_impact
        ├─ body part (head/torso/arm_l/arm_r/legs) + blocking
        ├─ Δv = impulse / mass × height factor × (speed, fear)
        ├─ BalanceController.add_velocity / stun / leg sweep
        ├─ ProceduralRig.apply_hit (spring torques around bones near the hit)
        ├─ upper-body flinch clip (hit_front/back/left/right/head)
        └─ partial ragdoll (arm / head chain) for solid limb hits, or full ragdoll for huge ones
BalanceController.step (every physics tick)
   PID control limited by capacity(strength, skill, fatigue, injury, stun, friction)
   → STABLE / RECOVERING / STEP (body moves the feet) / FALL (capture point or drift too large)
RAGDOLL → settle → find free spot → face up/down → align body → blend influence 1→0 while
the get-up clip plays → NORMAL
```

## 4. NPC simulation & LOD

| Tier | Distance | What runs |
|---|---|---|
| 0 | < 20 m | pooled NPCBody, full mesh, face, foot IK, look-at, physics, AI tick ~0.3 s |
| 1 | 20–105 m | pooled NPCBody, light mesh, no face/IK, AI tick ~1 s |
| 2 | far / indoors | no body: position moves along PedGraph paths (×6 speed for buses/bikes), AI tick ~2 s |

* AI is **round-robin**: only a few NPCs are ticked per frame; time since the last tick is
  passed in, so the result does not depend on frame rate.
* After a time skip (sleeping) `NPCManager.fast_forward` replays the population in 15-minute steps.
* Event perception is local: only embodied NPCs within the radius **and with line of sight**
  react and form memories; others never learn about it (gossip/news arrive in Phase 3/7).

### Utility AI considerations
needs (hunger/energy/social/fun/hygiene) · 18 personality traits · emotions · time of day ·
weekday · weather · money · home food stock · job shift · day plan (meetups, sick days,
oversleeping) · distance/opening hours/price of places · inertia for the current action.
`NPCData.last_score_table` keeps the top scores so the in-game inspector shows *why*.

## 5. City (Priority 1: 10 districts + streaming)

* `CityMap` = the 17x12 grid of 58 m cells (`cell_type`, `cell_kind`, `cell_district`),
  road kinds on every grid edge (`vedge`/`hedge`: street, dirt, bridge, highway crossing),
  street names and an analytic terrain `height_at` (hills, river valley, lake, coast, flat
  harbour quays) + `road_height_at` (level bridges).
* `CityBuilder` builds in **two passes**. The *data pass* runs every cell generator with
  `GeoBatch.enabled = false` (same code, same per-cell seed) to create places, jobs, the
  pedestrian network, lamp positions and the skyline HLOD. The *visual pass* (`load_cell`)
  replays one cell with geometry enabled and isolates all data side effects (swapped
  `PedGraph`, restored rings/spots, seats re-bound by position). `update_streaming` loads
  cells within `view_distance + 70 m` nearest-first under a ~6 ms budget, unloads beyond
  `+160 m`; cells within 70 m load immediately (teleports, fast movement).
  `stats.mismatch` counts any cell whose visual pass diverges (tested to stay 0).
* `CityBlocks` = the original town generators (unchanged output). `DistrictBlocks`
  extends it for every other cell; on sloped cells `X()/W()` follow the terrain and
  buildings get stone foundations (`pad`). `RoadBuilder` builds each cell's own edges,
  intersections, bridges and the Route 9 section, plus a far-LOD road mesh.
* Network: block rings + crosswalks between neighbouring blocks; intersection nodes chained
  along dirt roads, bridges, highway crossings and edge-of-town streets and tied to block
  corners; unused intersections are pruned; remote places link to the nearest node.
  One connected component (tested).
* Always loaded: far ground + far roads (1 mesh), skyline, water, outer landscape,
  forest MultiMesh chunks (near/far), backdrop mountains, world bounds.
* Only 8 street lights + 3 interior lights are real OmniLights following the camera.
* `MapScreen` draws the grid, roads, districts, places, player and waypoint.

## 6. Economy (Priority 2: jobs, money, shopping)

```
ItemDB (static data)          Economy (Node, savable "economy")              UI
  ITEMS ~50 items               inventory {id: count}, bank, debt              ServicePoint (Interactable at each
  BY_TYPE: what each            job {place, title, wage, start, end,             place's door; spawned in
    place type sells              rank, shifts, good, misses, mode...}           CityBuilder.load_cell)
  BUYS: buy-back lists          experience, history, rent_due_min                  -> GameWorld.open_place_menu
  PRICE_MULT by price level     buy / sell / use_item / deposit / withdraw     PlaceMenu: Shop/Sell/Work/Bank/Room/Bag
                                apply / quit / shift_state / start_shift       WorkMinigame (orders/timing/typing)
                                finish_shift (pay, time skip, promotion)         -> done(perf, tips)
                                _on_hour/_on_day: missed shifts, interest,       -> fade_sleep -> finish_shift
                                  rent, debt                                   InventoryUI (BAG / I)
                                delivery shifts: 3 targets, waypoint,          NPCDialog "Give item"
                                  arrival check in _process, deadline
```

- Job openings are counted against the NPCs who actually hold that job (`NPCData.job`), so a full workplace has no opening for the player.
- `required_experience(wage) = clamp((wage-17)/2, 0, 12)` shifts.
- Shift window: 45 min before → 1.5 h after the start. Lateness is deducted from paid hours. A day the player was hired after the shift began is never counted as missed.
- Pay: `wage × 1.2^rank × hours × (0.6 + 0.6 × performance) + tips`. A good shift (perf ≥ 0.65, < 30 min late) counts toward promotion (every 5) and clears a warning every 3. 3 missed shifts gets the player fired.
- Courier jobs exist at Central Station, Harbor Logistics and the Post Office. Their deadline is the route length / 3 m per game minute + 45 min.
- The old quick-buy counters at a door (`SimpleInteractable` coffee/food) are disabled when a ServicePoint takes that spot. The menu's "Have now" button does the same thing. Counters inside interiors stay as they were.

## 7. Vehicles, traffic, injuries, police (Priorities 3-4)

```
VehicleDB ── VehicleMesh.build(id) ──> parts {body VMesh, glass[], bumpers[], wheels, seat, exit, shapes, spinners}
                                         │
Car (VehicleBody3D) ─┐                   ▼
Boat (RigidBody3D) ──┼── VehicleCore: deformable body (VMesh.dent), glass ok/cracked/broken (+shards),
Aircraft (RigidBody) ┘                lights, bumpers -> loose RigidBody, smoke -> fire -> explode(), engine audio
     controls{} <- PlayerController._drive (input)  |  TrafficDriver (lane pursuit)  |  PoliceDriver (A* + chase)
VehicleManager: kerb / service / marina / airfield spots, distance streaming, save "vehicles"
Traffic: lane graph from CityMap.vedge/hedge + Route 9, AStar3D routes, light phases, spawn/despawn ring
Injuries (child of every HumanoidBody): parts{}, bleeding, unconscious; fed by receive_impact / _on_landed
BloodFX: burst particles, ground splats (pooled quads), pools; Settings "blood"
Wanted: crimes from world_event / police_report -> stars; dispatches cruisers (PoliceDriver), officers (PoliceOfficer), heli
```

- VehicleBody3D drives along +Z while every model faces -Z: `engine_force` is negated (steering is not).
- Crashes are detected from the velocity change between physics frames (`_detect_crash`), with a grace period after spawning / scripted launches (`reset_motion_tracking`). The dent point is the body-box surface in the direction of the deceleration.
- People are CharacterBody3D, so cars can't push them physically. Each car has an Area3D sensor, and only a car moving *into* someone (closing speed above 1.5 m/s) produces an impact. That impact goes through `ImpactData.from_object` (ragdoll, injuries, blood).
- The driver's model is re-parented into the vehicle (seat transform), so it is never a frame behind when physics interpolation is on.

## 8. Update 0.5 (first person, combat, navigation, missions)

- **First person**: `ThirdPersonCamera.first_person` places the camera at the Head bone. In a vehicle the camera works in the vehicle's basis with free look; while ragdolled it uses the PhysicalBone head. `HeadHider` (a SkeletonModifier3D) scales the Head bone to 1% at pose level only (the mesh is untouched). `trauma` drives the camera shake, and a screen-texture shader adds blur and desaturation at low health.
- **Combat**: `Arsenal` (on the player) owns the weapons and ammo. A shot is a hitscan from the camera to find the aim point, then a second ray from the muzzle to that point (with spread and pellets). Hits on people go through `ImpactData(BULLET)`, which feeds the injuries (bleeding) and ragdoll. Hits on vehicles call `bullet_at` (glass or a small dent, engine damage). Every shot raises a `gunfire` world event, which drives NPC panic, police reports and the wanted level.
- **Navigation**: `Minimap` draws `Traffic.edges` heading-up. The GPS line is `Traffic.route()` (AStar3D) from the player to the waypoint, refreshed every 1.2 s.
- **Missions**: `MissionManager` runs async step scripts (`_m_<id>`) on top of `_until(cond, bad, timeout)`. That helper fails the mission when you black out, get arrested, a mission vehicle is wrecked, the timer runs out or the mission is cancelled. `MissionMarker` triggers on entering (after having been outside), and optionally only in a vehicle or once stopped. `RouteDriver` drives the race rivals, fleeing cars and chasing police cars. Side jobs (taxi, vigilante) reuse the same helpers.
- **Radio**: each station renders 8 bars of PCM in a WorkerThreadPool task the first time you tune in (`Radio.render`), then loops.

## 9. Update 0.6 (island, interiors, street life, explosives)

- **Island map**: `CityMap` is now a 23x20 grid (`GI -9..13`, `GJ -12..7`) and every cell outside the land mask is `sea`. `height_at` blends the old hills (which end in the Calder Cliffs) with a coastline built from distance fields: "soft" shores (`_rect_d` to beach rectangles, sand slope) and "hard" quay walls (the harbour and Ardent Island). `water_level_at` returns the Grand Park pond, the river between the Calder Dam (`RIVER_NORTH`) and the coastal bridge (`RIVER_SOUTH`), or the sea, and -100 on dry land. `WorldTerrain.water()` is a sea plane cut around the river strip, plus the river and pond meshes. The world shader adds wave normals and a fresnel sky tint to water.
- **Generators**: `IslandBlocks` (extends `DistrictBlocks`) adds Ardent Island's block types and Grand Park's `gp_*` open cells. The dispatch goes through `_build_type` / `_build_open_type`, which fall back to the parent class. `_unit()` builds an **enterable** ground floor: a hollow shell, glass fronts, a `Door`, `_furnish()` by style (shop, store, cafe, restaurant, bar, office, lobby, hall, gallery, barber, laundry) with seats and work/browse spots, interior lights, `add_place(enterable)` and `add_interior`. `_bands()` / `_upper()` add cheap upper floors (one glass band per floor; the shader draws the panes). The skyline HLOD is split into 2x2-cell chunks so `visibility_range_begin` works per area.
- **No popping**: `Game.in_view(pos)` tests the camera frustum. `NPCManager._update_lod` never releases a body that is on screen (soft cap `max_bodies + 8`) and never assigns a new body on screen within 32 m. `Traffic` only despawns cars that are off screen.
- **Street life**: `Talk` holds every Thai line (with ครับ/ค่ะ and ผม/ฉัน by gender). `HumanoidBody.say()` shows a fixed-size `Label3D` bubble. `StreetPerson` is a driver who stepped out: after a crash, `TrafficDriver._start_incident()` puts both drivers out (`get_out`) and they argue, maybe fight, then walk back and `resume()`. A carjacked driver runs or fights, and a rider thrown off a bike walks back to the bike.
- **Police**: officers only home in on the player when the force can see them (`Wanted.seen_now` / line of sight); otherwise they search random points around `last_seen`. At 3+ stars `Wanted._roadblock()` parks two cruisers across a road 90-180 m ahead of a fleeing car, with officers behind them.
- **Explosives**: `Projectile` (RigidBody3D) is a grenade (bounces, fuse), molotov (shatters into `Explosives.fire_pool`) or rocket (straight, smoke trail). `Explosives.explode()` adds a fireball, light, shock-wave sphere, scorch mark and sound; EXPLOSION impacts throw people into ragdoll, and vehicles take dents, broken glass, fire and chain explosions; the camera shakes.
- **Carry**: `Carry` (child of the player, itself an interactable) finds downed humanoids. Carrying drives the ragdoll's hips and upper chest toward shoulder anchors with velocities, so the body stays physical and swings as you walk.
- **Clothing prints**: `shaders/character.gdshader` replaces the shared material. Clothing is recognised by its exact vertex colour (uniforms `top_col` / `jacket_col` / `pants_col`) and 19 patterns are drawn in model space, so the mesh is untouched. `CharacterAppearance._randomize_prints()` picks prints and dyed hair from its own RNG.

## 10. Roadmap (next phases)

| Phase | Content | Status |
|---|---|---|
| 1 | Project, player, camera, small city, interaction, mobile UI | ✅ |
| 2 | NPCs, personality, utility AI, routines, LOD simulation | ✅ |
| Physics/Anim | Hybrid animation, balance PID, impacts, partial/full ragdoll, recovery, foot IK, lab | ✅ |
| 3 | Deeper memory use, gossip/rumours, social groups (leader, meeting place, rules), jealousy, forgiveness, emotional contagion, more reactions | next |
| 4 / P2 | Jobs with gameplay (orders/timing/typing minigames, courier runs), economy, shops, sell-back, inventory, bank, rent, gifts | ✅ |
| 5 / P3 | Drivable cars (11), boats (3), plane + helicopter, glass + deformable damage, traffic AI with lights, accidents, carjacking | ✅ |
| 6 | Housing market, furniture placement (buy/place/move/rotate/sell) | |
| 7 | Phone UI: contacts, messages, map, social feed, bank, jobs, calendar, camera | |
| 8 / P4 | Police: wanted levels, witness reports, cruisers, officers on foot, helicopter, arrests, escape; injuries + blood | ✅ |
| P1 | 10 districts, 104 blocks, terrain, Route 9, bridges, two-pass generation + streaming, map | ✅ |
| 0.6 | Island map + Ardent Island (19 districts, 161 blocks), 70 interiors, Thai speech, crash arguments, police search/roadblocks, explosives, carry, prints | ✅ |
| 9 | Activities, collectibles, NPC Creator | |
| 10 | Optimization on real devices, Android build, bug fixing | |
