class_name AiPlayer
extends RefCounted
## Rule-based opponent (section 12). Once a second it looks at what its side
## may know (its own units and cards, enemies its side sees now, who holds
## each point) and sends commands, nothing else, so it plays under the same
## fog and rules as the player. Difficulty sets how late its orders arrive and
## how often it plays a random card instead of the best one; that randomness
## comes from its own seeded PRNG, so a match still replays.

enum Difficulty { EASY, NORMAL, HARD }

const NAMES: Array[String] = ["簡單", "普通", "困難"]
const THINK_TICKS: int = Simulation.TICK_RATE
## Orders reach the field this many ticks after the AI decides them.
const REACTION_TICKS: Array[int] = [2 * Simulation.TICK_RATE, Simulation.TICK_RATE / 2, 0]
## Chance of playing a random affordable card instead of the best one.
const RANDOM_PICK: Array[float] = [0.5, 0.2, 0.0]
## Section 12: push for the enemy HQ once field weight reaches this share of the cap.
const ATTACK_AT: float = 0.7
## A point or the HQ counts as attacked with a seen enemy this close (cells).
const THREAT_CELLS: float = 8.0
## Units this close to an attacked place are pulled back to it (cells).
const DEFEND_REACH_CELLS: float = 25.0
## When sharing out points, each unit already sent there counts as this many
## cells further away, so groups spread over several points.
const CROWD_CELLS: float = 15.0
## Infantry on a held point digs in when no other point needs it.
const GARRISON_CELLS: float = 3.0
## How often idle engineers look for a point to dig in at.
const DIG_EVERY_TICKS: int = 8 * Simulation.TICK_RATE
## Works already around a point that count as dug in.
const DUG_IN_CELLS: int = 6
## Trench length each side of the centre, and how far ahead of the point
## (towards the enemy) it runs.
const TRENCH_HALF: int = 3
const TRENCH_AHEAD: float = 2.5
## Attack arrows: at least this many idle units, within this of each other.
const ARROW_MIN: int = 3
const ARROW_SPREAD_CELLS: float = 12.0
## While its side trails on the battle index, key sites (bridges, high
## ground; Battle.sites) count as this share of their distance when idle
## units pick where to go, to win the objective part back.
const KEY_SITE_PULL: float = 0.5
## Longest barrage line the AI draws, cells (Support caps it too).
const BARRAGE_SPAN_CELLS: float = 8.0

var sim: Simulation
var side: int = GameMap.Side.ENEMY
var difficulty: Difficulty = Difficulty.NORMAL

var _rng: SimRng
## Orders decided but not yet sent: [tick due, SimCommand].
var _queue: Array = []
## Last cell each unit was sent to, so idle orders are not repeated.
var _sent: Dictionary[int, Vector2i] = {}


func _init(p_sim: Simulation, p_side: int, p_difficulty: Difficulty, seed_value: int) -> void:
	sim = p_sim
	side = p_side
	difficulty = p_difficulty
	_rng = SimRng.new(seed_value * 7919 + 17)


## Call once after every simulation tick.
func update() -> void:
	var later: Array = []
	for q: Array in _queue:
		if q[0] <= sim.tick:
			sim.issue(q[1])
		else:
			later.append(q)
	_queue = later
	if sim.winner != Simulation.NO_WINNER or sim.tick % THINK_TICKS != 0:
		return
	_play_card()
	var busy: Dictionary[int, bool] = _dig_in()
	busy.merge(_defend())
	_advance(busy)


func _send(cmd: SimCommand) -> void:
	var delay: int = REACTION_TICKS[difficulty]
	if delay <= 0:
		sim.issue(cmd)
	else:
		_queue.append([sim.tick + delay, cmd])


# --- What the AI may look at ------------------------------------------------

## Own units that take orders.
func _army() -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if u.side == side and u.on_map() and not u.type.structure and not u.is_convoy() and not u.retreating:
			out.append(u)
	return out


## Enemy units its side sees now, buildings left out.
func _seen_enemies() -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if u.side != side and u.on_map() and not u.type.structure and sim.vision.sees(side, u):
			out.append(u)
	return out


static func _cells(u: SimUnit) -> Vector2:
	return Vector2(u.pos) / Simulation.SUBCELL


func _enemy_hq_cell() -> Vector2i:
	var h: SimUnit = sim.hq[1 - side]
	if h != null:
		return h.cell()
	return Vector2i(sim.home_centre(1 - side).floor())


# --- Cards --------------------------------------------------------------------

## Section 12 rule 1: play a card whenever one is affordable.
func _play_card() -> void:
	var s: SideState = sim.sides[side]
	var enemies: Array[SimUnit] = _seen_enemies()
	var options: Array[Array] = []  # [slot, card, cell, cell2, score, unit type]
	for slot: int in s.hand.size():
		var card: StringName = s.hand[slot]
		# Object cards wait for task 10 (AI engineers building them).
		if card == SideState.EMPTY or s.supply < Card.cost(card) or Card.is_object(card):
			continue
		var plan: Array = []
		if Card.is_deploy(card):
			plan = _plan_deploy(card, enemies)
		elif Card.is_unit(card):
			plan = _plan_unit(card, enemies)
		else:
			plan = _plan_support(card, enemies)
		if plan.is_empty():
			continue
		var type: StringName = plan[3] if plan.size() > 3 else &""
		if sim.can_deploy(side, slot, card, plan[0], plan[1], type) != Simulation.Deploy.OK:
			continue
		options.append([slot, card, plan[0], plan[1], plan[2], type])
	if options.is_empty():
		return
	var pick: Array = options[0]
	if _rng.next_float() < RANDOM_PICK[difficulty]:
		pick = options[_rng.next_int(options.size())]
	else:
		for o: Array in options:
			if o[4] > pick[4]:
				pick = o
	if Card.is_deploy(pick[1]):
		_send(SimCommand.deploy_order(side, pick[0], pick[1], pick[2], pick[5], Army.IDLE))
	else:
		_send(SimCommand.deploy(side, pick[0], pick[1], pick[2], pick[3]))


## [cell, cell2, score, unit type] for a deploy order (section 7): the
## best-scoring type it may field (as a unit card, _plan_unit), into the idle
## slot; [] when none fits now.
func _plan_deploy(card: StringName, enemies: Array[SimUnit]) -> Array:
	var best: Array = []
	for id: StringName in DeployOrder.choices(card, sim.armies[side], Army.IDLE):
		var plan: Array = _plan_unit(id, enemies)
		if not plan.is_empty() and (best.is_empty() or plan[2] > best[2]):
			best = plan + [id]
	return best


## [cell, cell2, score] for a unit card, or [] when it does not fit now. Seen
## armour calls for anti-tank weapons, a lot of seen infantry for armoured
## personnel carriers, otherwise the dearest unit goes first.
func _plan_unit(card: StringName, enemies: Array[SimUnit]) -> Array:
	var t: UnitType = UnitType.of(card)
	if sim.field_weight(side) + t.weight > sim.map.config.weight_cap:
		return []
	var armor: int = 0
	var infantry: int = 0
	for e: SimUnit in enemies:
		if e.type.kind == UnitType.Kind.ARMOR:
			armor += 1
		elif e.type.kind == UnitType.Kind.INFANTRY:
			infantry += 1
	var score: float = float(t.cost)
	if armor > 0 and t.weapon != null and t.weapon.penetration >= 12:
		score += 10.0
	elif infantry >= 3 and t.transport_capacity > 0:
		score += 10.0
	var cell: Vector2i = _deploy_cell(t.vehicle)
	if cell == Vector2i(-1, -1):
		return []
	return [cell, Vector2i(-1, -1), score]


## Where new units go: the spawn cell or held-point cell nearest the next
## point to take (or the enemy HQ).
func _deploy_cell(vehicle: bool) -> Vector2i:
	var goal: Vector2 = Vector2(_targets_or_hq()[0]) + Vector2(0.5, 0.5)
	var anchors: Array[Vector2] = [sim.home_centre(side)]
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] == side:
			anchors.append(sim.map.pois[i].center)
	anchors.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(goal) < b.distance_squared_to(goal))
	for a: Vector2 in anchors:
		for off: Vector2i in Simulation.slot_offsets(40):
			var c: Vector2i = Vector2i(a.floor()) + off
			if sim.map.in_bounds(c) and sim.deploy_cell_ok(side, c, vehicle):
				return c
	return Vector2i(-1, -1)


## [cell, cell2, score] for a support card, or [] when it is not worth it now.
func _plan_support(card: StringName, enemies: Array[SimUnit]) -> Array:
	var none: Vector2i = Vector2i(-1, -1)
	match card:
		&"supply_convoy":
			return _plan_convoy()
		&"artillery":
			var c: SimUnit = _densest(enemies, false)
			return [] if c == null else [c.cell(), none, 20.0]
		&"barrage":
			var c: SimUnit = _densest(enemies, false)
			if c == null:
				return []
			var line: Array[Vector2i] = barrage_line_for(enemies, c)
			return [line[0], line[1], 20.0]
		&"precision_missile":
			var best: SimUnit = null
			for e: SimUnit in enemies:
				if e.type.kind == UnitType.Kind.ARMOR and (best == null or e.type.cost > best.type.cost):
					best = e
			return [] if best == null else [best.cell(), none, 15.0]
		&"field_repair", &"addon_armor":
			for u: SimUnit in _army():
				if u.type.kind == UnitType.Kind.ARMOR and u.hp < u.type.max_hp * 0.5:
					return [u.cell(), none, 12.0]
			return []
		&"call_reserves":
			return [] if sim.sides[side].cooldowns.size() < 2 else [Vector2i(sim.home_centre(side).floor()), none, 8.0]
		&"drone_recon":
			return [] if not enemies.is_empty() else [_targets_or_hq()[0], none, 3.0]
		&"fire_suppression":
			var front: SimUnit = _densest(_army().filter(func(u: SimUnit) -> bool: return _near_enemy(u, enemies)), true)
			return [] if front == null else [front.cell(), none, 9.0]
		&"field_mend":
			for u: SimUnit in _army():
				if u.hp < u.type.max_hp * 0.6:
					return [u.cell(), none, 7.0]
			return []
		&"forced_march":
			var movers: Array = _army().filter(func(u: SimUnit) -> bool: return u.is_moving())
			var m: SimUnit = _densest(movers, false)
			return [] if m == null or not enemies.is_empty() else [m.cell(), none, 2.0]
		&"aps", &"armored_assault":
			var a: SimUnit = _densest(_army().filter(func(u: SimUnit) -> bool: return u.type.kind == UnitType.Kind.ARMOR), true)
			return [] if a == null or enemies.is_empty() else [a.cell(), none, 6.0]
	return []


## Within THREAT_CELLS of a seen enemy.
static func _near_enemy(u: SimUnit, enemies: Array[SimUnit]) -> bool:
	for e: SimUnit in enemies:
		if _cells(u).distance_to(_cells(e)) <= THREAT_CELLS:
			return true
	return false


## Truck from the held point furthest from home back to the HQ: the longer
## the drive, the bigger the pay-out.
func _plan_convoy() -> Array:
	if sim.hq[side] == null:
		return []
	var home: Vector2 = Vector2(sim.hq[side].pos) / Simulation.SUBCELL
	var best: int = -1
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] == side and (best < 0 or sim.map.pois[i].center.distance_squared_to(home)
				> sim.map.pois[best].center.distance_squared_to(home)):
			best = i
	if best < 0:
		return []
	var start: Vector2i = Vector2i(-1, -1)
	for off: Vector2i in Simulation.slot_offsets(40):
		var c: Vector2i = Vector2i(sim.map.pois[best].center.floor()) + off
		if Support.can_aim(sim, side, &"supply_convoy", c):
			start = c
			break
	if start == Vector2i(-1, -1):
		return []
	return [start, Vector2i(home.floor()), 5.0]


## The unit with the most others of `units` within 3 cells; null for none.
## With `allow_alone` false a lone unit does not count.
func _densest(units: Array, allow_alone: bool) -> SimUnit:
	var best: SimUnit = null
	var best_n: int = 0 if allow_alone else 1
	for u: SimUnit in units:
		var n: int = 0
		for v: SimUnit in units:
			if v != u and _cells(u).distance_to(_cells(v)) <= 3.0:
				n += 1
		if (allow_alone and best == null) or n > best_n:
			best = u
			best_n = n
	return best


## Ends of a barrage line laid along the spread of the enemies within 5
## cells of `c` (their longest axis), centred on them.
func barrage_line_for(enemies: Array[SimUnit], c: SimUnit) -> Array[Vector2i]:
	var near: Array[Vector2] = []
	var mid: Vector2 = Vector2.ZERO
	for e: SimUnit in enemies:
		if _cells(e).distance_to(_cells(c)) <= 5.0:
			near.append(_cells(e))
			mid += _cells(e)
	mid /= float(near.size())
	var far: Vector2 = near[0]
	for p: Vector2 in near:
		if p.distance_squared_to(mid) > far.distance_squared_to(mid):
			far = p
	var axis: Vector2 = (far - mid).normalized()
	if axis == Vector2.ZERO:
		axis = (mid - sim.home_centre(side)).normalized().orthogonal()
	var half: float = clampf(far.distance_to(mid) + 2.0, 2.0, BARRAGE_SPAN_CELLS * 0.5)
	return [Vector2i((mid - axis * half).floor()), Vector2i((mid + axis * half).floor())]


## The highest open cell within a point's radius of `centre` (nearest the
## centre among equals): units hold the high ground of a point.
func stand_cell(centre: Vector2i, vehicle: bool) -> Vector2i:
	var r: int = maxi(floori(sim.points.radius_cells) - 1, 0)
	var best: Vector2i = centre
	var best_h: int = sim.map.elevation_at(centre) if sim.map.in_bounds(centre) else -1
	var best_d: int = 0
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var c: Vector2i = centre + Vector2i(dx, dy)
			var d: int = dx * dx + dy * dy
			if d > r * r or not sim.map.in_bounds(c) or not Movement.passable(sim.map, c, vehicle):
				continue
			var h: int = sim.map.elevation_at(c)
			if h > best_h or (h == best_h and d < best_d):
				best = c
				best_h = h
				best_d = d
	return best


# --- Orders -----------------------------------------------------------------

## Idle engineers dig in at the held point nearest the enemy: a trench across
## the way the enemy comes, then an MG nest. Returns the engineers sent.
func _dig_in() -> Dictionary[int, bool]:
	var busy: Dictionary[int, bool] = {}
	for u: SimUnit in _army():
		if u.type.id == &"engineer" and (not u.works_queue.is_empty() or u.work != SimUnit.Work.NONE):
			busy[u.id] = true
	if sim.tick % DIG_EVERY_TICKS != 0:
		return busy
	var front: int = -1
	var enemy_hq: Vector2 = Vector2(_enemy_hq_cell())
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] == side and (front < 0 or sim.map.pois[i].center.distance_squared_to(enemy_hq)
				< sim.map.pois[front].center.distance_squared_to(enemy_hq)):
			front = i
	if front < 0:
		return busy
	var centre: Vector2 = sim.map.pois[front].center
	var works: int = 0
	var trench: int = 0
	for dy: int in range(-4, 5):
		for dx: int in range(-4, 5):
			var c: Vector2i = Vector2i(centre.floor()) + Vector2i(dx, dy)
			if sim.map.in_bounds(c) and sim.map.works_at(c) != Works.Type.NONE:
				works += 1
				if sim.map.works_at(c) == Works.Type.TRENCH:
					trench += 1
	if works >= DUG_IN_CELLS + 2:
		return busy
	for u: SimUnit in _army():
		if u.type.id != &"engineer" or busy.has(u.id) or u.target_id != 0 or u.routing:
			continue
		if _cells(u).distance_to(centre) > DEFEND_REACH_CELLS:
			continue
		var toward: Vector2 = (enemy_hq - centre).normalized()
		var ahead: Vector2 = centre + toward * TRENCH_AHEAD
		if trench < TRENCH_HALF * 2:
			var across: Vector2 = toward.orthogonal() * TRENCH_HALF
			_send(SimCommand.build(side, PackedInt32Array([u.id]), _clamp_cell(ahead - across), _clamp_cell(ahead + across), Works.Type.TRENCH))
		else:
			var spot: Vector2i = _clamp_cell(ahead - toward)
			_send(SimCommand.build(side, PackedInt32Array([u.id]), spot, spot, Works.Type.MG_NEST))
		busy[u.id] = true
		break
	return busy


## Section 12 rule 3: an attacked point or HQ pulls nearby units back to it.
## Returns the units given a defending order.
func _defend() -> Dictionary[int, bool]:
	var busy: Dictionary[int, bool] = {}
	var enemies: Array[SimUnit] = _seen_enemies()
	var places: Array[Vector2] = []
	if sim.hq[side] != null:
		places.append(_cells(sim.hq[side]))
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] == side:
			places.append(sim.map.pois[i].center)
	for p: Vector2 in places:
		var threat: SimUnit = null
		for e: SimUnit in enemies:
			if _cells(e).distance_to(p) <= THREAT_CELLS:
				threat = e
				break
		if threat == null:
			continue
		for u: SimUnit in _army():
			if busy.has(u.id) or u.target_id != 0 or _cells(u).distance_to(p) > DEFEND_REACH_CELLS:
				continue
			busy[u.id] = true
			# Chasing stops where the supply range ends.
			if _cells(u).distance_to(_cells(threat)) > 4.0 and sim.supply.in_supply(side, threat.cell()):
				_order_move(u, threat.cell())
	return busy


## Whether to throw the army at the enemy HQ now (docs/core_redesign.md
## section 2). Never while deploying. Holding +80 already wins, so then it
## keeps what it has. With the opponent holding +80 and the shields down,
## destroying the HQ is the way out, whatever the army's size. Otherwise once
## the field is 70% full (shields drop as it nears the HQ).
func pushes_for_hq() -> bool:
	if sim.phase() == Battle.Phase.DEPLOY:
		return false
	var own: float = sim.battle.index.total * (1.0 if side == GameMap.Side.PLAYER else -1.0)
	if own >= BattleRules.WIN_INDEX:
		return false
	if own <= -BattleRules.WIN_INDEX and not sim.hq_shielded():
		return true
	return sim.field_weight(side) >= sim.map.config.weight_cap * ATTACK_AT


## Section 12 rules 2 and 4: idle units take the nearest point the side does
## not hold, spread out; when pushes_for_hq(), everyone goes for the enemy HQ.
func _advance(busy: Dictionary[int, bool]) -> void:
	var army: Array[SimUnit] = _army()
	var attack: bool = pushes_for_hq()
	var targets: Array[Vector2i] = _targets_or_hq()
	if attack:
		targets = [_enemy_hq_cell()]
	var assigned: Dictionary[Vector2i, int] = {}
	if attack:
		_push_arrow(army, busy)
	for u: SimUnit in army:
		if busy.has(u.id) or u.forced_target or u.target_id != 0 or u.board_id != 0 or u.routing or u.arrow_group != 0:
			continue
		if not attack and _garrisons(u):
			continue
		if not attack and not sim.supply.in_supply(side, u.cell()) and not u.is_moving() and _near_target(u, targets) < 0:
			# Cut off and not taking a point: fall back into supply.
			_order_move(u, _nearest_supplied_point(u))
			continue
		var best: Vector2i = targets[0]
		var best_d: float = INF
		for t: Vector2i in targets:
			var d: float = target_distance(_cells(u), t) + CROWD_CELLS * assigned.get(t, 0)
			if d < best_d:
				best_d = d
				best = t
		assigned[best] = assigned.get(best, 0) + 1
		var stand: Vector2i = best if attack else stand_cell(best, u.type.vehicle)
		if _sent.get(u.id, Vector2i(-1, -1)) != stand or not u.is_moving():
			if _cells(u).distance_to(Vector2(stand) + Vector2(0.5, 0.5)) > 1.5 or u.is_moving():
				_order_move(u, stand)


func _clamp_cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(floori(p.x), 0, sim.map.width - 1), clampi(floori(p.y), 0, sim.map.height - 1))


## Index in `targets` of the one whose point `u` stands on, -1 for none.
func _near_target(u: SimUnit, targets: Array[Vector2i]) -> int:
	for i: int in targets.size():
		if _cells(u).distance_to(Vector2(targets[i])) <= sim.points.radius_cells + 1.0:
			return i
	return -1


## The held point (or the HQ) nearest `u`, where it is back in supply.
func _nearest_supplied_point(u: SimUnit) -> Vector2i:
	var best: Vector2 = Vector2(sim.home_centre(side))
	if sim.hq[side] != null:
		best = _cells(sim.hq[side])
	for i: int in sim.map.pois.size():
		var c: Vector2 = sim.map.pois[i].center
		if sim.poi_owner[i] == side and _cells(u).distance_squared_to(c) < _cells(u).distance_squared_to(best):
			best = c
	return Vector2i(best.floor())


## The big push on the enemy HQ goes as one attack arrow: idle units around
## the army's middle move together at the slowest one's pace.
func _push_arrow(army: Array[SimUnit], busy: Dictionary[int, bool]) -> void:
	var idle: Array[SimUnit] = []
	var mid: Vector2 = Vector2.ZERO
	for u: SimUnit in army:
		# Units already driving on their own join too, or the push never
		# gathers (each think gives the stragglers single moves).
		if busy.has(u.id) or u.target_id != 0 or u.board_id != 0 or u.routing or u.arrow_group != 0:
			continue
		if u.type.id == &"engineer" or u.type.weapon == null:
			continue
		idle.append(u)
		mid += _cells(u)
	if idle.size() < ARROW_MIN:
		return
	mid /= float(idle.size())
	var ids: PackedInt32Array = PackedInt32Array()
	for u: SimUnit in idle:
		if _cells(u).distance_to(mid) <= ARROW_SPREAD_CELLS:
			ids.append(u.id)
			busy[u.id] = true
			_sent[u.id] = _enemy_hq_cell()
	if ids.size() >= ARROW_MIN:
		_send(SimCommand.arrow_move(side, ids, _enemy_hq_cell()))


## Infantry standing on a held point with no other infantry dug in there
## stays and holds it.
func _garrisons(u: SimUnit) -> bool:
	if u.type.kind != UnitType.Kind.INFANTRY:
		return false
	for i: int in sim.map.pois.size():
		var p: CellGroup = sim.map.pois[i]
		if sim.poi_owner[i] != side or _cells(u).distance_to(p.center) > GARRISON_CELLS:
			continue
		for v: SimUnit in _army():
			if v != u and v.hold != SimUnit.Hold.NONE and _cells(v).distance_to(p.center) <= GARRISON_CELLS:
				return false
		if u.hold == SimUnit.Hold.NONE and not u.is_moving():
			_send(SimCommand.hold(side, PackedInt32Array([u.id])))
		return u.hold != SimUnit.Hold.NONE or not u.is_moving()
	return false


## Points the side does not hold, as cells; the enemy HQ when it holds all.
func _targets_or_hq() -> Array[Vector2i]:
	var out: Array[Vector2i] = targets()
	if out.is_empty():
		out.append(_enemy_hq_cell())
	return out


## Where idle units head (docs/core_redesign.md sections 3 and 8): points
## the side does not hold, then bridges whose ground it does not control
## (its own control zone is its own to know).
func targets() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] != side:
			out.append(Vector2i(sim.map.pois[i].center.floor()))
	for k: int in sim.battle.sites.size():
		var s: Battle.KeySite = sim.battle.sites[k]
		if s.kind == Battle.SiteKind.BRIDGE and sim.battle.site_holder[k] != side:
			out.append(Vector2i(s.center.floor()))
	return out


## Distance from `from` to target `t` for picking one: halved
## (KEY_SITE_PULL) for a key site while the side trails on the index.
func target_distance(from: Vector2, t: Vector2i) -> float:
	var d: float = from.distance_to(Vector2(t))
	var own: float = sim.battle.index.total * (1.0 if side == GameMap.Side.PLAYER else -1.0)
	if own < 0.0 and _is_key_site(t):
		d *= KEY_SITE_PULL
	return d


func _is_key_site(t: Vector2i) -> bool:
	for s: Battle.KeySite in sim.battle.sites:
		if Vector2i(s.center.floor()) == t:
			return true
	return false


func _order_move(u: SimUnit, cell: Vector2i) -> void:
	if _sent.get(u.id, Vector2i(-1, -1)) == cell and u.is_moving():
		return
	_sent[u.id] = cell
	_send(SimCommand.move(side, PackedInt32Array([u.id]), cell))
