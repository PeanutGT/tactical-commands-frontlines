class_name AiHospital
extends RefCounted
## Sends the AI's hurt squads to a field hospital of its own near them
## (FieldObject 野戰醫院) and back to their general once their men are well.
## Through commands only, as a player would.

const EVERY_TICKS: int = 5 * Simulation.TICK_RATE
## A squad goes when its men on their feet have this share of their health
## left, and comes back at WELL.
const HURT: float = 0.6
const WELL: float = 0.95
## No further than this (cells), this many at a time, for this long at most.
const REACH_CELLS: float = 40.0
const BEDS: int = 2
const STAY_SEC: float = 120.0

var ai: AiPlayer
## Squad id -> [hospital id, tick sent].
var sent: Dictionary[int, Array] = {}


func _init(p_ai: AiPlayer) -> void:
	ai = p_ai


## Once a second. Adds the squads being treated to `reserved`, which the
## AI's other orders leave alone, and takes nobody already in it.
func update(reserved: Dictionary[int, bool]) -> void:
	var a: Army = ai.sim.armies[ai.side]
	if a == null or ai.sim.soldier_world == null:
		return
	var done: PackedInt32Array = PackedInt32Array()
	for id: int in sent.keys():
		var sq: Squad = ai.sim.squad(id)
		var h: SimUnit = ai.sim.unit(sent[id][0])
		if sq == null or sq.is_wiped_out():
			sent.erase(id)
		elif h == null or not h.is_alive() or sq.in_contact or health(sq) >= WELL \
				or ai.sim.tick - int(sent[id][1]) > roundi(STAY_SEC * Simulation.TICK_RATE):
			sent.erase(id)
			done.append(id)
	if not done.is_empty():
		ai.send(SimCommand.release(ai.side, done))
	if ai.sim.tick % EVERY_TICKS == 0:
		for h: SimUnit in ObjectWorks.built(ai.sim, ai.side, &"obj_hospital"):
			_admit(a, h, reserved)
	for id: int in sent:
		reserved[id] = true


## Average health of the men on their feet (0..1).
static func health(sq: Squad) -> float:
	var sum: float = 0.0
	var n: int = 0
	for s: Soldier in sq.soldiers:
		if s.is_ok():
			sum += s.hp / SoldierRules.SOLDIER_HP
			n += 1
	return sum / n if n > 0 else 1.0


static func hurt(sq: Squad) -> bool:
	return not sq.is_wiped_out() and health(sq) <= HURT


func _admit(a: Army, h: SimUnit, reserved: Dictionary[int, bool]) -> void:
	var at: Vector2 = AiPlayer.cells_of(h)
	if sent.values().filter(func(s: Array) -> bool: return s[0] == h.id).size() >= BEDS or ai.commander.foe_at(at, AiObjects.SAFE_CELLS) > 0.0:
		return
	var best: Squad = null
	var best_d: float = REACH_CELLS
	for sq: Squad in ai.sim.squads_of(ai.side):
		var d: float = ai.sim.world_cells(sq).distance_to(at)
		if d <= best_d and hurt(sq) and sq.riding == null and not sq.in_contact and not reserved.has(sq.id) and not sent.has(sq.id) \
				and a.under_general(sq.id):
			best = sq
			best_d = d
	if best != null:
		sent[best.id] = [h.id, ai.sim.tick]
		ai.order_move_any(best, h.cell() + Vector2i(signi(roundi(ai.sim.home_centre(ai.side).x - at.x)), 1))
