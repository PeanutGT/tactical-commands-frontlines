class_name Training
extends RefCounted
## Troops a deploy order has paid for, on their way in (Peanut, 2026-12-25):
## the order names one of the side's capture points, the unit comes in next
## to it once its training time is over. A side that holds no point at all
## trains at its HQ. Enemies on the point stop the clock; if the point is
## lost, or the player calls the order off, the supply comes back in full.
## The free placing before the battle (BattleSetup) has nothing to do with it.
##
## One object is one unit being trained; the static functions are the rules.
## Simulation keeps the list and runs update() once a tick.

enum State { RUNNING, DONE, LOST, CANCELLED }

## Training time of each deploy order in seconds (starting values).
const SECONDS: Dictionary[StringName, float] = {
	&"deploy_light": 10.0,
	&"deploy_medium": 20.0,
	&"deploy_heavy": 30.0,
}
## Units one point (or the HQ) can train at the same time (starting value).
const MAX_PER_PLACE: int = 3
## New units come in this close to the centre of their point, or of the HQ,
## whose own buildings take up more room (starting values).
const POINT_REACH_M: float = 120.0
const HQ_REACH_M: float = 200.0
## They keep this far from units already standing there, if there is room.
const ELBOW_ROOM_M: float = 30.0

## `place` is an index into GameMap.pois, or one of these.
const HQ: int = -2
const NOWHERE: int = -1

const NO_CELL: Vector2i = Vector2i(-1, -1)

var id: int = 0
var side: int = 0
## The deploy order (Card.DEPLOY id) and the unit type it brings.
var card: StringName = &""
var unit_type: StringName = &""
## Group it will join, Army.IDLE for none.
var group: int = Army.IDLE
var place: int = NOWHERE
## Where the player wants it, near the place.
var cell: Vector2i = NO_CELL
## Supply paid, and the weight kept free for it.
var paid: int = 0
var weight: int = 0
var ticks: int = 0
var ticks_left: int = 0
## Enemies stand on the point now.
var paused: bool = false
var state: State = State.RUNNING

static var _offsets: Dictionary[int, Array] = {}


## 0..1 of the training done.
func share() -> float:
	return 1.0 - float(ticks_left) / float(maxi(1, ticks))


func seconds_left() -> int:
	return ceili(float(ticks_left) / Simulation.TICK_RATE)


func hash_parts() -> Array:
	return [id, side, card, unit_type, group, place, cell, paid, weight, ticks_left]


# --- Rules --------------------------------------------------------------------

static func seconds(order: StringName) -> float:
	return SECONDS.get(order, 0.0)


## Where `side` may train now: the points it holds, else its HQ.
static func places(sim: Simulation, side: int) -> Array[int]:
	var out: Array[int] = []
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] == side:
			out.append(i)
	if out.is_empty():
		out.append(HQ)
	return out


## Middle of a place, in cells.
static func centre(sim: Simulation, side: int, p: int) -> Vector2:
	if p >= 0:
		return sim.map.pois[p].center
	return Vector2(sim.hq[side].pos) / Simulation.SUBCELL if sim.hq[side] != null else sim.home_centre(side)


## How far from its centre units come in, in cells.
static func reach_cells(sim: Simulation, p: int) -> float:
	return sim.map.meters_to_cells(POINT_REACH_M if p >= 0 else HQ_REACH_M)


## The place `cell` belongs to, the nearest one within reach; NOWHERE for none.
static func place_at(sim: Simulation, side: int, at: Vector2i) -> int:
	var best: int = NOWHERE
	var best_d: float = INF
	for p: int in places(sim, side):
		var d: float = centre(sim, side, p).distance_to(Vector2(at) + Vector2(0.5, 0.5))
		if d <= reach_cells(sim, p) and d < best_d:
			best = p
			best_d = d
	return best


## Units of `side` in training at place `p`.
static func count_at(sim: Simulation, side: int, p: int) -> int:
	var n: int = 0
	for t: Training in sim.trainings:
		if t.side == side and t.place == p:
			n += 1
	return n


## Weight `side` has in training: all of it, or only what will join group `g`.
static func weight_of(sim: Simulation, side: int, g: int = Army.IDLE) -> int:
	var w: int = 0
	for t: Training in sim.trainings:
		if t.side == side and (g == Army.IDLE or t.group == g):
			w += t.weight
	return w


## Units in training that will join group `g`.
static func count_for(sim: Simulation, side: int, g: int) -> int:
	var n: int = 0
	for t: Training in sim.trainings:
		if t.side == side and t.group == g:
			n += 1
	return n


## The ground nearest `want` a new unit can stand on, within reach of place
## `p`; one clear of `others` (cells) if there is any. NO_CELL when nothing
## there is passable.
static func muster_cell(sim: Simulation, side: int, p: int, want: Vector2i, vehicle: bool,
		others: Array[Vector2] = []) -> Vector2i:
	var mid: Vector2 = centre(sim, side, p)
	var reach: float = reach_cells(sim, p)
	var apart: float = sim.map.meters_to_cells(ELBOW_ROOM_M)
	var crowded: Vector2i = NO_CELL
	for off: Vector2i in _around(ceili(reach) * 2):
		var c: Vector2i = want + off
		var at: Vector2 = Vector2(c) + Vector2(0.5, 0.5)
		if at.distance_to(mid) > reach or not sim.map.in_bounds(c) or not Movement.passable(sim.map, c, vehicle):
			continue
		if not others.any(func(o: Vector2) -> bool: return o.distance_to(at) < apart):
			return c
		if crowded == NO_CELL:
			crowded = c
	return crowded


## Offsets within `r` cells, nearest first.
static func _around(r: int) -> Array[Vector2i]:
	if not _offsets.has(r):
		var list: Array[Vector2i] = Simulation.slot_offsets(4 * r * r)
		_offsets[r] = list.filter(func(o: Vector2i) -> bool: return o.length_squared() <= r * r)
	return _offsets[r]


## Whether an order can start at `cell`: OK, BAD_PLACE or POINT_FULL.
static func check_place(sim: Simulation, side: int, at: Vector2i, vehicle: bool) -> Simulation.Deploy:
	var p: int = place_at(sim, side, at)
	if p == NOWHERE or muster_cell(sim, side, p, at, vehicle) == NO_CELL:
		return Simulation.Deploy.BAD_PLACE
	return Simulation.Deploy.POINT_FULL if count_at(sim, side, p) >= MAX_PER_PLACE else Simulation.Deploy.OK


## Starts training for deploy command `cmd`, already checked and paid for.
static func start(sim: Simulation, cmd: SimCommand, g: int, cost: int, w: int) -> Training:
	var t: Training = Training.new()
	sim.last_training_id += 1
	t.id = sim.last_training_id
	t.side = cmd.side
	t.card = cmd.card
	t.unit_type = cmd.unit_type
	t.group = g
	t.place = place_at(sim, cmd.side, cmd.target)
	t.cell = cmd.target
	t.paid = cost
	t.weight = w
	t.ticks = maxi(1, roundi(seconds(cmd.card) * Simulation.TICK_RATE))
	t.ticks_left = t.ticks
	sim.trainings.append(t)
	return t


## The player calls training `training_id` off.
static func cancel(sim: Simulation, side: int, training_id: int) -> void:
	for t: Training in sim.trainings:
		if t.id == training_id and t.side == side:
			_call_off(sim, t, State.CANCELLED)
			sim.trainings.erase(t)
			return


## One tick for every unit in training.
static func update(sim: Simulation) -> void:
	if sim.trainings.is_empty():
		return
	var still: Array[Training] = []
	for t: Training in sim.trainings:
		if t.place >= 0 and sim.poi_owner[t.place] != t.side:
			_call_off(sim, t, State.LOST)
			continue
		t.paused = t.place >= 0 and sim.points.under_attack(t.place, t.side)
		if not t.paused:
			t.ticks_left -= 1
		if t.ticks_left > 0 or not _come_in(sim, t):
			t.ticks_left = maxi(1, t.ticks_left)
			still.append(t)
	sim.trainings = still


## Puts the trained unit on the field; false when there is no ground for it.
static func _come_in(sim: Simulation, t: Training) -> bool:
	var others: Array[Vector2] = []
	for u: GroupUnit in sim.group_units():
		if u.side == t.side and u.is_alive():
			others.append(sim.world_cells(u) if not (u is SimUnit) else Vector2((u as SimUnit).pos) / Simulation.SUBCELL)
	var at: Vector2i = muster_cell(sim, t.side, t.place, t.cell, UnitType.of(t.unit_type).vehicle, others)
	if at == NO_CELL:
		return false
	t.state = State.DONE
	sim.stats[t.side].note_deployed(t.unit_type)
	sim.field_card(t.unit_type, t.side, at, t.group)
	return true


static func _call_off(sim: Simulation, t: Training, why: State) -> void:
	t.state = why
	sim.sides[t.side].gain(t.paid, sim.map.config.supply_cap)
	sim.stats[t.side].supply_spent -= t.paid
