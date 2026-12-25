class_name EngineSounds
extends RefCounted
## What the vehicles sound like: an engine running on tracks or on wheels, or
## ticking over. Reads the simulation only; Sfx.play_engines keeps the loudest
## going.

const IDS: Array[StringName] = [&"tank_drive", &"truck_drive", &"engine_idle"]
const WHEELED: Array[StringName] = [&"scout_car", &"apc", &"mrl", &"supply_truck"]
## The weight at which a vehicle sounds its lightest and its heaviest.
const LIGHT: float = 3.0
const HEAVY: float = 11.0


static func has_engine(type: UnitType) -> bool:
	return type.kind == UnitType.Kind.ARMOR and type.vehicle and not type.structure and not type.is_object()


## The sound of vehicle `id`. Its voice is its id, so that each keeps its own.
static func cue(id: int, type: UnitType, at_m: Vector2, side: int, moving: bool) -> BattleSounds.Cue:
	var heavy: float = clampf(inverse_lerp(LIGHT, HEAVY, type.weight), 0.0, 1.0)
	var own: float = 1.0 + 0.03 * ((id * 7) % 5 - 2) / 2.0
	var sound: StringName = &"engine_idle"
	if moving:
		sound = &"truck_drive" if WHEELED.has(type.id) else &"tank_drive"
	var c: BattleSounds.Cue = BattleSounds.Cue.new(sound, Vector3(at_m.x, at_m.y, 0.0), side, lerpf(-4.0, 0.0, heavy), lerpf(1.15, 0.88, heavy) * own)
	c.voice = id
	return c


## Every running engine `viewer` knows of.
static func running(sim: Simulation, viewer: int) -> Array[BattleSounds.Cue]:
	var out: Array[BattleSounds.Cue] = []
	if sim.soldier_world != null:
		for v: CombatVehicle in sim.soldier_world.vehicles:
			if not v.dead and has_engine(v.type) and Viewer.sees_id(sim.vision, viewer, v.id, v.side):
				out.append(cue(v.id, v.type, v.ground_pos(), v.side, v.under_way()))
	for u: SimUnit in sim.units:
		if u.is_alive() and u.on_map() and has_engine(u.type) and Viewer.sees(sim.vision, viewer, u):
			var at_m: Vector2 = Vector2(u.pos) / float(Simulation.SUBCELL) * sim.map.config.meters_per_cell
			out.append(cue(u.id, u.type, at_m, u.side, u.is_moving()))
	return out
