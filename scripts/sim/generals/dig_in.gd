class_name DigIn
extends RefCounted
## Trenches of the squads a general has on 防守 (Peanut, 2026-12-26): one in
## its place in the line with no enemy in sight (shells do not stop it) and
## no better cover there digs the ground under it, wide enough for its men,
## and goes on holding it. It stays under its general all the while; trenches cost nothing. Any other
## order for the group, or the player taking the squad over, ends the work.

## Cover that is as good as a trench or nearly: nobody digs there.
const ENOUGH_COVER: float = 0.5
## Trench each side of the squad's middle (metres): a line of nine men.
const HALF_M: float = 20.0
## Fewer cells than this that can be dug are not worth it.
const LEAST_CELLS: int = 2
## How far from its place a squad looks for ground it can dig (cells).
const SHIFT_CELLS: int = 2


## Once a second for every army.
static func update(sim: Simulation) -> void:
	var w: SoldierWorld = sim.soldier_world
	for a: Army in sim.armies:
		if a == null or w == null or not w.tactics[a.side]:
			continue
		for g: int in a.group_count():
			var order: GroupOrder = a.orders[g]
			for e: GroupUnit in sim.world_members(a.side, g):
				var sq: Squad = e as Squad
				if sq == null:
					continue
				if sq.digging_for != null and not _still(a, order, sq):
					sim.squad_works.cancel(sq.id)
				if sq.digging_for == null and order.kind == GroupOrder.Kind.DEFEND and _ready(sim, a, order, sq):
					_dig(sim, order, sq)


static func _still(a: Army, order: GroupOrder, sq: Squad) -> bool:
	return sq.digging_for == order and a.under_general(sq.id) and not a.falling_back.has(sq.id)


## In its place and with nothing else to do.
static func _ready(sim: Simulation, a: Army, order: GroupOrder, sq: Squad) -> bool:
	return sq.type.can_dig() and a.under_general(sq.id) and not a.falling_back.has(sq.id) and SquadLeader.idle(sq) \
		and sq.housed == null and not sq.in_contact and not sim.squad_works.busy(sq.id) \
		and order.dug_in.has(sq.id) and sq.anchor.distance_to(order.dug_in[sq.id][1]) <= SoldierRules.GROUP_ARRIVE_M


static func _dig(sim: Simulation, order: GroupOrder, sq: Squad) -> void:
	var map: GameMap = sim.map
	var place: Vector2 = order.dug_in[sq.id][1]
	var here: Vector2i = map.cell_of_m(place)
	# Not its own facing: it may still look the way it came.
	var forward: Vector2 = order.dug_in[sq.id][2]
	var threat: Vector2 = place + forward * Tactics.EXPECT_M
	if map.works_at(here) != Works.Type.TRENCH and sim.soldier_world.cover.cover_from(place, threat) >= ENOUGH_COVER:
		return
	var across: Vector2 = forward.orthogonal() * map.meters_to_cells(HALF_M)
	for off: Vector2i in Simulation.slot_offsets((2 * SHIFT_CELLS + 1) * (2 * SHIFT_CELLS + 1)):
		var at: Vector2i = here + off
		var mid: Vector2 = Vector2(at) + Vector2(0.5, 0.5)
		var line: Array[Vector2i] = FieldWorks.line(map, Vector2i((mid - across).floor()), Vector2i((mid + across).floor()))
		var dug: int = line.filter(func(c: Vector2i) -> bool: return map.works_at(c) == Works.Type.TRENCH).size()
		var todo: Array[Vector2i] = line.filter(func(c: Vector2i) -> bool: return FieldWorks.needs_work(map, c, Works.Type.TRENCH))
		if dug + todo.size() < LEAST_CELLS or (map.works_at(at) != Works.Type.TRENCH and not todo.has(at)):
			continue
		if not todo.is_empty():
			sim.squad_works.dig_in(sq, todo, order)
		# It holds the trench, not the ground beside it.
		order.dug_in[sq.id][1] = mid * map.config.meters_per_cell
		return
