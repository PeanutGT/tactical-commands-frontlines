class_name Recovery
extends RefCounted
## 戰車救濟車: once a second each one standing still mends the worst damaged
## vehicle of its side nearby. That one must stand still too and have been
## left alone for a while; wrecks stay wrecks. Static rules only.

const CARD: StringName = &"recovery_vehicle"
## The card's 3 cells on the soldiers' range scale (SoldierRules).
const REACH_M: float = 60.0 * SoldierRules.CARD_RANGE_SCALE
## Card health a second for the whole card, shared by its vehicles.
const CARD_HP_PER_SEC: float = 20.0
const CALM_SEC: float = 5.0


static func update(sim: Simulation) -> void:
	var w: SoldierWorld = sim.soldier_world
	if w == null or sim.tick % Simulation.TICK_RATE != 0:
		return
	var broke: Array[bool] = [sim.is_broke(0), sim.is_broke(1)]
	for r: CombatVehicle in w.vehicles:
		if r.type.id != CARD or r.dead or r.moving or broke[r.side]:
			continue
		var v: CombatVehicle = patient(w, r)
		if v == null:
			continue
		var share: float = CARD_HP_PER_SEC / maxi(1, r.type.figures) * SoldierRules.CARD_DAMAGE_SCALE
		v.hp = minf(v.max_hp, v.hp + share * r.mods.mult(UnitMods.Stat.REPAIR_SPEED))
		r.repairing_until = w.tick + Simulation.TICK_RATE + 1


## Whom `r` works on now: the vehicle in reach with the least of its health
## left, null for none. It cannot mend itself, only its partner.
static func patient(w: SoldierWorld, r: CombatVehicle) -> CombatVehicle:
	var best: CombatVehicle = null
	var calm: int = roundi(CALM_SEC * SoldierRules.TICK_RATE)
	for v: CombatVehicle in w.vehicles:
		if v == r or v.side != r.side or v.dead or v.moving or v.hp >= v.max_hp or w.tick - v.hurt_tick < calm:
			continue
		if v.ground_pos().distance_to(r.ground_pos()) > REACH_M:
			continue
		if best == null or v.strength() < best.strength():
			best = v
	return best
