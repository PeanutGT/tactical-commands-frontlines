class_name AiCommander
extends RefCounted
## Decides where the AI's generals go and with how much, from what its side
## has seen (measured in docs/combat_ai.md):
##
## - points come first, nobody's before the enemy's: they bring supply for
##   the rest of the match, so the HQ waits while one stands open;
## - it remembers the enemies it saw, each counting for less as time passes,
##   and where it lost men, and goes where that costs least;
## - a target that one assault group cannot win gets the next one too;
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
## Groups join an attack until it has this many times what is in its way.
const JOIN_ODDS: Array[float] = [1.0, 1.2, 1.3]
## A place under attack gets this many times the attackers, the HQ more;
## a point that would get less than HOPELESS times is given up.
const DEFEND_ODDS: float = 1.5
const DEFEND_HQ_ODDS: float = 2.0
const HOPELESS: float = 0.6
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


## One attack: the groups sent at a target, and where most of it is.
class Wave:
	extends RefCounted
	var groups: Array[int] = []
	var body: Vector2 = Vector2.ZERO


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


## Cells `t` counts as further away for what was lost there lately.
func danger(t: Vector2i) -> float:
	var sum: float = 0.0
	for l: Array in _losses:
		if (l[0] as Vector2).distance_to(Vector2(t)) <= LOSS_CELLS:
			sum += float(l[1]) * pow(0.5, float(ai.sim.tick - int(l[2])) / _ticks(LOSS_HALF_SEC))
	return minf(LOSS_PULL_MAX, sum * LOSS_PULL)


## Strength of group `g` under its general.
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
		w.body = centres[w.groups[0]]
		for g: int in w.groups:
			free.erase(g)
	while not free.is_empty():
		var picked: Array = _pick(free, centres, targets)
		var g: int = picked[0]
		var t: Vector2i = picked[1]
		free.erase(g)
		if not waves.has(t):
			waves[t] = Wave.new()
			waves[t].body = centres[g]
		waves[t].groups.append(g)
	var out: Dictionary[int, Array] = {}
	for t: Vector2i in waves:
		for g: int in waves[t].groups:
			out[g] = [GroupOrder.Kind.FLANK if ai.flanks(t) else GroupOrder.Kind.ATTACK, t, true]
	return out


## The next group of `free` to send and where: to an attack that is still
## too weak first, else each to the best target.
func _pick(free: Array[int], centres: Dictionary[int, Vector2], targets: Array[Vector2i]) -> Array:
	var best: Array = []
	var best_d: float = INF
	for t: Vector2i in targets:
		var w: Wave = waves.get(t)
		var weak: bool = w != null and (t == ai.enemy_hq_cell()
			or _strength(w) < foe_on_way(w.body, Vector2(t)) * JOIN_ODDS[ai.difficulty])
		for g: int in free:
			var d: float = ai.target_distance(centres[g], t) * _pull(t) + danger(t) + foe_on_way(centres[g], Vector2(t)) * FOE_PULL
			if w != null:
				d += -1000.0 if weak else AiGenerals.CROWD_CELLS * w.groups.size()
			if d < best_d:
				best_d = d
				best = [g, t]
	return best


func _strength(w: Wave) -> float:
	var sum: float = 0.0
	for g: int in w.groups:
		sum += group_strength(g)
	return sum


# --- Defence ------------------------------------------------------------------

## Orders for the groups of `spare` needed at the places under attack.
func defend_orders(spare: Array[int], centres: Dictionary[int, Vector2]) -> Dictionary[int, Array]:
	var out: Dictionary[int, Array] = {}
	var left: Array[int] = spare.duplicate()
	var hq: Vector2 = AiPlayer.cells_of(ai.sim.hq[ai.side]) if ai.sim.hq[ai.side] != null else Vector2.INF
	for p: Vector2 in ai.threatened_places():
		var foe: float = foe_at(p, AiPlayer.THREAT_CELLS)
		var need: float = foe * (DEFEND_HQ_ODDS if p == hq else DEFEND_ODDS)
		left.sort_custom(func(a: int, b: int) -> bool:
			var da: float = centres[a].distance_squared_to(p)
			var db: float = centres[b].distance_squared_to(p)
			return da < db or (da == db and a < b))
		var have: float = 0.0
		var sent: Array[int] = []
		for g: int in left:
			if have >= need:
				break
			sent.append(g)
			have += group_strength(g)
		if p != hq and have < foe * HOPELESS:
			continue
		for g: int in sent:
			left.erase(g)
			out[g] = [GroupOrder.Kind.DEFEND, Vector2i(p.floor()), true]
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
		if u.on_map() and a.under_general(u.id) and not u.retreating:
			out.append(u)
	for e: GroupUnit in ai.sim.world_members(ai.side, g):
		if a.under_general(e.id):
			out.append(e)
	return out
