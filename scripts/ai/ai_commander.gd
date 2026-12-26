class_name AiCommander
extends RefCounted
## Decides where the AI's generals go and with how much, from what its side
## has seen (measured in docs/combat_ai.md):
##
## - points come first, nobody's before the enemy's: they bring supply for
##   the rest of the match, so the HQ waits while one stands open;
## - it remembers the enemies it saw, each counting for less as time passes,
##   and where it lost men, and goes where that costs least;
## - assault groups go for different parts of the front, where fewer enemies
##   are known: all sent to the strongest place, both armies met in one pile
##   in the middle; two that must share a target come from two sides;
## - an attack that gets no nearer for a while goes elsewhere;
## - a place under attack gets as many groups as beat the attackers, and no
##   more; a point that cannot be saved gets none.
##
## Calling off attacks that go badly was tried and lost matches: men who
## turn back under fire die for nothing. Strengths are card weights, by what
## is left of each unit.

## An enemy out of sight is forgotten after this long.
const MEMORY_SEC: float = 60.0
## Enemies this near a target, the attackers or the way between them are in
## the way of the attack (cells).
const AROUND_CELLS: float = 18.0
## Targets this near each other across the way from HQ to HQ are the same part
## of the front (cells); each assault group already sent there makes them
## count as this much further.
const LANE_CELLS: float = 20.0
const LANE_CROWD: float = 60.0
## Its own front point there, with the group holding it: this much further.
const LANE_HELD: float = 30.0
## An attack no nearer its target for this long, with enemies in its way, is
## stuck; the target counts as this much further for a while after.
const STALL_SEC: float = 60.0
const STALL_REST_SEC: float = 150.0
const STALL_PULL: float = 80.0
const NEARER_CELLS: float = 2.0
## A place under attack gets this many times the attackers, the HQ more;
## a point that would get less than HOPELESS times is given up.
const DEFEND_ODDS: float = 1.5
const DEFEND_HQ_ODDS: float = 2.0
const HOPELESS: float = 0.6
## At most this many groups at one point, and they stay this long after the
## last attacker was seen.
const GUARDS_MAX: int = 2
const GUARD_SEC: float = 40.0
## Nobody comes to help from further than this (cells), except to the HQ.
const HELP_CELLS: float = 50.0
## A bridge with own men this near (cells) and no known enemy around is left
## alone for this long, whether or not its ground counts as the side's: near
## the front it never does, and half the army stood there for good.
const BRIDGE_CELLS: float = 8.0
const BRIDGE_SEC: float = 180.0
## Own losses count against a target this near, halving every so often; each
## weight lost there makes it this many cells further, up to a limit.
const LOSS_CELLS: float = 12.0
const LOSS_HALF_SEC: float = 90.0
const LOSS_PULL: float = 2.0
const LOSS_PULL_MAX: float = 40.0
## Each weight of known enemies in the way: this many cells.
const FOE_PULL: float = 1.0
## Targets count as this share of their distance (bridges in full).
const POINT_PULL: float = 0.6
const FREE_POINT_PULL: float = 0.4


## One attack: the groups sent at a target, and how far it has got.
class Wave:
	extends RefCounted
	var groups: Array[int] = []
	## Nearest it has been to the target (cells), and since when.
	var nearest: float = INF
	var since: int = 0


var ai: AiPlayer
## Target -> the attack on it.
var waves: Dictionary[Vector2i, Wave] = {}
## Enemy id -> [cells, strength, tick last seen].
var _known: Dictionary[int, Array] = {}
## [cells, strength lost, tick], oldest first.
var _losses: Array[Array] = []
## Own unit id -> [cells, strength] a second ago.
var _own: Dictionary[int, Array] = {}
## Bridge -> tick its men were last there.
var _bridge_tick: Dictionary[Vector2i, int] = {}
## Target -> tick an attack on it got stuck.
var _stalled: Dictionary[Vector2i, int] = {}
## Defending group -> [cell, tick until which it stays].
var _guards: Dictionary[int, Array] = {}


func _init(p_ai: AiPlayer) -> void:
	ai = p_ai


static func worth(e: GroupUnit) -> float:
	return e.base_weight() * e.strength()


# --- What it knows ------------------------------------------------------------

## Once a second, before anything is decided.
func look() -> void:
	var now: int = ai.sim.tick
	for e: GroupUnit in _seen():
		_known[e.id] = [ai.cells_any(e), worth(e), now]
	var alive: Dictionary[int, bool] = {}
	for e: GroupUnit in _all(1 - ai.side):
		alive[e.id] = true
	for id: int in _known.keys():
		if now - int(_known[id][2]) > _ticks(MEMORY_SEC) or not alive.has(id):
			_known.erase(id)
	var own: Dictionary[int, Array] = {}
	for e: GroupUnit in _all(ai.side):
		own[e.id] = [ai.cells_any(e), worth(e)]
	for id: int in _own:
		var lost: float = float(_own[id][1]) - (float(own[id][1]) if own.has(id) else 0.0)
		if lost > 0.0:
			_losses.append([_own[id][0], lost, now])
	_own = own
	for s: Battle.KeySite in ai.sim.battle.sites:
		if s.kind == Battle.SiteKind.BRIDGE:
			for id: int in _own:
				if (_own[id][0] as Vector2).distance_to(s.center) <= BRIDGE_CELLS:
					_bridge_tick[Vector2i(s.center.floor())] = now
					break
	while not _losses.is_empty() and now - int(_losses[0][2]) > _ticks(LOSS_HALF_SEC * 4.0):
		_losses.pop_front()


## Known enemy strength within `radius` cells of `at`, older sightings less.
func foe_at(at: Vector2, radius: float) -> float:
	return _foe_near(at, at, radius)


## Known enemy strength near `t`, `from`, or the straight way between.
func foe_on_way(from: Vector2, t: Vector2) -> float:
	return _foe_near(from, t, AROUND_CELLS)


func _foe_near(a: Vector2, b: Vector2, radius: float) -> float:
	var sum: float = 0.0
	for id: int in _known:
		var k: Array = _known[id]
		var at: Vector2 = k[0]
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b) if a != b else a) <= radius:
			sum += float(k[1]) * (1.0 - float(ai.sim.tick - int(k[2])) / _ticks(MEMORY_SEC))
	return sum


## Cells `t` counts as further away for what was lost there lately and for
## an attack on it that got stuck.
func danger(t: Vector2i) -> float:
	var sum: float = 0.0
	for l: Array in _losses:
		if (l[0] as Vector2).distance_to(Vector2(t)) <= LOSS_CELLS:
			sum += float(l[1]) * pow(0.5, float(ai.sim.tick - int(l[2])) / _ticks(LOSS_HALF_SEC))
	var stuck: bool = _stalled.has(t) and ai.sim.tick - _stalled[t] <= _ticks(STALL_REST_SEC)
	return minf(LOSS_PULL_MAX, sum * LOSS_PULL) + (STALL_PULL if stuck else 0.0)


## Strength of group `g`'s members following its orders.
func group_strength(g: int) -> float:
	var sum: float = 0.0
	for e: GroupUnit in _members(g):
		sum += worth(e)
	return sum


## Whether nothing is left to do at the bridge at `t` for now.
func bridge_done(t: Vector2i) -> bool:
	return _bridge_tick.has(t) and ai.sim.tick - _bridge_tick[t] <= _ticks(BRIDGE_SEC) \
		and foe_at(Vector2(t), AROUND_CELLS) <= 0.0


# --- Points -------------------------------------------------------------------

## Points the side does not hold and saw nobody at lately, no attack on its
## way to them yet: a few men take them.
func open_points() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in ai.sim.map.pois.size():
		var t: Vector2i = Vector2i(ai.sim.map.pois[i].center.floor())
		if ai.sim.poi_owner[i] != ai.side and not waves.has(t) and foe_at(Vector2(t), AROUND_CELLS) <= 0.0:
			out.append(t)
	return out


## Where the recon group goes instead of screening: the nearest open point,
## nobody's or on its own side of the map; (-1, -1) for none.
func point_for_recon(from: Vector2) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var enemy: Vector2 = Vector2(ai.enemy_hq_cell())
	var home: Vector2 = ai.sim.home_centre(ai.side)
	for t: Vector2i in open_points():
		var at: Vector2 = Vector2(t)
		if ai.sim.poi_owner[_point_at(t)] != CellGroup.NO_OWNER and at.distance_to(enemy) < at.distance_to(home):
			continue
		if best.x < 0 or from.distance_to(at) < from.distance_to(Vector2(best)):
			best = t
	return best


## Whether two places (cells) are in the same part of the front.
func same_lane(a: Vector2, b: Vector2) -> bool:
	var across: Vector2 = (ai.sim.home_centre(1) - ai.sim.home_centre(0)).normalized().orthogonal()
	return absf((a - b).dot(across)) < LANE_CELLS


## The targets away from the front point `front` and from every attack under
## way; all of them when there is no such.
func uncovered(front: Vector2, targets: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = targets.filter(func(t: Vector2i) -> bool:
		return not same_lane(front, Vector2(t)) and waves.keys().all(func(o: Vector2i) -> bool:
			return not same_lane(Vector2(o), Vector2(t))))
	return out if not out.is_empty() else targets


func _point_at(t: Vector2i) -> int:
	for i: int in ai.sim.map.pois.size():
		if Vector2i(ai.sim.map.pois[i].center.floor()) == t:
			return i
	return -1


func _pull(t: Vector2i) -> float:
	var i: int = _point_at(t)
	if i < 0:
		return 1.0
	return FREE_POINT_PULL if ai.sim.poi_owner[i] == CellGroup.NO_OWNER else POINT_PULL


# --- Attacks ------------------------------------------------------------------

## Orders ([kind, cell, urgent] by group) for the assault groups `groups`,
## which stand at `centres`: `targets` to choose from. A group keeps its
## target until that is no longer one.
func attack_orders(groups: Array[int], centres: Dictionary[int, Vector2], targets: Array[Vector2i]) -> Dictionary[int, Array]:
	var free: Array[int] = groups.duplicate()
	for t: Vector2i in waves.keys():
		var w: Wave = waves[t]
		w.groups = w.groups.filter(func(g: int) -> bool: return groups.has(g))
		if w.groups.is_empty() or not targets.has(t):
			waves.erase(t)
			continue
		if _is_stuck(w, t, centres) and targets.size() > 1:
			_stalled[t] = ai.sim.tick
			waves.erase(t)
			continue
		for g: int in w.groups:
			free.erase(g)
	while not free.is_empty():
		var picked: Array = _pick(free, centres, targets)
		var g: int = picked[0]
		var t: Vector2i = picked[1]
		free.erase(g)
		if not waves.has(t):
			waves[t] = Wave.new()
			waves[t].since = ai.sim.tick
			waves[t].nearest = centres[g].distance_to(Vector2(t))
		waves[t].groups.append(g)
	var out: Dictionary[int, Array] = {}
	for t: Vector2i in waves:
		for g: int in waves[t].groups:
			var round_side: bool = ai.flanks(t) or (g != waves[t].groups[0] and ai.can_flank())
			out[g] = [GroupOrder.Kind.FLANK if round_side else GroupOrder.Kind.ATTACK, t, true]
	return out


## Whether attack `w` on `t` has got no nearer for STALL_SEC, with enemies
## known in its way.
func _is_stuck(w: Wave, t: Vector2i, centres: Dictionary[int, Vector2]) -> bool:
	var d: float = INF
	var from: Vector2 = Vector2.ZERO
	for g: int in w.groups:
		if centres[g].distance_to(Vector2(t)) < d:
			d = centres[g].distance_to(Vector2(t))
			from = centres[g]
	if d < w.nearest - NEARER_CELLS:
		w.nearest = d
		w.since = ai.sim.tick
	return ai.sim.tick - w.since > _ticks(STALL_SEC) and foe_on_way(from, Vector2(t)) > 0.0


## The next group of `free` to send and where: the pair with the best target.
func _pick(free: Array[int], centres: Dictionary[int, Vector2], targets: Array[Vector2i]) -> Array:
	var best: Array = []
	var best_d: float = INF
	var held: Array[Vector2] = ai.held_points_by_front()
	for t: Vector2i in targets:
		var crowd: float = 0.0
		if not held.is_empty() and same_lane(held[0], Vector2(t)):
			crowd = LANE_HELD
		for o: Vector2i in waves:
			if same_lane(Vector2(o), Vector2(t)):
				crowd += LANE_CROWD * waves[o].groups.size()
		for g: int in free:
			var d: float = ai.target_distance(centres[g], t) * _pull(t) + danger(t) + foe_on_way(centres[g], Vector2(t)) * FOE_PULL + crowd
			if d < best_d:
				best_d = d
				best = [g, t]
	return best


# --- Defence ------------------------------------------------------------------

## Orders for the groups of `spare` needed at the places under attack.
func defend_orders(spare: Array[int], centres: Dictionary[int, Vector2]) -> Dictionary[int, Array]:
	var out: Dictionary[int, Array] = {}
	var left: Array[int] = spare.duplicate()
	var hq: Vector2 = AiPlayer.cells_of(ai.sim.hq[ai.side]) if ai.sim.hq[ai.side] != null else Vector2.INF
	for g: int in _guards.keys():
		if not left.has(g) or ai.sim.tick > int(_guards[g][1]):
			_guards.erase(g)
	for p: Vector2 in ai.threatened_places():
		var foe: float = foe_at(p, AiPlayer.THREAT_CELLS)
		var need: float = foe * (DEFEND_HQ_ODDS if p == hq else DEFEND_ODDS)
		left.sort_custom(func(a: int, b: int) -> bool:
			var here_a: bool = _guards.has(a) and _guards[a][0] == Vector2i(p.floor())
			var here_b: bool = _guards.has(b) and _guards[b][0] == Vector2i(p.floor())
			if here_a != here_b:
				return here_a
			var da: float = centres[a].distance_squared_to(p)
			var db: float = centres[b].distance_squared_to(p)
			return da < db or (da == db and a < b))
		var have: float = 0.0
		var sent: Array[int] = []
		for g: int in left:
			if have >= need or (p != hq and sent.size() >= GUARDS_MAX):
				break
			if p != hq and centres[g].distance_to(p) > HELP_CELLS:
				continue
			sent.append(g)
			have += group_strength(g)
		if p != hq and have < foe * HOPELESS:
			continue
		for g: int in sent:
			left.erase(g)
			_guards[g] = [Vector2i(p.floor()), ai.sim.tick + _ticks(GUARD_SEC)]
			out[g] = [GroupOrder.Kind.DEFEND, Vector2i(p.floor()), true]
	for g: int in left:
		if _guards.has(g):
			out[g] = [GroupOrder.Kind.DEFEND, _guards[g][0], true]
	return out


# --- Units --------------------------------------------------------------------

static func _ticks(sec: float) -> int:
	return roundi(sec * Simulation.TICK_RATE)


func _seen() -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	out.append_array(ai.seen_enemies())
	out.append_array(ai.seen_world_enemies())
	return out


func _all(side: int) -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	for u: SimUnit in ai.sim.units:
		if u.side == side and u.on_map() and not u.type.structure:
			out.append(u)
	out.append_array(ai.sim.squads_of(side))
	out.append_array(ai.sim.vehicles_of(side))
	return out


func _members(g: int) -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	var a: Army = ai.sim.armies[ai.side]
	for u: SimUnit in ai.sim.group_members(ai.side, g):
		if u.on_map() and a.under_orders(u.id) and not u.retreating:
			out.append(u)
	for e: GroupUnit in ai.sim.world_members(ai.side, g):
		if a.under_orders(e.id):
			out.append(e)
	return out
