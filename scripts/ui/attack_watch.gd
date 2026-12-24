class_name AttackWatch
extends RefCounted
## Tells which of a side's units came under fire since the last look: card
## units by their attacked_tick, squads when their men's suppression or losses
## rise, vehicles when they lose health. Only seeing the enemy does not count.
## Reads the simulation, changes nothing.

## Suppression one man at full counts as in a squad's harm.
const HURT: float = 1000.0
## Rises smaller than this are not worth an alert.
const LEAST: float = 1.0

## Squad or vehicle id -> the harm seen last time.
var _seen: Dictionary[int, float] = {}


## Call once per simulated tick (or a few): the units hit since the last call.
func hit(sim: Simulation, side: int) -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	for u: SimUnit in sim.units:
		if u.side == side and u.attacked_tick == sim.tick:
			out.append(u)
	if sim.soldier_world == null:
		return out
	for sq: Squad in sim.squads_of(side):
		var harm: float = 0.0
		for s: Soldier in sq.soldiers:
			harm += HURT if not s.is_ok() else s.suppression
		_look(sq, harm, out)
	for v: CombatVehicle in sim.vehicles_of(side):
		_look(v, (v.max_hp - v.hp) * HURT, out)
	return out


func _look(e: GroupUnit, harm: float, out: Array[GroupUnit]) -> void:
	if harm > _seen.get(e.id, 0.0) + LEAST:
		out.append(e)
	_seen[e.id] = harm
