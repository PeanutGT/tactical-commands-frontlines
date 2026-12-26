class_name PendingOrders
extends RefCounted
## What the orders given while the clock stands still will do once it runs:
## the simulation only takes them on its next tick, so the view asks here
## what to draw and what is already spent. Reads only.


## Orders of `side` waiting for the next tick.
static func count(sim: Simulation, side: int) -> int:
	return sim.pending(side).size()


## Where each unit was told to go, in cells, in order: unit id -> the points
## (z 1 for an attack). A new order replaces the older ones, a queued one follows them.
static func routes(sim: Simulation, side: int) -> Dictionary[int, PackedVector3Array]:
	var out: Dictionary[int, PackedVector3Array] = {}
	for c: SimCommand in sim.pending(side):
		var at: Vector3 = Vector3.INF
		match c.kind:
			SimCommand.Kind.MOVE:
				at = Vector3(c.target.x + 0.5, c.target.y + 0.5, 1.0 if c.attack_move else 0.0)
				if c.line:
					at += Vector3(c.target2.x - c.target.x, c.target2.y - c.target.y, 0.0) * 0.5
			SimCommand.Kind.GARRISON, SimCommand.Kind.BUILD_OBJECT:
				at = Vector3(c.target.x + 0.5, c.target.y + 0.5, 0.0)
			SimCommand.Kind.ATTACK, SimCommand.Kind.LOAD:
				var t: GroupUnit = sim.any_unit(c.target_unit)
				if t == null:
					continue
				var p: Vector2 = Vector2(t.pos) / float(Simulation.SUBCELL) if t is SimUnit else sim.world_cells(t)
				at = Vector3(p.x, p.y, 1.0 if c.kind == SimCommand.Kind.ATTACK else 0.0)
			SimCommand.Kind.STOP, SimCommand.Kind.HOLD, SimCommand.Kind.RETREAT, SimCommand.Kind.BUILD, SimCommand.Kind.FIELD_JOB, SimCommand.Kind.RELEASE:
				for id: int in c.unit_ids:
					out.erase(id)
				continue
			_:
				continue
		for id: int in c.unit_ids:
			if not c.queued or not out.has(id):
				out[id] = PackedVector3Array()
			var way: PackedVector3Array = out[id]
			way.append(at)
			out[id] = way
	return out


## Units whose present way ends when the clock runs: a waiting order puts
## something else in its place.
static func replaced(sim: Simulation, side: int) -> Dictionary[int, bool]:
	var out: Dictionary[int, bool] = {}
	for c: SimCommand in sim.pending(side):
		if c.kind in Simulation.NEW_ORDERS and not c.queued:
			for id: int in c.unit_ids:
				out[id] = true
	return out


## Whether the card in hand slot `slot` is already on its way out.
static func slot_played(sim: Simulation, side: int, slot: int) -> bool:
	for c: SimCommand in sim.pending(side):
		if c.kind == SimCommand.Kind.DEPLOY and c.slot == slot:
			return true
	return false


## Supply the waiting cards and objects to build will take.
static func supply(sim: Simulation, side: int) -> float:
	var sum: float = 0.0
	for c: SimCommand in sim.pending(side):
		if c.kind == SimCommand.Kind.DEPLOY:
			sum += cost(sim, side, c.card)
		elif c.kind == SimCommand.Kind.BUILD_OBJECT:
			sum += FieldObject.cost(c.object_id)
	return sum


static func cost(sim: Simulation, side: int, card: StringName) -> float:
	return DeployOrder.cost(card, sim.armies[side]) if Card.is_deploy(card) else sim.support_cost(side, card)


## The last value a waiting `kind` order gives unit `id` (its `stance`), or `now`.
static func stance(sim: Simulation, side: int, kind: SimCommand.Kind, id: int, now: int) -> int:
	for c: SimCommand in sim.pending(side):
		if c.kind == kind and c.unit_ids.has(id):
			now = c.stance
	return now


## Groups' orders waiting for the next tick: group -> its last one.
static func group_orders(sim: Simulation, side: int) -> Dictionary[int, GroupOrder]:
	var out: Dictionary[int, GroupOrder] = {}
	for c: SimCommand in sim.pending(side):
		if c.kind == SimCommand.Kind.GROUP_ORDER:
			out[c.group] = GroupOrder.make(c.order as GroupOrder.Kind, c.target, sim.tick, c.path)
	return out


## The groups of `side` with units on the field or in training, or about to
## get some from a waiting order, lowest first.
static func groups_in_use(sim: Simulation, side: int) -> Array[int]:
	var out: Array[int] = []
	var a: Army = sim.armies[side]
	if a == null:
		return out
	var used: Dictionary[int, bool] = {}
	for u: GroupUnit in sim.group_units():
		if u.side == side and u.can_join_group():
			used[a.group(u.id)] = true
	for t: Training in sim.trainings:
		if t.side == side:
			used[t.group] = true
	for c: SimCommand in sim.pending(side):
		if c.kind == SimCommand.Kind.ASSIGN or (c.kind == SimCommand.Kind.DEPLOY and Card.is_deploy(c.card)):
			used[c.group] = true
	for g: int in a.group_count():
		if used.has(g):
			out.append(g)
	return out


## The first group nobody is in, for a new one; -1 when all are taken.
static func free_group(sim: Simulation, side: int) -> int:
	var used: Array[int] = groups_in_use(sim, side)
	for g: int in sim.armies[side].group_count() if sim.armies[side] != null else 0:
		if not used.has(g):
			return g
	return -1
