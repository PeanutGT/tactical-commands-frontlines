class_name WorldOrders
extends RefCounted
## The player's longer orders to squads and vehicles (what SimUnit keeps in
## attack_move, waypoints, arrow_group and retreating): attack-moves, which
## stop while there is something to shoot, moves queued with Shift, attack
## arrows at the slowest one's pace, and retreats, which leave the field in
## the spawn zone for half the card's cost. State lives here, keyed by id,
## so the soldier world only knows single moves. A plain move needs none.

## How often an attack-moving one looks for something to shoot, and how long
## it waits after the last of it before going on.
const LOOK_TICKS: int = 5
const RESUME_TICKS: int = 2 * Simulation.TICK_RATE

class Job:
	## Where the current move goes (metres).
	var goal: Vector2 = Vector2.ZERO
	var attack: bool = false
	## Stopped to shoot; the last tick it had something to shoot.
	var engaged: bool = false
	var engaged_tick: int = 0
	## Moves after this one: x, y metres, z 1 for an attack-move.
	var legs: Array[Vector3] = []
	## Which way to look once there, ZERO for any; and after each leg.
	var face: Vector2 = Vector2.ZERO
	var faces: Array[Vector2] = []
	## Attack arrow it belongs to (0: none).
	var arrow: int = 0
	var retreating: bool = false

var _sim: Simulation
var _jobs: Dictionary[int, Job] = {}
var _next_arrow: int = 1


func _init(sim: Simulation) -> void:
	_sim = sim


# --- What the view asks -------------------------------------------------------

func attacking(id: int) -> bool:
	return _jobs.has(id) and _jobs[id].attack


func retreating(id: int) -> bool:
	return _jobs.has(id) and _jobs[id].retreating


## Moves queued after the current one: x, y metres, z 1 for an attack-move.
func legs(id: int) -> Array[Vector3]:
	return _jobs[id].legs if _jobs.has(id) else [] as Array[Vector3]


func arrow_of(id: int) -> int:
	return _jobs[id].arrow if _jobs.has(id) else 0


## Stopped on an attack-move to shoot.
func engaged(id: int) -> bool:
	return _jobs.has(id) and _jobs[id].engaged


## Where the current order goes (metres), Vector2.INF without one.
func goal(id: int) -> Vector2:
	return _jobs[id].goal if _jobs.has(id) else Vector2.INF


# --- Orders -------------------------------------------------------------------

func cancel(e: GroupUnit) -> void:
	_jobs.erase(e.id)
	e.cap_mps = 0.0


## Where `e` will stand once everything it was told so far is done.
func last_stop(e: GroupUnit) -> Vector2:
	if _jobs.has(e.id):
		var j: Job = _jobs[e.id]
		if not j.legs.is_empty():
			return Vector2(j.legs.back().x, j.legs.back().y)
		return j.goal
	return e.get(&"target") if not SquadLeader.idle(e) else SquadLeader.pos_of(e)


## Where `n` units stand on the line `from` -> `to` (metres): evenly along it,
## in more ranks behind the first when it is too short for all. Ordered along
## the line, front rank first.
static func line_spots(from: Vector2, to: Vector2, n: int) -> Array[Vector2]:
	var gap: float = SoldierRules.GROUP_LINE_SPACING_M
	var along: Vector2 = (to - from).normalized()
	var back: Vector2 = -line_facing(from, to)
	var files: int = clampi(floori(from.distance_to(to) / gap) + 1, 1, maxi(n, 1))
	var out: Array[Vector2] = []
	for f: int in files:
		var at: Vector2 = from.lerp(to, (f + 0.5) / files)
		if files > 1:
			at = from.lerp(to, float(f) / (files - 1))
		for rank: int in ceili(float(n - f) / files):
			out.append(at + back * gap * rank)
	return out if along != Vector2.ZERO else [from] as Array[Vector2]


## The way units on the line `from` -> `to` face: its left-hand side with y down.
static func line_facing(from: Vector2, to: Vector2) -> Vector2:
	var d: Vector2 = (to - from).normalized()
	return Vector2(d.y, -d.x)


## Spreads `units` on the line `from` -> `to`, facing its left-hand side.
## They keep their order along it, so their ways do not cross.
func move_line(units: Array[GroupUnit], from: Vector2, to: Vector2, queued: bool, attack: bool) -> void:
	var along: Vector2 = to - from
	var order: Array[GroupUnit] = units.duplicate()
	var place: Dictionary[int, float] = {}
	for e: GroupUnit in order:
		place[e.id] = (last_stop(e) if queued else SquadLeader.pos_of(e)).dot(along)
	order.sort_custom(func(a: GroupUnit, b: GroupUnit) -> bool:
		return place[a.id] < place[b.id] if place[a.id] != place[b.id] else a.id < b.id)
	var spots: Array[Vector2] = line_spots(from, to, order.size())
	var far: Vector2 = Vector2(_sim.map.width, _sim.map.height) * _sim.map.config.meters_per_cell - Vector2.ONE
	for i: int in order.size():
		# Ranks behind a line near the edge would stand off the map.
		move(order[i], spots[i].clamp(Vector2.ZERO, far), queued, attack, line_facing(from, to))


## Sends `e` to `to`, to look along `face` there (ZERO: as it comes);
## `queued` waits for what it is doing now.
func move(e: GroupUnit, to: Vector2, queued: bool, attack: bool, face: Vector2 = Vector2.ZERO) -> void:
	if e is Squad and (e as Squad).riding != null:
		return
	if queued and (_jobs.has(e.id) or not SquadLeader.idle(e) or _working(e.id)):
		if not _jobs.has(e.id):
			var now: Job = Job.new()
			now.goal = last_stop(e)
			_jobs[e.id] = now
		_jobs[e.id].legs.append(Vector3(to.x, to.y, 1.0 if attack else 0.0))
		_jobs[e.id].faces.append(face)
		_sim._take_world(e)
		return
	cancel(e)
	if attack or face != Vector2.ZERO:
		var j: Job = Job.new()
		j.goal = to
		j.attack = attack
		j.face = face
		_jobs[e.id] = j
	_send(e, to)


## Those of `group` on an attack-move go on together at the slowest one's pace.
func together(group: Array[GroupUnit]) -> void:
	var slowest: float = INF
	for e: GroupUnit in group:
		if attacking(e.id):
			slowest = minf(slowest, e.top_mps())
	for e: GroupUnit in group:
		if attacking(e.id):
			e.cap_mps = slowest
			_jobs[e.id].arrow = _next_arrow
	_next_arrow += 1


## Goes home and leaves the field there. Nothing on a map without a spawn
## zone, and a squad on board goes where its vehicle goes.
func retreat(e: GroupUnit) -> void:
	if _sim._spawn_zone(e.side) == null or (e is Squad and (e as Squad).riding != null):
		return
	cancel(e)
	var j: Job = Job.new()
	j.goal = _sim.soldier_world.home_m(e.side)
	j.retreating = true
	_jobs[e.id] = j
	_send(e, j.goal)


func _send(e: GroupUnit, to: Vector2) -> void:
	_sim.soldier_world.command_move(e.side, e.id, to)


# --- Tick ---------------------------------------------------------------------

func update() -> void:
	for id: int in _jobs.keys():
		if not _jobs.has(id):
			continue
		var e: GroupUnit = _sim.world_unit(id)
		if e == null or not e.is_alive():
			_jobs.erase(id)
			continue
		var j: Job = _jobs[id]
		var army: Army = _sim.armies[e.side]
		if army != null and army.under_orders(id):
			# Handed back: the general leads it, but a retreat goes on.
			if j.retreating:
				_send(e, j.goal)
			else:
				cancel(e)
				continue
		if j.retreating:
			_go_home(e, j)
		elif not (e is Squad and (e as Squad).riding != null):
			_go_on(e, j)


func _go_home(e: GroupUnit, j: Job) -> void:
	var at: Vector2i = _sim.map.cell_of_m(SquadLeader.pos_of(e))
	if _sim.map.terrain_at(at) == Simulation._spawn_terrain(e.side):
		_leave(e)
	elif SquadLeader.idle(e) and (_sim.tick + e.id) % Simulation.CHASE_REPATH_TICKS == 0:
		_send(e, j.goal)


func _go_on(e: GroupUnit, j: Job) -> void:
	if j.attack:
		if (_sim.tick + e.id) % LOOK_TICKS == 0:
			if can_shoot(e):
				j.engaged_tick = _sim.tick
				if not j.engaged:
					j.engaged = true
					_sim.soldier_world.order_halt(e)
			elif j.engaged and _sim.tick - j.engaged_tick >= RESUME_TICKS:
				j.engaged = false
				_send(e, j.goal)
		if j.engaged:
			return
	if not SquadLeader.idle(e) or _working(e.id):
		return
	if j.legs.is_empty():
		if _turned(e, j.face):
			cancel(e)
		return
	var next: Vector3 = j.legs.pop_front()
	j.goal = Vector2(next.x, next.y)
	j.attack = next.z > 0.0
	j.face = j.faces.pop_front()
	j.arrow = 0
	e.cap_mps = 0.0
	_send(e, j.goal)


## Digging, or with something to build.
func _working(id: int) -> bool:
	return _sim.squad_works.busy(id) or _sim.build_queue.busy(id)


## Turns `e` to look along `face`; true once it does. A squad's men walk to
## their new places by themselves, a hull turns on the spot, unless it is
## turning its front to whoever shoots at it.
func _turned(e: GroupUnit, face: Vector2) -> bool:
	if face == Vector2.ZERO:
		return true
	if e is Squad:
		(e as Squad).facing = face
		return true
	var v: CombatVehicle = e
	if _sim.soldier_world.tick < v.face_until:
		return true
	v.facing = SoldierCombat.turn(v.facing, face, SoldierRules.HULL_TURN)
	return v.facing.is_equal_approx(face)


## Off the field, for half the card's cost back (a vehicle gives its share of
## the section's), its passengers with it. Its dead still count as lost.
func _leave(e: GroupUnit) -> void:
	var w: SoldierWorld = _sim.soldier_world
	var share: float = 1.0
	if e is CombatVehicle:
		var v: CombatVehicle = e
		var riders: Squad = v.passengers
		share = 1.0 / maxi(1, v.type.figures)
		w.remove_vehicle(v)
		if riders != null:
			_leave(riders)
	else:
		_sim.battle.note_squad_left(e as Squad)
		w.remove_squad(e as Squad)
	_sim.sides[e.side].gain(Card.cost(e.type.id) * Simulation.RETREAT_REFUND * share, _sim.map.config.supply_cap)
	_sim.squad_works.cancel(e.id)
	cancel(e)
	_sim._vision_dirty = true


## Whether `e` has something in reach that its weapons can hurt.
func can_shoot(e: GroupUnit) -> bool:
	var w: SoldierWorld = _sim.soldier_world
	var card: SimUnit = null
	if _sim.cross_fire.targets.has(e.id):
		card = _sim.unit(_sim.cross_fire.targets[e.id])
	if e is Squad:
		var sq: Squad = e
		for s: Soldier in sq.soldiers:
			if s.is_ok() and s.role != Soldier.Role.MEDIC and _useful(s.weapon, sq.contact_squads, _worth(s.weapon, sq.center, sq, sq.contact_vehicles), sq.in_contact, card):
				return true
		return false
	var v: CombatVehicle = e
	var here: Vector2 = v.ground_pos()
	for g: SoldierWeapon in [v.weapon, v.mg]:
		if g == null or not _useful(g, v.contact_squads, _worth(g, here, v, v.contact_vehicles), v.in_contact, card):
			continue
		if not g.indirect or not v.in_contact:
			return true
		# Shells cannot land right in front of the gun.
		for o: Squad in v.contact_squads:
			if g.vs_soldiers and here.distance_to(o.center) >= g.min_range_m:
				return true
		for o: CombatVehicle in v.contact_vehicles:
			if g.vs_vehicles and here.distance_to(o.ground_pos()) >= g.min_range_m:
				return true
	return false


## Those of `cars` that `g` of `e` at `here` can harm: nobody stops for a tank
## he can only scratch.
func _worth(g: SoldierWeapon, here: Vector2, e: GroupUnit, cars: Array[CombatVehicle]) -> Array[CombatVehicle]:
	if not _sim.soldier_world.tactics[e.side] or not g.vs_vehicles:
		return cars
	return cars.filter(func(o: CombatVehicle) -> bool: return Tactics.hurts(g, here, o))


static func _useful(g: SoldierWeapon, squads: Array[Squad], cars: Array[CombatVehicle], in_contact: bool, card: SimUnit) -> bool:
	if not g.can_fire():
		return false
	if in_contact:
		if g.vs_soldiers:
			for o: Squad in squads:
				if not o.is_wiped_out():
					return true
		if g.vs_vehicles:
			for o: CombatVehicle in cars:
				if not o.dead:
					return true
		return false
	if card == null or not card.is_alive():
		return false
	return g.vs_soldiers if card.type.kind == UnitType.Kind.INFANTRY else g.vs_vehicles


func hash_parts() -> Array:
	var out: Array = []
	var ids: Array = _jobs.keys()
	ids.sort()
	for id: int in ids:
		var j: Job = _jobs[id]
		out.append([id, j.goal, j.attack, j.engaged, j.engaged_tick, j.legs, j.arrow, j.retreating, j.face, j.faces])
	return out
