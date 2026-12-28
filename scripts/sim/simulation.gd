class_name Simulation
extends RefCounted
## Fixed-rate simulation (section 3): 20 ticks per second, driven only by
## commands, all randomness from a seeded PRNG. No nodes, no engine physics.
## A command issued now runs at the start of the next tick.

const TICK_RATE: int = 20
const TICK_SEC: float = 1.0 / TICK_RATE
## Sub-cell steps per cell for unit positions.
const SUBCELL: int = 1024

## Section 9 combat numbers.
const HOLD_ENTER_TICKS: int = 4 * TICK_RATE
const HOLD_LEAVE_TICKS: int = 2 * TICK_RATE
const HOLD_DAMAGE_TAKEN: float = 0.6
const HOLD_RANGE: float = 1.1
## Held in forest or next to a building: a further −20% damage taken.
const COVER_DAMAGE_TAKEN: float = 0.8
## High ground (Peanut 2026-12-09, 3A): shooting down adds this much damage
## and one standard cell (20 m) of range per level of difference, counting at
## most HIGH_GROUND_MAX_LEVELS; shooting up deals LOW_GROUND_DAMAGE.
const HIGH_GROUND_DAMAGE_PER_LEVEL: float = 0.2
const HIGH_GROUND_MAX_LEVELS: int = 2
const LOW_GROUND_DAMAGE: float = 0.8
const HIGH_GROUND_RANGE_M: float = MapScale.STANDARD_METERS_PER_CELL
## A chasing unit re-plans its path at most this often when the target moves.
const CHASE_REPATH_TICKS: int = 10
## Paths searched in the same tick are shared: a unit starting within
## SHARE_START_CELLS of an earlier search's start and heading within
## SHARE_DEST_CELLS of its goal takes that path shifted sideways by the gap
## between the two starts, so units keep their own lanes, and searches only
## the last stretch to its own cell. Where the shifted path is blocked (a
## bridge), it walks onto the path itself SHARE_JOIN_CELLS in and leaves it
## SHARE_JOIN_CELLS before its end. A general ordering 45 units across a
## 384-wide map took seconds with one full search each. Only paths at least
## SHARE_MIN_CELLS long are shared.
const SHARE_START_CELLS: int = 8
const SHARE_DEST_CELLS: int = 12
const SHARE_JOIN_CELLS: int = 8
const SHARE_MIN_CELLS: int = 30
## Direct-fire guns shoot on the move, this much slower; indirect fire
## (mortars, artillery) needs to stand still.
const MOVING_COOLDOWN: float = 1.5
## Hit chance of a direct shot: sure against a target standing still, less
## against one on the move (vehicles more so), and less again from a shooter
## on the move. A miss lands up to MISS_SPREAD_CELLS off the target.
const HIT_MOVING_INFANTRY: float = 0.75
const HIT_MOVING_VEHICLE: float = 0.6
const HIT_SHOOTER_MOVING: float = 0.75
const MISS_SPREAD_CELLS: float = 1.5
## Indirect fire (mortars, artillery, rockets) rolls the same hit chance,
## then flies this fast and lands where it was aimed when it fired, so a
## target that moves off can escape it.
const SHELL_CELLS_PER_SEC: float = 10.0
## A RETURN-stance unit fires for this long after it was last shot at.
const RETURN_FIRE_TICKS: int = 10 * TICK_RATE
## An idle unit shot at by something it cannot shoot back reacts at most
## this often: it advances on an enemy it sees, up to REACT_ADVANCE_CELLS
## past its own range, or else falls back REACT_FALLBACK_CELLS away from the fire.
const REACT_COOLDOWN_TICKS: int = 3 * TICK_RATE
const REACT_ADVANCE_CELLS: float = 8.0
const REACT_FALLBACK_CELLS: float = 5.0
## Body radii (standard cells) for unit separation.
const INFANTRY_RADIUS: float = 0.5
const VEHICLE_RADIUS: float = 0.75
## Organization (starting values, see progress.md). Suppressed below this
## share of max: weapons reload 50% slower and the unit moves 25% slower.
const SUPPRESSED_BELOW: float = 0.5
const SUPPRESSED_COOLDOWN: float = 1.5
const SUPPRESSED_SPEED: float = 0.75
## A routing unit moves at this share of its speed and acts again once
## back to RALLY_AT of max. Without a spawn zone it flees this far from
## whoever broke it.
const ROUT_SPEED: float = 0.5
const RALLY_AT: float = 0.3
const ROUT_FALLBACK_CELLS: int = 10
## Recovery starts this long after the last hit.
const ORG_RECOVER_DELAY_TICKS: int = 4 * TICK_RATE
const ORG_RECOVER_PER_SEC: float = 3.0
const ORG_RECOVER_HELD: float = 1.5
const ORG_RECOVER_FOREST: float = 1.5
const ORG_RECOVER_MOVING: float = 0.5
## Section 6 supply per second: a fixed part by how many points the map has,
## whoever holds them (Peanut, 2026-12-27: 0.7 a minute each), and PER_POINT
## × points held, less the army's upkeep (Upkeep, Peanut 2026-12-27; it took the place of income
## slowing by up to half with the weight on the field).
const SUPPLY_BASE_PER_MAP_POINT: float = 0.7 / 60.0
## The fixed part on a map without points.
const SUPPLY_BASE_NO_POINTS: float = 0.15
const SUPPLY_PER_POINT: float = 0.03
## Pacing (progress.md): every unit moves at 60% of its card speed, and unit
## weapons, support cards and the HQ gun do 70% of their listed damage.
const SPEED_SCALE: float = 0.6
const DAMAGE_SCALE: float = 0.7
## winner while the match runs, and when both sides end level.
const NO_WINNER: int = -1
const DRAW: int = 2
## A 運補車隊 truck pays out one supply per this many cells driven, within
## CONVOY_MIN..CONVOY_MAX.
const CONVOY_CELLS_PER_SUPPLY: float = 10.0
const CONVOY_MIN: int = 1
const CONVOY_MAX: int = 6
## A truck has arrived this close to its HQ's centre (starting value).
const CONVOY_HQ_REACH_CELLS: float = 3.0
## Self-propelled guns and rocket launchers wear down bridges (section 4.4).
const BRIDGE_BREAKERS: Array[StringName] = [&"spg", &"mrl"]
## A 運補車隊 starts and ends this close to the centre of a point the side
## holds (starting value).
const DEPLOY_NEAR_POINT_CELLS: float = 4.0
## Section 7: a retreat gives back half the card's cost.
const RETREAT_REFUND: float = 0.5
## Section 9 搭載: infantry boards once this close to its transport (starting
## value), getting everyone out takes 2 s, and a destroyed transport's
## passengers lose half their health.
const BOARD_RANGE_CELLS: float = 1.5
const UNLOAD_TICKS: int = 2 * TICK_RATE
const WRECKED_CARRIER_LOSS: float = 0.5

## Line-of-fire samples per cell of distance.
const LOS_SAMPLES: int = 4
## Section 10: sight is recomputed every 4 ticks (0.2 s), and at once after a
## unit arrives.
const VISION_TICKS: int = 4
## Out of supply range (SupplyNet): weapons hit at this share (−20%) and
## organization does not come back.
const UNSUPPLIED_FIREPOWER: float = 0.8
## Directions checked for a group's extra supply range.
const SUPPLY_PROBES: int = 8

## Men this close to a building coming down are suppressed this much, and
## what an exploding fuel drum or car does on top of its damage.
const COLLAPSE_SHOCK_M: float = 25.0
const COLLAPSE_SHOCK: float = 60.0
const BURST_PEN: int = 4
const BURST_SUPPRESS: float = 50.0

## change_cells: leave this part of the cell as it is.
const KEEP: int = -1
## Commands about generals and groups rather than unit orders.
const ARMY_COMMANDS: Array[SimCommand.Kind] = [SimCommand.Kind.ASSIGN,
	SimCommand.Kind.GROUP_ORDER, SimCommand.Kind.SET_PLAN, SimCommand.Kind.RELEASE, SimCommand.Kind.GENERAL_SKILL]

## Why a DEPLOY was refused. BAD_UNIT: a deploy order naming a unit type its
## class does not have or its side did not bring, or no such group.
## POINT_FULL: the point already trains as many units as it can (Training).
enum Deploy { OK, NOT_IN_HAND, NO_SUPPLY, OVER_WEIGHT, BAD_PLACE, BAD_UNIT, POINT_FULL }
## How the match was decided (docs/core_redesign.md section 2).
enum End { NONE, HQ_DESTROYED, POINTS, MORALE, TIME }


## One shot fired this tick, for drawing tracers and blasts.
class Shot:
	var side: int
	var from: Vector2i
	var to: Vector2i
	## Blast radius in sub-cells, 0 for a direct hit.
	var splash: int
	## False for a shot that missed.
	var hit: bool = true
	## Fired by a vehicle's gun (the view picks a louder sound); view only.
	var big: bool = false
	## The rounds of the soldiers' world show it too (the 3D view draws those).
	var flown: bool = false


## Indirect fire in the air: lands on `impact` at tick `land_tick`.
class Shell:
	var src: SimUnit
	var impact: Vector2i
	var land_tick: int


## Orders that replace what a squad or vehicle was doing (FIELD_JOB only when
## there is something to do).
const NEW_ORDERS: Array[SimCommand.Kind] = [SimCommand.Kind.MOVE, SimCommand.Kind.ATTACK, SimCommand.Kind.STOP, SimCommand.Kind.HOLD,
	SimCommand.Kind.LOAD, SimCommand.Kind.GARRISON, SimCommand.Kind.BUILD, SimCommand.Kind.BUILD_OBJECT,
	SimCommand.Kind.RETREAT]
## Squads a building has no room for look for another this near it.
const GARRISON_NEAR_M: float = 120.0
## Squads and soldiers take ids from here on, clear of the card units'.
const SQUAD_FIRST_ID: int = 1000000
const SQUAD_SEED_OFFSET: int = 7919
## A squad of at least this many has a machine gunner, and a medic.
const SQUAD_MG_FROM: int = 3
const SQUAD_MEDIC_FROM: int = 4

var map: GameMap
## How many points the setup weight and the fixed income go by: the map's.
## Tests on tiny maps set it to that of a real one.
var economy_points: int = 0
var rng: SimRng
var tick: int = 0
var units: Array[SimUnit] = []
## Squads of individual soldiers (SQUAD_CARDS), in their own world; null
## until the first squad comes in (squad_world).
var soldier_world: SoldierWorld = null
## Where each side last saw enemies it has lost sight of.
var sightings: Sightings = Sightings.new()
## Fire between it and the card units, support shells on it, its ammunition.
var cross_fire: CrossFire
## Squads digging field works.
var squad_works: SquadWorks
## Object blueprints the squads were told to build.
var build_queue: BuildQueue
## Attack-moves, queued moves, arrows and retreats of squads and vehicles.
var world_orders: WorldOrders
## Vehicles driving in column.
var columns: VehicleColumn
## A campaign level runs this match (CrossingLevel): it alone decides who wins,
## there is no score, everybody is in supply, squads blow no bridges, and the
## `locked` squads and vehicles take no orders yet.
var scripted: bool = false
var locked: Dictionary[int, bool] = {}
var _seed: int = 1
## Every command in the order it ran; with the seed this replays the match.
var command_log: Array[SimCommand] = []
## Shots fired and units killed in the last tick.
var shots: Array[Shot] = []
## Indirect fire on its way, oldest first.
var shells: Array[Shell] = []
var deaths: Array[SimUnit] = []
## Units that drove off the field (retreated) in the last tick.
var retreated: Array[SimUnit] = []
## Supply and card cycle per side; deal decks with setup_side.
var sides: Array[SideState] = [SideState.new(), SideState.new()]
## Post-match tallies per side.
var stats: Array[MatchStats] = [MatchStats.new(), MatchStats.new()]
## Fog of war and who sees whom, per side.
var vision: Vision
## Who holds each point of interest and who is taking it.
var points: CapturePoints
## GameMap.Side holding each point of interest (map.pois order), or
## CellGroup.NO_OWNER; the same array as points.owner.
var poi_owner: Array[int] = []
## Units both sides have in training, in the order they were ordered.
var trainings: Array[Training] = []
var last_training_id: int = 0
## Result of each side's last DEPLOY command.
var last_deploy: Array[Deploy] = [Deploy.OK, Deploy.OK]
## GameMap.Side that won, DRAW, or NO_WINNER while the match runs. Once set,
## step() does nothing more.
var winner: int = NO_WINNER
var end_reason: End = End.NONE
## Each side's HQ (a building unit), null when the map has none. Kept after
## it falls, at 0 health.
var hq: Array[SimUnit] = [null, null]
var bridges: Bridges
## Buildings, woods and cover objects that can be brought down.
var scenery: Scenery
## Support cards in play, both sides.
var effects: Array[SupportEffect] = []
## Bumped whenever cells of the map change (bridges, works, terrain), so the
## view knows to redraw the ground.
var map_revision: int = 0
## Section 11 of docs/core_redesign.md: supply spread per side over the
## shared coarse cost map.
var supply: SupplyNet
## Section 4 of docs/core_redesign.md: each side's influence and control.
var influence: InfluenceMap
var _influence_feed: InfluenceFeed = InfluenceFeed.new()
## Sources gathered at the start of the influence map's current period.
var _influence_sources: Array[InfluenceSource] = []
## Sections 2-3 of docs/core_redesign.md: phases, the score.
var battle: Battle
## Sections 5-6: each side's generals and groups (setup_army); null for a side
## playing without generals.
var armies: Array[Army] = [null, null]

var _by_id: Dictionary[int, SimUnit] = {}
var _next_id: int = 1
## Squads and vehicles already counted as lost.
var _fallen: Dictionary[int, bool] = {}
var _pending: Array[SimCommand] = []
## Arrow groups halted this tick (_update_arrows).
var _halted: Dictionary[int, bool] = {}
var _pathfinder: Pathfinder
## This tick's shareable searches: [from, goal, vehicle, path].
var _shared_paths: Array = []
var _shared_tick: int = -1
## Sub-cells per tick for 1 m/s on this map.
var _subcells_per_tick_per_mps: float = 0.0
## A unit arrived since the last sight pass.
var _vision_dirty: bool = true
## Cells of each side's HQ, sources of supply.
var _hq_cells: Array[Array] = [[] as Array[Vector2i], [] as Array[Vector2i]]
## Spawn zone and HQ supply sources, built on first use (supply_sources).
var _home_sources: Array[SupplySource] = []
## Point owners when the last supply pass started; a change starts another.
var _supply_owners: Array[int] = []


func _init(p_map: GameMap, seed_value: int = 1) -> void:
	map = p_map
	economy_points = map.pois.size()
	rng = SimRng.new(seed_value)
	_seed = seed_value
	cross_fire = CrossFire.new(self)
	squad_works = SquadWorks.new(self)
	build_queue = BuildQueue.new(self)
	world_orders = WorldOrders.new(self)
	columns = VehicleColumn.new(self)
	_pathfinder = Pathfinder.new(map)
	_pathfinder.prepare()
	_subcells_per_tick_per_mps = MapScale.meters_to_cells(1.0, map.config.meters_per_cell) * SUBCELL / TICK_RATE * SPEED_SCALE
	vision = Vision.new(map)
	points = CapturePoints.new(map)
	poi_owner = points.owner
	bridges = Bridges.new(map)
	scenery = Scenery.new(map)
	vision.scenery = scenery
	supply = SupplyNet.new(map)
	# Influence and control share supply's coarse cells (section 11).
	influence = InfluenceMap.new(map.width, map.height, map.config.meters_per_cell, supply.costs.factor)
	influence.set_playable(map.playable)
	influence.set_cell_values(InfluenceFeed.cell_values(map))
	influence.supply = supply
	battle = Battle.new(map)
	for g: CellGroup in map.hqs:
		if (_hq_cells[g.owner] as Array).is_empty():
			_hq_cells[g.owner] = g.cells
		if hq[g.owner] == null:
			var h: SimUnit = spawn(UnitType.hq(), g.owner, Vector2i(g.center.floor()))
			h.pos = Vector2i((g.center * SUBCELL).round())
			h.prev_pos = h.pos
			hq[g.owner] = h
	HqDefence.man(self)
	_claim_start_points()
	battle.count_points(self, 0)


## Each side starts holding the map's start_points points nearest its spawn
## zone (河城: its rear high ground and its bridgehead square), with nobody on
## them (Peanut, 2026-12-24: no free squads). Only points nearer its own spawn
## than the enemy's: those on the middle line stay neutral.
func _claim_start_points() -> void:
	for side: int in 2:
		var home: CellGroup = _spawn_zone(side)
		var away: CellGroup = _spawn_zone(1 - side)
		if home == null:
			continue
		var order: Array[int] = []
		for i: int in map.pois.size():
			order.append(i)
		order.sort_custom(func(a: int, b: int) -> bool:
			var da: float = map.pois[a].center.distance_squared_to(home.center)
			var db: float = map.pois[b].center.distance_squared_to(home.center)
			return da < db or (da == db and a < b))
		var claimed: int = 0
		for i: int in order:
			if claimed >= map.config.start_points:
				break
			var c_at: Vector2 = map.pois[i].center
			if away != null and c_at.distance_to(home.center) >= c_at.distance_to(away.center) - 1.0:
				continue
			if poi_owner[i] == CellGroup.NO_OWNER:
				poi_owner[i] = side
				claimed += 1


## Shuffles `deck` (from the seeded PRNG) and deals `side` its opening hand
## and supply; `roster` is what its deploy orders may field (empty: any
## type). Call before the first tick.
func setup_side(side: int, deck: Array[StringName], roster: Dictionary[StringName, Array] = {}) -> void:
	sides[side].setup(deck, map.config.hand_size, map.config.start_supply, rng)
	sides[side].roster = roster.duplicate(true)


## Sets `side` up with these generals (GeneralCatalog ids). Refused (and
## nothing set) unless Army.check passes.
func setup_army(side: int, general_ids: Array[StringName],
		catalog: GeneralCatalog = GeneralCatalog.shared()) -> Army.Setup:
	var err: Army.Setup = Army.check(general_ids, catalog)
	if err == Army.Setup.OK:
		armies[side] = Army.create(side, general_ids, map.config.weight_cap, catalog)
		armies[side].refresh(group_units(), tick)
	return err


func spawn(type: UnitType, side: int, cell: Vector2i) -> SimUnit:
	var u: SimUnit = SimUnit.new()
	u.id = _next_id
	_next_id += 1
	u.type = type
	u.side = side
	u.hp = type.max_hp
	u.org = type.max_org
	u.pos = cell_center(cell)
	u.prev_pos = u.pos
	units.append(u)
	_by_id[u.id] = u
	_vision_dirty = true
	return u


## Sight is worked out again on the next tick (an object finished).
func mark_vision_dirty() -> void:
	_vision_dirty = true


## Null once the unit has died.
func unit(id: int) -> SimUnit:
	return _by_id.get(id)


func issue(cmd: SimCommand) -> void:
	cmd.tick = tick + 1
	_pending.append(cmd)


## Orders of `side` issued but not run yet.
func pending(side: int) -> Array[SimCommand]:
	return _pending.filter(func(c: SimCommand) -> bool: return c.side == side)


func step() -> void:
	if winner != NO_WINNER:
		return
	tick += 1
	var t: int = Time.get_ticks_usec() if profile else 0
	shots.clear()
	deaths.clear()
	retreated.clear()
	for s: int in sides.size():
		_update_cards(s)
	_update_effects()
	Training.update(self)
	# Hold timers tick before new orders, so a hold takes exactly 4 s from the order.
	for u: SimUnit in units:
		_update_hold(u)
		_update_org(u)
		_update_unload(u)
		_update_buffs(u)
		_update_work(u)
	var later: Array[SimCommand] = []
	for cmd: SimCommand in _pending:
		if cmd.tick == tick:
			_run(cmd)
			command_log.append(cmd)
		else:
			later.append(cmd)
	_pending = later
	t = _lap(&"cards+orders", t)
	_update_armies()
	if tick % GeneralRules.LEADER_TICKS == GeneralRules.LEADER_PHASE:
		_update_leaders()
	t = _lap(&"armies+leaders", t)
	for u: SimUnit in units:
		_update_waypoints(u)
		_update_chase(u)
		_update_board(u)
		_update_convoy(u)
	_update_arrows()
	for u: SimUnit in units:
		_move(u)
	_separate()
	_carry()
	t = _lap(&"card units", t)
	if soldier_world != null:
		# Same clock as the match (the armies' tick stamps), made mid-match.
		soldier_world.tick = tick
		soldier_world.step()
		_crush_wire()
		cross_fire.update()
		if tick % TICK_RATE == 0:
			DigIn.update(self)
		squad_works.update()
		build_queue.update()
		world_orders.update()
		columns.update()
	t = _lap(&"soldier world", t)
	ObjectWorks.update(self)
	Recovery.update(self)
	points.update(units, _world_presence())
	t = _lap(&"objects+points", t)
	_update_supply()
	t = _lap(&"supply", t)
	if influence.starts_cycle():
		_influence_sources = _influence_feed.sources(self)
	influence.update(_influence_sources)
	t = _lap(&"influence", t)
	if tick % TICK_RATE == 0:
		_update_battle()
	t = _lap(&"battle", t)
	for b: int in bridges.tick_fuses():
		_break_bridge(b)
	_update_scenery()
	if _vision_dirty or (tick - 1) % VISION_TICKS == 0:
		var eyes: Array[Vision.Eye] = _world_eyes()
		vision.update(units, poi_owner, eyes)
		sightings.update(self, eyes)
		_vision_dirty = false
	t = _lap(&"vision", t)
	_fire()
	_react()
	_remove_gone()
	_record_world_kills()
	_check_end()
	_lap(&"fire+end", t)


## Profiling (measure tools): microseconds per part of step, total and worst.
var profile: bool = false
var profile_us: Dictionary[StringName, int] = {}
var profile_worst_us: Dictionary[StringName, int] = {}


func _lap(part: StringName, since: int) -> int:
	if not profile:
		return 0
	var now: int = Time.get_ticks_usec()
	profile_us[part] = profile_us.get(part, 0) + now - since
	profile_worst_us[part] = maxi(profile_worst_us.get(part, 0), now - since)
	return now


## Group bonuses for this tick (who is in which group, who has settled).
func _update_armies() -> void:
	if armies[0] == null and armies[1] == null:
		return
	var list: Array[GroupUnit] = group_units()
	for a: Army in armies:
		if a != null:
			a.refresh(list, tick)
	ObjectWorks.boost_commands(self)


## Every unit as something a group can hold (Army works on GroupUnits).
func group_units() -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	out.assign(units)
	if soldier_world != null:
		out.append_array(soldier_world.squads)
		out.append_array(soldier_world.vehicles)
	return out


# --- Squads of individual soldiers (core_redesign.md section 10) -------------

## Every infantry card comes in as a squad of soldiers and every ground
## vehicle card as a section of single vehicles (Peanut, 2026-12-21: 1B 2B);
## only aircraft are still card units (SimUnit).

## Whether unit card `id` comes in as a squad of individual soldiers.
static func is_squad_card(id: StringName) -> bool:
	var t: UnitType = UnitType.of(id)
	return t != null and t.kind == UnitType.Kind.INFANTRY


## Whether unit card `id` comes in as a section of single vehicles.
static func is_section_card(id: StringName) -> bool:
	var t: UnitType = UnitType.of(id)
	return t != null and t.kind == UnitType.Kind.ARMOR


## Puts unit card `id` down for `side` on `cell`: a squad, the first vehicle
## of a section (all of them join `g`), or a card unit. Returns the squad,
## the card unit or the section's first vehicle.
func field_card(id: StringName, side: int, cell: Vector2i, g: int = Army.IDLE) -> GroupUnit:
	var members: Array[GroupUnit] = []
	if is_squad_card(id):
		members.append(spawn_squad(UnitType.of(id), side, cell))
	elif is_section_card(id):
		members.append_array(spawn_section(UnitType.of(id), side, cell))
	else:
		var su: SimUnit = spawn(UnitType.of(id), side, cell)
		su.card = id
		members.append(su)
	var a: Army = armies[side]
	if a != null:
		for m: GroupUnit in members:
			a.assign(m, g, tick)
		a.refresh(group_units(), tick)
	return members[0]


## The vehicles of `type` (one per figure) around `cell`, as one section.
func spawn_section(type: UnitType, side: int, cell: Vector2i) -> Array[CombatVehicle]:
	var at: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * map.config.meters_per_cell
	_vision_dirty = true
	return squad_world().add_section(side, at, type.id)


## Vehicles of `side` still on the field.
func vehicles_of(side: int) -> Array[CombatVehicle]:
	var out: Array[CombatVehicle] = []
	if soldier_world == null:
		return out
	for v: CombatVehicle in soldier_world.vehicles:
		if v.side == side and not v.dead:
			out.append(v)
	return out


## The soldiers' world, made on first use (it builds its own cover table and
## path finder, so matches and tests without squads skip that). It shares
## this match's armies and is stepped by it.
func squad_world() -> SoldierWorld:
	if soldier_world == null:
		soldier_world = SoldierWorld.new(map, _seed + SQUAD_SEED_OFFSET, _pathfinder)
		soldier_world.hosted = true
		soldier_world.set_first_id(SQUAD_FIRST_ID)
		soldier_world.armies = armies
		soldier_world.vision = vision
		soldier_world.scenery = scenery
	return soldier_world


## A squad of `type` (one of SQUAD_CARDS) for `side` standing on `cell`:
## as many soldiers as the card has figures, with a machine gunner from
## three and a medic from four.
func spawn_squad(type: UnitType, side: int, cell: Vector2i) -> Squad:
	var at: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * map.config.meters_per_cell
	var n: int = maxi(1, type.figures)
	var rifles: bool = SquadLoadout.is_rifle_card(type.id)
	var sq: Squad = squad_world().add_squad(side, at, n, rifles and n >= SQUAD_MEDIC_FROM, rifles and n >= SQUAD_MG_FROM, type.id)
	SquadLoadout.apply(sq)
	_vision_dirty = true
	return sq


## Squads of `side` still on the field.
func squads_of(side: int) -> Array[Squad]:
	var out: Array[Squad] = []
	if soldier_world == null:
		return out
	for sq: Squad in soldier_world.squads:
		if sq.side == side and sq.is_alive():
			out.append(sq)
	return out


## Breaks the soldiers' world's reference cycles (squads and soldiers point
## at each other); call when the match is dropped.
func dispose() -> void:
	if soldier_world != null:
		soldier_world.dispose()


## Squad `id`, or null.
func squad(id: int) -> Squad:
	if soldier_world == null:
		return null
	return soldier_world.group_unit(id) as Squad


## Squads and vehicles of `side` in group `g` (Army.IDLE for the idle slot).
func world_members(side: int, g: int) -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	var a: Army = armies[side]
	if a == null or soldier_world == null:
		return out
	var list: Array[GroupUnit] = []
	list.append_array(soldier_world.squads)
	list.append_array(soldier_world.vehicles)
	return a.members(g, list)


## Where a squad's formation or a vehicle stands, in cells.
func world_cells(e: GroupUnit) -> Vector2:
	return SquadLeader.pos_of(e) / map.config.meters_per_cell


## A squad or vehicle standing in its side's supply.
func world_supplied(e: GroupUnit) -> bool:
	if scripted:
		return true
	var at: Vector2i = Vector2i(world_cells(e).floor())
	if e is Squad and (e as Squad).housed != null:
		at = (e as Squad).door
	return supply.in_supply(e.side, at) or _in_stretch(e, Vector2(at) + Vector2(0.5, 0.5))


## Squads (not riding) and vehicles as sight sees them.
func _world_eyes() -> Array[Vision.Eye]:
	var out: Array[Vision.Eye] = []
	if soldier_world == null:
		return out
	var mpc: float = map.config.meters_per_cell
	for sq: Squad in soldier_world.squads:
		if sq.riding == null and not sq.is_wiped_out():
			out.append(_eye(sq, sq.center / mpc, true, sq.moving))
	for v: CombatVehicle in soldier_world.vehicles:
		if not v.dead:
			out.append(_eye(v, v.ground_pos() / mpc, false, v.moving))
	return out


## How far squad or vehicle `e` sees from where it is, cells.
func world_sight(e: GroupUnit) -> float:
	return _eye(e, world_cells(e), e is Squad, (e as Squad).moving if e is Squad else (e as CombatVehicle).moving).sight


func _eye(e: GroupUnit, at: Vector2, infantry: bool, moving: bool) -> Vision.Eye:
	var eye: Vision.Eye = Vision.Eye.new()
	eye.id = e.id
	eye.side = e.side
	eye.pos = at
	eye.cell = Vector2i(clampi(floori(at.x), 0, map.width - 1), clampi(floori(at.y), 0, map.height - 1))
	eye.infantry = infantry
	eye.recon = FormationBonus.role_of(e.type) == FormationBonus.Role.RECON
	eye.moving = moving
	eye.flash = tick - e.fired_tick <= roundi(Vision.FLASH_SEC * TICK_RATE)
	eye.mods = e.mods
	var m: float = e.type.vision_m * Vision.VISION_SCALE * e.mods.mult(UnitMods.Stat.VISION)
	if not moving:
		m *= e.mods.mult(UnitMods.Stat.VISION_STILL)
	if map.terrain_at(eye.cell) == Terrain.Type.FOREST:
		m *= e.mods.mult(UnitMods.Stat.VISION_FOREST)
	eye.sight = MapScale.meters_to_cells(m + Vision.HEIGHT_BONUS_M * map.elevation_at(eye.cell), map.config.meters_per_cell)
	return eye


## Sight of `side`'s recon squads and vehicles.
func recon_eyes(side: int) -> Array[Vision.Eye]:
	return _world_eyes().filter(func(e: Vision.Eye) -> bool: return e.side == side and e.recon)


## Where squads (not riding, not broken) and vehicles stand for the capture
## points: (x, y) in cells and the side.
func _world_presence() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if soldier_world == null:
		return out
	var mpc: float = map.config.meters_per_cell
	for sq: Squad in soldier_world.squads:
		if sq.riding == null and not sq.is_wiped_out() and SquadLeader.average_morale(sq) >= SoldierRules.MORALE_BREAK:
			out.append(Vector3(sq.center.x / mpc, sq.center.y / mpc, sq.side))
	for v: CombatVehicle in soldier_world.vehicles:
		if not v.dead:
			out.append(Vector3(v.pos.x / mpc, v.pos.y / mpc, v.side))
	return out


## Squads of `mine` go into the building on `cell`, the nearest one first, and
## the rest into the open ones closest to it within GARRISON_NEAR_M; whoever
## finds none, and vehicles, move there.
func _garrison(mine: Array[GroupUnit], cell: Vector2i) -> void:
	var w: SoldierWorld = soldier_world
	var b: Scenery.Building = Garrison.house_at(w, cell)
	var others: PackedInt32Array = PackedInt32Array()
	var squads: Array[Squad] = []
	for e: GroupUnit in mine:
		if b != null and e is Squad:
			squads.append(e as Squad)
			(e as Squad).house_target = null
		else:
			others.append(e.id)
	if b != null:
		var at: Vector2 = Garrison.middle(w, b)
		squads.sort_custom(func(p: Squad, q: Squad) -> bool:
			var dp: float = p.anchor.distance_squared_to(at)
			var dq: float = q.anchor.distance_squared_to(at)
			return dp < dq or (dp == dq and p.id < q.id))
		for sq: Squad in squads:
			var into: Scenery.Building = b if Garrison.open_to(w, sq, b) else Garrison.nearest_open(w, sq, at, GARRISON_NEAR_M)
			if into == null or not w.command_garrison(sq.side, sq.id, into):
				others.append(sq.id)
	if not others.is_empty():
		_run_world(SimCommand.move(mine[0].side, others, cell))


## The player's orders to squads and vehicles among `cmd.unit_ids` (each
## is taken over from its general); card units are left to _run. Several
## moving to one cell spread out across the way, GROUP_LINE_SPACING_M apart.
## Retreating ones take no orders.
func _run_world(cmd: SimCommand) -> void:
	var w: SoldierWorld = soldier_world
	var mine: Array[GroupUnit] = []
	for id: int in cmd.unit_ids:
		var e: GroupUnit = w.group_unit(id)
		if e != null and e.side == cmd.side and e.is_alive() and not world_orders.retreating(id) and not locked.has(id):
			mine.append(e)
	if mine.is_empty():
		return
	var mpc: float = map.config.meters_per_cell
	var queued: bool = cmd.kind == SimCommand.Kind.MOVE and cmd.queued
	if cmd.kind != SimCommand.Kind.BUILD and cmd.kind != SimCommand.Kind.FIELD_JOB and not queued:
		for e: GroupUnit in mine:
			squad_works.cancel(e.id)
	if cmd.kind in NEW_ORDERS and not queued:
		for e: GroupUnit in mine:
			world_orders.cancel(e)
			build_queue.cancel(e.id)
	match cmd.kind:
		SimCommand.Kind.BUILD:
			if not FieldWorks.is_buildable_kind(cmd.works) or not map.in_bounds(cmd.target):
				return
			var cells: Array[Vector2i] = [cmd.target]
			if FieldWorks.is_line_kind(cmd.works) and map.in_bounds(cmd.target2):
				cells = works_line(cmd.target, cmd.target2)
			var squads: Array[Squad] = []
			for e: GroupUnit in mine:
				if e is Squad:
					squads.append(e as Squad)
					w.order_halt(e)
					Garrison.leave(w, e as Squad)
					_take_world(e)
			squad_works.order(squads, cmd.works, cells)
		SimCommand.Kind.MOVE, SimCommand.Kind.ATTACK:
			var to: Vector2 = (Vector2(cmd.target) + Vector2(0.5, 0.5)) * mpc
			if cmd.kind == SimCommand.Kind.ATTACK:
				var t: GroupUnit = any_unit(cmd.target_unit)
				if t == null:
					return
				to = world_cells(t) * mpc if not (t is SimUnit) else Vision.at_of(t as SimUnit) * mpc
			if not cmd.line:
				mine = columns.take_move(mine, to, queued)
				if mine.is_empty():
					return
			if cmd.line:
				for e: GroupUnit in mine:
					columns.leave(e.id)
				world_orders.move_line(mine, to, (Vector2(cmd.target2) + Vector2(0.5, 0.5)) * mpc, queued, cmd.attack_move)
				return
			var from: Vector2 = Vector2.ZERO
			for e: GroupUnit in mine:
				from += world_orders.last_stop(e) if queued else SquadLeader.pos_of(e)
			from /= mine.size()
			var across: Vector2 = (to - from).orthogonal().normalized() if to != from else Vector2.DOWN
			for i: int in mine.size():
				var off: float = (i - (mine.size() - 1) * 0.5) * SoldierRules.GROUP_LINE_SPACING_M
				world_orders.move(mine[i], to + across * off, queued, cmd.attack_move or cmd.arrow)
			if cmd.arrow:
				world_orders.together(mine)
		SimCommand.Kind.RETREAT:
			for e: GroupUnit in mine:
				columns.leave(e.id)
				world_orders.retreat(e)
		SimCommand.Kind.FIELD_JOB:
			for e: GroupUnit in mine:
				if e is Squad and squad_works.start(e as Squad):
					world_orders.cancel(e)
					build_queue.cancel(e.id)
					_take_world(e)
		SimCommand.Kind.STOP, SimCommand.Kind.HOLD:
			for e: GroupUnit in mine:
				columns.halt(e.id)
				w.order_halt(e)
				if e is Squad and (e as Squad).housed != null:
					_take_world(e)
				else:
					w.command_move(cmd.side, e.id, SquadLeader.pos_of(e))
				if armies[e.side] != null:
					armies[e.side].stay(e.id)
		SimCommand.Kind.VEHICLE_COLUMN:
			if cmd.stance > 0:
				columns.form(mine)
			else:
				for e: GroupUnit in mine:
					columns.leave(e.id)
		SimCommand.Kind.GARRISON:
			_garrison(mine, cmd.target)
		SimCommand.Kind.LOAD:
			for e: GroupUnit in mine:
				w.command_board(cmd.side, e.id, cmd.target_unit)
		SimCommand.Kind.UNLOAD:
			for e: GroupUnit in mine:
				if e is CombatVehicle:
					w.order_unload(e as CombatVehicle)
				elif (e as Squad).housed != null:
					w.command_move(cmd.side, e.id, Garrison.door_m(w, e as Squad))
		SimCommand.Kind.SQUAD_POSTURE:
			for e: GroupUnit in mine:
				w.command_posture(cmd.side, e.id, cmd.stance as Squad.Posture)
		SimCommand.Kind.SQUAD_FORMATION:
			for e: GroupUnit in mine:
				w.command_formation(cmd.side, e.id, cmd.stance as Squad.Shape)


## The player's order takes `e` over from its general.
func _take_world(e: GroupUnit) -> void:
	if armies[e.side] != null:
		armies[e.side].take_over(e.id)


## Card unit, squad or vehicle `id`, or null.
func any_unit(id: int) -> GroupUnit:
	var u: SimUnit = unit(id)
	return u if u != null else world_unit(id)


## Squad or vehicle `id` of the soldiers' world, or null.
func world_unit(id: int) -> GroupUnit:
	return soldier_world.group_unit(id) if soldier_world != null else null


## Live units of `side` in group `g` (Army.IDLE for the idle slot).
func group_members(side: int, g: int) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	var a: Army = armies[side]
	if a == null:
		return out
	for u: SimUnit in units:
		if a.eligible(u) and a.group(u.id) == g:
			out.append(u)
	return out


## Once a second each general leads its group and writes its reports.
func _update_leaders() -> void:
	for a: Army in armies:
		if a != null:
			Rejoin.update(self, a)
			GroupLeader.think(self, a)


## Once a second: match stats and the score.
func _update_battle() -> void:
	if scripted:
		return
	for side: int in stats.size():
		stats[side].peak_points = maxi(stats[side].peak_points, points.held_by(side))
	battle.update(self)
	if battle.phase(tick) != Battle.Phase.DEPLOY:
		_record_control()


## Dead unit `u` for the group records: a loss for its group, a kill for
## the group of whoever shot it last (support strikes credit nobody).
func _record_kill(u: GroupUnit) -> void:
	var a: Army = armies[u.side]
	if a != null and a.group(u.id) != Army.IDLE:
		a.records[a.group(u.id)].losses += 1
	var by: int = (u as SimUnit).attacker_id if u is SimUnit else 0
	by = by if by != 0 else u.hurt_by
	var killer: StringName = _killer_type(by, 1 - u.side)
	stats[u.side].note_lost(u.type.id, killer)
	stats[1 - u.side].note_kill(killer)
	var ka: Army = armies[1 - u.side]
	if ka != null and ka.group(by) != Army.IDLE:
		ka.records[ka.group(by)].kills += 1


## Unit type of `side`'s unit `id` for the loss table; MatchStats.OTHER for
## support fire, buildings, objects and anything else.
func _killer_type(id: int, side: int) -> StringName:
	if id == 0:
		return MatchStats.OTHER
	var e: GroupUnit = world_unit(id)
	if e == null:
		e = unit(id)
	if e == null or e.side != side or e.type.structure:
		return MatchStats.OTHER
	return e.type.id


## Records squads with nobody left standing and platoons whose last vehicle
## was destroyed, once each: one unit is one card, as in MatchStats.deployed.
func _record_world_kills() -> void:
	if soldier_world == null:
		return
	for sq: Squad in soldier_world.squads:
		if not _fallen.has(sq.id) and sq.is_wiped_out():
			_fallen[sq.id] = true
			_record_kill(sq)
	var hit: Dictionary[int, CombatVehicle] = {}
	for v: CombatVehicle in soldier_world.vehicles:
		if v.dead and not _fallen.has(v.id):
			_fallen[v.id] = true
			hit[v.section_key()] = v
	for v: CombatVehicle in soldier_world.vehicles if not hit.is_empty() else [] as Array[CombatVehicle]:
		if not v.dead:
			hit.erase(v.section_key())
	for key: int in hit:
		_record_kill(hit[key])


## A second of control time for each group whose centre stands on ground
## its side controls.
func _record_control() -> void:
	for a: Army in armies:
		if a == null:
			continue
		var sum: Array[Vector2] = []
		sum.resize(a.group_count())
		sum.fill(Vector2.ZERO)
		var n: PackedInt32Array = PackedInt32Array()
		n.resize(a.group_count())
		for u: SimUnit in units:
			var g: int = a.group(u.id) if u.side == a.side else Army.IDLE
			if g != Army.IDLE and u.on_map() and u.is_alive():
				sum[g] += Vector2(u.pos) / SUBCELL
				n[g] += 1
		for g: int in a.group_count():
			for e: GroupUnit in world_members(a.side, g):
				sum[g] += world_cells(e)
				n[g] += 1
		for g: int in a.group_count():
			if n[g] > 0 and influence.controller_at(Vector2i((sum[g] / n[g]).floor())) == a.side:
				a.records[g].control_sec += 1


## Section 2 of docs/core_redesign.md: an HQ destroyed ends
## it at once; so does winning on the score (VictoryScore);
## when time runs out the score decides, then HQ health left, else a draw.
func _check_end() -> void:
	if scripted:
		return
	var lost: Array[bool] = [hq[0] != null and hq_hp(0) <= 0.0, hq[1] != null and hq_hp(1) <= 0.0]
	if lost[0] or lost[1]:
		end_reason = End.HQ_DESTROYED
		winner = DRAW if lost[0] and lost[1] else (1 if lost[0] else 0)
	elif battle.won != VictoryScore.NO_SIDE:
		end_reason = End.POINTS if battle.score.mode == VictoryScore.Mode.FRONT else End.MORALE
		winner = battle.won
	elif map.config.time_limit_sec > 0 and tick >= map.config.time_limit_sec * TICK_RATE:
		end_reason = End.TIME
		winner = _leader()
	if winner != NO_WINNER:
		battle.close(self)


func _leader() -> int:
	var lead: float = battle.score.lead(0)
	if lead != 0.0:
		return 0 if lead > 0.0 else 1
	if hq_hp(0) != hq_hp(1):
		return 0 if hq_hp(0) > hq_hp(1) else 1
	return DRAW


## Match phase now (deployment, engagement).
func phase() -> Battle.Phase:
	return battle.phase(tick)


## Health left on `side`'s HQ, 0 when it has none.
func hq_hp(side: int) -> float:
	return maxf(0.0, hq[side].hp) if hq[side] != null else 0.0


## Seconds left before the time limit, or -1 for none.
func time_left_sec() -> float:
	if map.config.time_limit_sec <= 0:
		return -1.0
	return maxf(0.0, map.config.time_limit_sec - float(tick) / TICK_RATE)


## Cells per second `u` covers on plain ground at this map's scale.
func cells_per_sec(u: SimUnit) -> float:
	return MapScale.meters_to_cells(speed_mps(u), map.config.meters_per_cell) * SPEED_SCALE


## Top speed of `u` with its group's bonuses.
func speed_mps(u: SimUnit) -> float:
	return u.type.speed_mps * u.mods.mult(UnitMods.Stat.SPEED)


## Standard cells (20 m, the doc's unit for ranges and radii) on this map.
## Every *_CELLS distance about units here is in standard cells and goes
## through this, so it keeps its length in metres on any map; SHARE_* (paths)
## and CONVOY_CELLS_PER_SUPPLY (pay for a route) count cells of the map.
func std_cells(cells: float) -> float:
	return map.std_cells(cells)


func find_path(from: Vector2i, to: Vector2i, vehicle: bool) -> Array[Vector2i]:
	return _pathfinder.find_path(from, to, vehicle)


## Range of `u` against `t` in cells: group bonuses, hold position +10%, +1
## cell per level of high ground (at most 2), infantry in an MG nest +20%.
func range_cells(u: SimUnit, t: SimUnit) -> float:
	var r: float = MapScale.meters_to_cells(u.type.weapon.range_m, map.config.meters_per_cell) * u.mods.mult(UnitMods.Stat.RANGE)
	if u.is_held():
		r *= HOLD_RANGE
	if u.type.kind == UnitType.Kind.INFANTRY and map.works_at(u.cell()) == Works.Type.MG_NEST:
		r *= FieldWorks.MG_NEST_RANGE
	r += height_edge(u, t) * MapScale.meters_to_cells(HIGH_GROUND_RANGE_M, map.config.meters_per_cell)
	return r


## Levels `u` stands above `t`, 0..HIGH_GROUND_MAX_LEVELS (0 when level or below).
func height_edge(u: SimUnit, t: SimUnit) -> int:
	return clampi(map.elevation_at(u.cell()) - map.elevation_at(t.cell()), 0, HIGH_GROUND_MAX_LEVELS)


func in_range(u: SimUnit, t: SimUnit) -> bool:
	var r: float = range_cells(u, t) * SUBCELL
	return float((t.pos - u.pos).length_squared()) <= r * r


## The cells an HQ stands on, all over its site (HqSite); none for any other
## unit.
func hq_cells(u: SimUnit) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	return _hq_cells[u.side] if u == hq[u.side] else none


## How far `u` is from `at`, in cells: an HQ from the nearest part of its site.
func cells_to(u: SimUnit, at: Vector2) -> float:
	var d: float = (Vector2(u.pos) / SUBCELL).distance_to(at)
	for c: Vector2i in hq_cells(u):
		d = minf(d, (Vector2(c) + Vector2(0.5, 0.5)).distance_to(at))
	return d


## In range with a clear line of fire.
func can_hit(u: SimUnit, t: SimUnit) -> bool:
	return in_range(u, t) and line_of_fire(u, t)


## Direct fire cannot pass through forest, buildings or HQs; the cells the
## two units stand on do not count, nor the HQ block when an HQ shoots or is
## shot at. Indirect weapons lob over them.
func line_of_fire(u: SimUnit, t: SimUnit) -> bool:
	if u.type.weapon != null and u.type.weapon.indirect:
		return true
	var a: Vector2 = Vector2(u.pos) / SUBCELL
	var d: Vector2 = Vector2(t.pos) / SUBCELL - a
	var n: int = ceili(d.length() * LOS_SAMPLES)
	var from_cell: Vector2i = u.cell()
	var to_cell: Vector2i = t.cell()
	var skip_hq: bool = u.type.structure or t.type.structure
	for k: int in range(1, n):
		var c: Vector2i = Vector2i((a + d * (float(k) / n)).floor())
		if c == from_cell or c == to_cell:
			continue
		if skip_hq and map.terrain_at(c) == Terrain.Type.HQ:
			continue
		if Terrain.BLOCKS_SIGHT[map.terrain_at(c)]:
			return false
	return true


## Share of `u`'s shots that get through `t`'s armour, 0..1.
func pen_factor(u: SimUnit, t: SimUnit) -> float:
	return Weapon.pen_factor(u.type.weapon.penetration, t.type.armor)


## Damage one shot of `u` deals to `t` before `t`'s own reductions; a
## formation that has lost figures hits for less.
func shot_damage(u: SimUnit, t: SimUnit) -> float:
	var dmg: float = u.type.weapon.damage * DAMAGE_SCALE * firepower(u) * pen_factor(u, t)
	var eu: int = map.elevation_at(u.cell())
	var et: int = map.elevation_at(t.cell())
	if eu > et:
		dmg *= 1.0 + HIGH_GROUND_DAMAGE_PER_LEVEL * height_edge(u, t)
	elif eu < et:
		dmg *= LOW_GROUND_DAMAGE
	if t.type.kind == UnitType.Kind.INFANTRY:
		dmg *= u.mods.mult(UnitMods.Stat.DAMAGE_VS_INFANTRY)
	if t.routing:
		dmg *= u.mods.mult(UnitMods.Stat.DAMAGE_VS_ROUTING)
	if t.type.structure:
		dmg *= u.mods.mult(UnitMods.Stat.DAMAGE_VS_STRUCTURE)
	return dmg * GeneralSkills.ambush_mult(u, tick)


## Fraction of incoming damage `t` takes: holding position (more in cover)
## or infantry in a trench, whichever is better (they do not stack), then its
## group's bonuses (in the open too).
func damage_taken(t: SimUnit) -> float:
	var m: float = 1.0
	if t.is_held():
		m = HOLD_DAMAGE_TAKEN
		if _in_cover(t.cell()):
			m *= COVER_DAMAGE_TAKEN
	if t.type.kind == UnitType.Kind.INFANTRY and t.on_map() and map.works_at(t.cell()) == Works.Type.TRENCH:
		m = minf(m, FieldWorks.TRENCH_DAMAGE_TAKEN)
	m *= t.mods.mult(UnitMods.Stat.DAMAGE_TAKEN)
	if t.is_blueprint():
		m *= FieldObject.BLUEPRINT_DAMAGE_TAKEN
	if t.on_map() and in_open(t.cell()):
		m *= t.mods.mult(UnitMods.Stat.DAMAGE_TAKEN_OPEN)
	return m


## Open ground: not forest, not next to a building, no field works.
func in_open(c: Vector2i) -> bool:
	return not _in_cover(c) and map.works_at(c) == Works.Type.NONE


## Changes whenever any unit's position, orders or health differ, or any
## side's supply or cards; for replay checks.
func state_hash() -> int:
	var parts: Array = [tick, rng.state, battle.hash_parts(), points.owner, points.taker, points.progress, points.presence, winner,
		bridges.hp, bridges.broken, bridges.fuses, scenery.hash_parts(), map.works, map.works_hp, influence.hash_parts(), supply.hash_parts(),
		squad_works.hash_parts(), build_queue.hash_parts(), world_orders.hash_parts()]
	for s: SideState in sides:
		parts.append_array([s.supply, s.deck, s.hand, s.cooldowns])
	for e: SupportEffect in effects:
		parts.append_array(e.hash_parts())
	for st: MatchStats in stats:
		parts.append_array(st.hash_parts())
	for a: Army in armies:
		if a != null:
			parts.append_array(a.hash_parts())
	for t: Training in trainings:
		parts.append_array(t.hash_parts())
	for sh: Shell in shells:
		parts.append_array([sh.src.id, sh.impact, sh.land_tick])
	for u: SimUnit in units:
		parts.append_array([u.id, u.side, u.pos, u.path_index, u.path, u.hp, u.org, u.routing, u.hold, u.target_id,
			u.retreating, u.carrier_id, u.board_id, u.unload_ticks, u.convoy_goal, u.convoy_cells, u.aps_ticks,
			u.boost_ticks, u.shield, u.work, u.work_ticks, u.works_queue, u.works_kind, u.convoy_route, u.stance,
			u.attack_move, u.waypoints, u.attacked_tick, u.react_tick, u.arrow_group, u.speed_cap_mps, u.rapid_ticks, u.tired_ticks,
			u.build_left, u.dismantled, u.ambush_armed, u.ambush_tick])
	if soldier_world != null:
		parts.append(soldier_world.state_hash())
	parts.append_array(columns.hash_parts())
	if bridges.staged != null:
		parts.append(bridges.staged.done_sec)
	return hash(parts)


# --- Cards and supply -------------------------------------------------------

## Weight of everything `side` has on the field, passengers included.
func field_weight(side: int) -> int:
	var w: int = 0
	for u: SimUnit in units:
		if u.side == side:
			w += unit_weight(u)
	if soldier_world == null:
		return w
	var a: Army = armies[side]
	for sq: Squad in soldier_world.squads:
		if sq.side == side and sq.is_alive():
			w += a.unit_weight(sq) if a != null else sq.base_weight()
	for v: CombatVehicle in soldier_world.vehicles:
		if v.side == side and not v.dead:
			w += a.unit_weight(v) if a != null else v.base_weight()
	return w


## Weight `side` has on the field and in training: what the map's cap limits.
## Only what is on the field costs upkeep (supply_rate).
func committed_weight(side: int) -> int:
	return field_weight(side) + Training.weight_of(self, side)


## A unit's weight against the cap: its card's, plus what the generals add.
func unit_weight(u: SimUnit) -> int:
	return armies[u.side].unit_weight(u) if armies[u.side] != null else u.type.weight


func points_held(side: int) -> int:
	return poi_owner.count(side)


## The part of the income both sides get whatever they hold.
func supply_base() -> float:
	return SUPPLY_BASE_PER_MAP_POINT * economy_points if economy_points > 0 else SUPPLY_BASE_NO_POINTS


## Section 6: supply per second coming in, before upkeep.
func supply_income(side: int) -> float:
	return supply_base() + SUPPLY_PER_POINT * points_held(side)


## Supply per second after the army's upkeep; may be negative.
func supply_rate(side: int) -> float:
	return supply_income(side) - Upkeep.of_side(self, side) / 60.0


## Nothing in store and upkeep above income: no ammunition and no wounded
## back on their feet until that changes. Nobody is disbanded.
func is_broke(side: int) -> bool:
	return not scripted and sides[side].supply <= 0.0 and supply_rate(side) < 0.0


## Whether `side` could play the card in hand slot `slot` at `cell` now.
## A support card must suit its aim (Card.Aim); 運補車隊 also needs `cell2`,
## another point the side holds or its HQ, unless it is left at (-1, -1) to
## check the start only. A deploy order is always at hand (`slot` does not
## matter) and is checked for `unit_type` joining
## `group` (DeployOrder); with no type yet, only its supply and that a foot
## unit could be trained at `cell` (Training.check_place).
func can_deploy(side: int, slot: int, card: StringName, cell: Vector2i, cell2: Vector2i = Vector2i(-1, -1),
		unit_type: StringName = &"", group: int = Army.IDLE) -> Deploy:
	var s: SideState = sides[side]
	if Card.is_deploy(card):
		return _can_deploy_order(side, card, cell, unit_type, group)
	if card == SideState.EMPTY or slot < 0 or slot >= s.hand.size() or s.hand[slot] != card:
		return Deploy.NOT_IN_HAND
	if s.supply < support_cost(side, card):
		return Deploy.NO_SUPPLY
	if not Card.is_unit(card):
		if not Support.can_aim(self, side, card, cell):
			return Deploy.BAD_PLACE
		if card == &"supply_convoy" and cell2 != Vector2i(-1, -1) and convoy_goal_at(side, cell, cell2) == SimUnit.NOT_CONVOY:
			return Deploy.BAD_PLACE
		if card == &"airborne_reinforce" and committed_weight(side) + SkillPlay.airborne_weight() > map.config.weight_cap:
			return Deploy.OVER_WEIGHT
		return Deploy.OK
	if committed_weight(side) + Card.weight(card) > map.config.weight_cap:
		return Deploy.OVER_WEIGHT
	if not deploy_cell_ok(side, cell, UnitType.of(card).vehicle):
		return Deploy.BAD_PLACE
	return Deploy.OK


func _can_deploy_order(side: int, card: StringName, cell: Vector2i, unit_type: StringName, group: int) -> Deploy:
	var a: Army = armies[side]
	var g: int = group if a != null and a.valid_group(group) else Army.IDLE
	if group != Army.IDLE and g == Army.IDLE:
		return Deploy.BAD_UNIT
	if sides[side].supply < DeployOrder.cost(card, a):
		return Deploy.NO_SUPPLY
	if unit_type == &"":
		return Training.check_place(self, side, cell, false)
	if not DeployOrder.choices(card, a, g, sides[side].roster).has(unit_type):
		return Deploy.BAD_UNIT
	var t: UnitType = UnitType.of(unit_type)
	var w: int = a.weight_of(t) if a != null else t.weight
	if committed_weight(side) + w > map.config.weight_cap:
		return Deploy.OVER_WEIGHT
	return Training.check_place(self, side, cell, t.vehicle)


## Supply support card `card` costs: a buff card also pays what the side's
## generals add (手續繁多), at least 1.
func support_cost(side: int, card: StringName) -> int:
	var c: int = Card.cost(card)
	var a: Army = armies[side]
	if a == null or not Card.is_buff(card):
		return c
	var extra: int = a.card_cost_delta()
	return maxi(1, c + extra) if extra != 0 else c


## Unit cards (tests and scripts; decks have deploy orders, which follow
## Training): inside the side's own spawn zone or control zone, or next to
## one of its built field camps (野戰營地), on ground the unit can stand on.
func deploy_cell_ok(side: int, cell: Vector2i, vehicle: bool) -> bool:
	if not Movement.passable(map, cell, vehicle):
		return false
	return map.terrain_at(cell) == _spawn_terrain(side) or in_own_zone(side, cell) \
		or ObjectWorks.near_camp(self, side, cell)


## Section 11: whether `cell` lies in `side`'s control zone (controlled for
## 20 s, linked to its supply).
func in_own_zone(side: int, cell: Vector2i) -> bool:
	return map.in_bounds(cell) and influence.zone_at(side, cell) == InfluenceMap.Zone.OWN


## Section 11: where `side` may place an object blueprint: playable ground in its own control zone or spawn zone.
func blueprint_cell_ok(side: int, cell: Vector2i) -> bool:
	if not map.in_bounds(cell) or map.playable[map.index_of(cell)] != 1:
		return false
	return map.terrain_at(cell) == _spawn_terrain(side) or in_own_zone(side, cell)


## Section 11: reinforcements (replacing lost men) only reach a unit standing
## in its side's supply range. Nothing reinforces units yet; this is the
## rule for when something does.
func can_reinforce(u: SimUnit) -> bool:
	return supply.in_supply(u.side, u.cell())


static func _spawn_terrain(side: int) -> int:
	return Terrain.Type.PLAYER_SPAWN if side == GameMap.Side.PLAYER else Terrain.Type.ENEMY_SPAWN


func _spawn_zone(side: int) -> CellGroup:
	return map.player_spawn if side == GameMap.Side.PLAYER else map.enemy_spawn


## Supply and cooldowns, once per tick.
func _update_cards(side: int) -> void:
	var s: SideState = sides[side]
	s.gain(supply_rate(side) * TICK_SEC, map.config.supply_cap)
	s.tick_cooldowns()


## Support cards in play; a finished one goes back to the bottom of the deck.
func _update_effects() -> void:
	var still: Array[SupportEffect] = []
	for e: SupportEffect in effects:
		if Support.update(self, e):
			if not e.skill:
				sides[e.side].return_card(e.card)
		else:
			still.append(e)
	effects = still


## BUILD_OBJECT: pays for the blueprint, puts it down and sends its builders;
## nothing happens when ObjectWorks.can_order says no.
func _run_build_object(cmd: SimCommand) -> void:
	if ObjectWorks.can_order(self, cmd.side, cmd.unit_ids, cmd.object_id, cmd.target) != Deploy.OK:
		return
	var cost: int = FieldObject.cost(cmd.object_id)
	sides[cmd.side].supply -= cost
	stats[cmd.side].supply_spent += cost
	var crew: PackedInt32Array = ObjectWorks.builders(self, cmd.side, cmd.unit_ids, cmd.target)
	var b: SimUnit = ObjectWorks.place(self, cmd.side, cmd.object_id, cmd.target)
	var taken: Array[Vector2i] = []
	for id: int in crew:
		var sq: Squad = squad(id)
		if sq != null:
			if not build_queue.busy(id):
				squad_works.cancel(id)
				world_orders.cancel(sq)
				soldier_world.order_halt(sq)
				Garrison.leave(soldier_world, sq)
			_take_world(sq)
			build_queue.add(sq, b)
			continue
		var one: PackedInt32Array = PackedInt32Array([id])
		var post: Vector2i = ObjectWorks.post_for(self, id, cmd.target, taken)
		if post.x < 0:
			_run(SimCommand.stop(cmd.side, one))
		else:
			taken.append(post)
			_run(SimCommand.move(cmd.side, one, post))


func _run_deploy(cmd: SimCommand) -> void:
	var r: Deploy = can_deploy(cmd.side, cmd.slot, cmd.card, cmd.target, cmd.target2, cmd.unit_type, cmd.group)
	if r == Deploy.OK and cmd.card == &"supply_convoy" and cmd.target2 == Vector2i(-1, -1):
		r = Deploy.BAD_PLACE
	if r == Deploy.OK and Card.is_deploy(cmd.card) and cmd.unit_type == &"":
		r = Deploy.BAD_UNIT
	last_deploy[cmd.side] = r
	if r != Deploy.OK:
		return
	if Card.is_deploy(cmd.card):
		_run_deploy_order(cmd)
		return
	var s: SideState = sides[cmd.side]
	var cost: int = support_cost(cmd.side, cmd.card)
	s.play(cmd.slot)
	s.supply -= cost
	stats[cmd.side].cards_played += 1
	stats[cmd.side].supply_spent += cost
	if Card.is_unit(cmd.card) or cmd.card == &"supply_convoy":
		stats[cmd.side].note_deployed(&"supply_truck" if cmd.card == &"supply_convoy" else UnitType.of(cmd.card).id)
	if Card.is_unit(cmd.card):
		var u: SimUnit = spawn(UnitType.of(cmd.card), cmd.side, cmd.target)
		u.card = cmd.card
		# Card cycle (Peanut, 2026-10-23): the card cools down from the moment
		# it is played, so the same card can be played again while its first
		# unit still lives; weight and supply are the only limits.
		s.start_cooldown(cmd.card, roundi(Card.cooldown_sec(cmd.card) * TICK_RATE))
	elif cmd.card == &"supply_convoy":
		var t: SimUnit = spawn(UnitType.supply_truck(), cmd.side, cmd.target)
		t.card = cmd.card
		t.convoy_from = near_own_point(cmd.side, cmd.target)
		t.convoy_goal = convoy_goal_at(cmd.side, cmd.target, cmd.target2)
	else:
		var e: SupportEffect = Support.play(self, cmd.side, cmd.card, cmd.target, cmd.target2)
		if e != null:
			effects.append(e)
		else:
			s.return_card(cmd.card)


## A deploy order (already checked): pays and starts training the unit (Training), which joins the named group when it
## comes in. The unit carries its type's card id, so it is worth (and
## refunds) what that unit card costs.
func _run_deploy_order(cmd: SimCommand) -> void:
	var s: SideState = sides[cmd.side]
	var a: Army = armies[cmd.side]
	var g: int = cmd.group if a != null and a.valid_group(cmd.group) else Army.IDLE
	var paid: int = DeployOrder.cost(cmd.card, a)
	s.supply -= paid
	stats[cmd.side].cards_played += 1
	stats[cmd.side].supply_spent += paid
	var t: UnitType = UnitType.of(cmd.unit_type)
	_open_group(cmd.side, g)
	Training.start(self, cmd, g, paid, a.weight_of(t) if a != null else t.weight)


# --- 運補車隊 ------------------------------------------------------------------

## Index of a point `side` holds whose centre is within deploy reach of
## `cell`, the nearest one; -1 for none.
func near_own_point(side: int, cell: Vector2i) -> int:
	var at: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
	var best: int = -1
	var best_d: float = std_cells(DEPLOY_NEAR_POINT_CELLS)
	for i: int in map.pois.size():
		var d: float = at.distance_to(map.pois[i].center)
		if poi_owner[i] == side and d <= best_d:
			best = i
			best_d = d
	return best


## Where a truck starting at `start` and sent to `dest` drives: another point
## the side holds (its index) or the side's HQ (SimUnit.GOAL_HQ);
## SimUnit.NOT_CONVOY when `dest` is neither.
func convoy_goal_at(side: int, start: Vector2i, dest: Vector2i) -> int:
	var from: int = near_own_point(side, start)
	var at: Vector2 = Vector2(dest) + Vector2(0.5, 0.5)
	if hq[side] != null and at.distance_to(Vector2(hq[side].pos) / SUBCELL) <= std_cells(CONVOY_HQ_REACH_CELLS):
		return SimUnit.GOAL_HQ
	var p: int = near_own_point(side, dest)
	return p if p >= 0 and p != from else SimUnit.NOT_CONVOY


## Centre of a truck's goal, in cells.
func convoy_goal_centre(u: SimUnit) -> Vector2:
	if u.convoy_goal == SimUnit.GOAL_HQ:
		return Vector2(hq[u.side].pos) / SUBCELL if hq[u.side] != null else Vector2(u.cell())
	return map.pois[u.convoy_goal].center


## Supply a truck that drove `cells` pays out.
static func convoy_payout(cells: float) -> int:
	return clampi(floori(cells / CONVOY_CELLS_PER_SUPPLY), CONVOY_MIN, CONVOY_MAX)


## Keeps a truck driving to its goal; a goal the enemy took is swapped for the
## nearest point the side still holds (other than where it set out), or its HQ.
func _update_convoy(u: SimUnit) -> void:
	if not u.is_convoy() or u.routing:
		return
	if u.convoy_goal >= 0 and poi_owner[u.convoy_goal] != u.side:
		u.convoy_goal = _nearest_convoy_goal(u)
		u.clear_path()
	if not u.is_moving() and not convoy_arrived(u) and (tick + u.id) % CHASE_REPATH_TICKS == 0:
		_plan_convoy(u, Vector2i(convoy_goal_centre(u).floor()))


## Paths a truck to `dest` and records its route: the part already driven,
## then the new plan from where it stands. Supply follows the route.
func _plan_convoy(u: SimUnit, dest: Vector2i) -> void:
	var driven: int = u.convoy_route.size() - (u.path.size() - u.path_index)
	var route: Array[Vector2i] = u.convoy_route.slice(0, maxi(driven, 0))
	_path_to(u, dest)
	if route.is_empty() or route.back() != u.cell():
		route.append(u.cell())
	route.append_array(u.path)
	u.convoy_route = route
	supply.mark_dirty()


## One tick of supply spread (SupplyNet): a pass every 2 s, sooner when a
## point changed hands, a convoy re-planned or the ground changed.
func _update_supply() -> void:
	if poi_owner != _supply_owners:
		_supply_owners = poi_owner.duplicate()
		supply.mark_dirty()
	supply.update(supply_sources, influence)


## Everything handing out supply: each side's HQ and spawn zone, the points
## it holds, its built field camps, its live supply trucks and the routes of
## its convoys on the way.
func supply_sources() -> Array[SupplySource]:
	if _home_sources.is_empty():
		_home_sources = _gather_home_sources()
	var out: Array[SupplySource] = _home_sources.duplicate()
	for i: int in map.pois.size():
		if poi_owner[i] != CellGroup.NO_OWNER:
			for c: Vector2i in map.pois[i].cells:
				out.append(SupplySource.make(poi_owner[i], c, SupplyRules.POINT_SUPPLY))
	out.append_array(ObjectWorks.supply_sources(self))
	for u: SimUnit in units:
		if not u.is_alive() or not u.on_map():
			continue
		if u.type.id == &"supply_truck":
			out.append(SupplySource.make(u.side, u.cell(), SupplyRules.TRUCK_SUPPLY))
		if u.is_convoy() and not u.convoy_route.is_empty():
			for c: Vector2i in SupplyNet.route_cells(u.convoy_route):
				out.append(SupplySource.make(u.side, c, SupplyRules.ROUTE_SUPPLY))
	return out


## `side`'s rear: one cell per coarse cell of its spawn zone and HQ (where
## its supply starts; Battle reads whether held points link back to it).
func rear_cells(side: int) -> Array[Vector2i]:
	if _home_sources.is_empty():
		_home_sources = _gather_home_sources()
	var out: Array[Vector2i] = []
	for s: SupplySource in _home_sources:
		if s.side == side:
			out.append(s.cell)
	return out


## Each side's spawn zone and HQ, one source per coarse cell (they never
## move, so this is built once).
func _gather_home_sources() -> Array[SupplySource]:
	var out: Array[SupplySource] = []
	for side: int in 2:
		var seen: Dictionary[int, bool] = {}
		var cells: Array[Vector2i] = []
		var home: CellGroup = _spawn_zone(side)
		if home != null:
			cells.append_array(home.cells)
		cells.append_array(HqSite.supply_cells(map, side))
		for c: Vector2i in cells:
			var ci: int = supply.costs.index_of_cell(c)
			if not seen.has(ci):
				seen[ci] = true
				out.append(SupplySource.make(side, c, SupplyRules.HQ_SUPPLY))
	return out


## Whether `u` stands within its side's supply range; buildings always are.
func unit_supplied(u: SimUnit) -> bool:
	return u.type.structure or supply.in_supply(u.side, u.cell()) or _in_stretch(u, Vector2(u.pos) / SUBCELL)


## Whether `u` at `at` (cells) is within the extra range of a supplied cell
## that its bonuses give it (補給 plan, logistics generals).
func _in_stretch(u: GroupUnit, at: Vector2) -> bool:
	var extra: float = u.mods.mult(UnitMods.Stat.SUPPLY_RANGE) - 1.0
	if extra <= 0.0:
		return false
	# SHORTCUT: looks at SUPPLY_PROBES cells on a circle of the extra range
	# and half of it, each reached in a straight line over ground infantry
	# can cross (no reaching over a river); cheaper than a flood fill per group.
	var r: float = MapScale.meters_to_cells(SupplyRules.STRETCH_BASE_M * extra, map.config.meters_per_cell)
	for ring: float in [r * 0.5, r]:
		for i: int in SUPPLY_PROBES:
			var dir: Vector2 = Vector2.from_angle(TAU * i / SUPPLY_PROBES)
			var c: Vector2i = Vector2i((at + dir * ring).floor())
			if supply.in_supply(u.side, c) and _open_line(at, dir, ring):
				return true
	return false


## Every cell `at + dir * k` for k up to `length` is passable on foot.
func _open_line(at: Vector2, dir: Vector2, length: float) -> bool:
	for k: int in range(1, ceili(length) + 1):
		if not Movement.passable(map, Vector2i((at + dir * minf(k, length)).floor()), false):
			return false
	return true


## Share of full firepower: fewer figures fire less, out of supply −20%, and
## the group's bonuses.
func firepower(u: SimUnit) -> float:
	return u.strength() * (1.0 if unit_supplied(u) else UNSUPPLIED_FIREPOWER) * u.mods.mult(UnitMods.Stat.FIREPOWER)


func _nearest_convoy_goal(u: SimUnit) -> int:
	var at: Vector2 = Vector2(u.pos) / SUBCELL
	var best: int = SimUnit.GOAL_HQ
	var best_d: float = at.distance_to(Vector2(hq[u.side].pos) / SUBCELL) if hq[u.side] != null else INF
	for i: int in map.pois.size():
		if poi_owner[i] == u.side and i != u.convoy_from and at.distance_to(map.pois[i].center) < best_d:
			best = i
			best_d = at.distance_to(map.pois[i].center)
	return best


func convoy_arrived(u: SimUnit) -> bool:
	var reach: float = std_cells(CONVOY_HQ_REACH_CELLS) if u.convoy_goal == SimUnit.GOAL_HQ else points.radius_cells
	return (Vector2(u.pos) / SUBCELL).distance_to(convoy_goal_centre(u)) <= reach


# --- Retreat and transports -------------------------------------------------

## Section 7: drives home and leaves the field there for half the card's
## cost back. A side without a spawn zone cannot retreat.
func _start_retreat(u: SimUnit) -> void:
	var home: CellGroup = _spawn_zone(u.side)
	if home == null:
		return
	u.retreating = true
	_drop_target(u)
	u.unload_ticks = 0
	var group: Array[SimUnit] = [u]
	_run_move(group, Vector2i(home.center.floor()))


## Infantry heads for `t` and climbs in once next to it.
func _run_board(group: Array[SimUnit], t: SimUnit) -> void:
	if t == null or t.type.transport_capacity <= 0 or t.retreating:
		return
	for u: SimUnit in group:
		if u.side != t.side or u.type.kind != UnitType.Kind.INFANTRY:
			continue
		u.board_id = t.id
		u.chase_cell = Vector2i(-1, -1)
		u.pending_dest = Vector2i(-1, -1)
		u.clear_path()
		if u.hold == SimUnit.Hold.ENTERING:
			u.hold = SimUnit.Hold.NONE
		elif u.hold == SimUnit.Hold.HELD:
			u.hold = SimUnit.Hold.LEAVING
			u.hold_ticks = HOLD_LEAVE_TICKS


func free_capacity(t: SimUnit) -> int:
	var used: int = 0
	for id: int in t.passengers:
		used += unit(id).type.weight
	return t.type.transport_capacity - used


func _update_board(u: SimUnit) -> void:
	if u.board_id == 0:
		return
	var t: SimUnit = unit(u.board_id)
	if t == null or t.retreating or u.routing:
		u.board_id = 0
		u.clear_path()
		return
	if not u.can_move():
		return
	var reach: float = std_cells(BOARD_RANGE_CELLS) * SUBCELL
	if float((t.pos - u.pos).length_squared()) <= reach * reach:
		u.board_id = 0
		u.clear_path()
		if free_capacity(t) >= u.type.weight:
			u.carrier_id = t.id
			u.pos = t.pos
			_drop_target(u)
			t.passengers.append(u.id)
		return
	var c: Vector2i = t.cell()
	if c != u.chase_cell and (not u.is_moving() or (tick + u.id) % CHASE_REPATH_TICKS == 0):
		u.chase_cell = c
		_path_to(u, c)


func _start_unload(t: SimUnit) -> void:
	if t.passengers.is_empty() or t.unload_ticks > 0:
		return
	t.clear_path()
	t.unload_ticks = UNLOAD_TICKS


func _update_unload(t: SimUnit) -> void:
	if t.unload_ticks <= 0:
		return
	t.unload_ticks -= 1
	if t.unload_ticks == 0:
		_eject(t)


## Puts every passenger down on its own cell around the transport.
func _eject(t: SimUnit) -> void:
	var taken: Dictionary[Vector2i, bool] = {}
	var at: Vector2i = t.cell()
	for id: int in t.passengers:
		var p: SimUnit = unit(id)
		var dest: Vector2i = at
		for off: Vector2i in slot_offsets(t.passengers.size() + 8):
			var c: Vector2i = at + off
			if not taken.has(c) and Movement.passable(map, c, false):
				dest = c
				break
		taken[dest] = true
		p.carrier_id = 0
		p.prev_pos = t.pos
		p.pos = cell_center(dest)
	t.passengers = PackedInt32Array()
	t.unload_ticks = 0


## Passengers ride along with their transport.
func _carry() -> void:
	for u: SimUnit in units:
		if not u.on_map():
			var t: SimUnit = unit(u.carrier_id)
			u.pos = t.pos
			u.prev_pos = t.prev_pos


## Retreating units that reached home leave; one that lost its way (a rally
## stops it where it is) sets off again.
func _home_cells_reached() -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in units:
		if not u.retreating or not u.on_map() or not u.is_alive():
			continue
		if map.terrain_at(u.cell()) == _spawn_terrain(u.side):
			out.append(u)
		elif not u.is_moving() and not u.routing and u.can_move() and (tick + u.id) % CHASE_REPATH_TICKS == 0:
			_path_to(u, Vector2i(_spawn_zone(u.side).center.floor()))
	return out


static func cell_center(cell: Vector2i) -> Vector2i:
	return cell * SUBCELL + Vector2i(SUBCELL / 2, SUBCELL / 2)


# --- Commands ---------------------------------------------------------------

## Routing and retreating units take no orders, nor do passengers, supply
## trucks or buildings.
func _run(cmd: SimCommand) -> void:
	if cmd.kind in ARMY_COMMANDS:
		_run_army(cmd)
		return
	if cmd.kind == SimCommand.Kind.BUILD_OBJECT:
		_run_build_object(cmd)
		return
	if cmd.kind == SimCommand.Kind.CANCEL_TRAINING:
		Training.cancel(self, cmd.side, cmd.training)
		return
	if soldier_world != null:
		_run_world(cmd)
	var own: Array[SimUnit] = []
	for id: int in cmd.unit_ids:
		var u: SimUnit = unit(id)
		if (u != null and u.side == cmd.side and not u.routing and not u.retreating and u.on_map() and not own.has(u)
				and not u.is_convoy() and not u.type.structure):
			own.append(u)
	if cmd.kind == SimCommand.Kind.STANCE:
		for u: SimUnit in own:
			u.stance = cmd.stance as SimUnit.Stance
		return
	# Section 6: ordering a group member directly takes it over.
	if armies[cmd.side] != null:
		for u: SimUnit in own:
			armies[cmd.side].take_over(u.id)
			if cmd.kind == SimCommand.Kind.STOP or cmd.kind == SimCommand.Kind.HOLD:
				armies[cmd.side].stay(u.id)
	# Any order but a queued move drops the attack-move and queued moves.
	if not (cmd.kind == SimCommand.Kind.MOVE and cmd.queued):
		for u: SimUnit in own:
			u.clear_orders()
	# Any other order calls off boarding and unloading, and field jobs.
	if cmd.kind != SimCommand.Kind.LOAD and cmd.kind != SimCommand.Kind.UNLOAD:
		for u: SimUnit in own:
			u.board_id = 0
			u.unload_ticks = 0
	if cmd.kind != SimCommand.Kind.FIELD_JOB:
		for u: SimUnit in own:
			_stop_work(u)
	match cmd.kind:
		SimCommand.Kind.FIELD_JOB:
			for u: SimUnit in own:
				_start_work(u)
		SimCommand.Kind.BUILD:
			_run_build(own, cmd)
		SimCommand.Kind.DEPLOY:
			_run_deploy(cmd)
		SimCommand.Kind.RETREAT:
			for u: SimUnit in own:
				_start_retreat(u)
		SimCommand.Kind.LOAD:
			_run_board(own, unit(cmd.target_unit))
		SimCommand.Kind.UNLOAD:
			for u: SimUnit in own:
				_start_unload(u)
		SimCommand.Kind.STOP:
			for u: SimUnit in own:
				u.clear_path()
				_drop_target(u)
				u.pending_dest = Vector2i(-1, -1)
		SimCommand.Kind.MOVE:
			if not cmd.queued:
				for u: SimUnit in own:
					_drop_target(u)
			_run_move(own, cmd.target, cmd.queued, cmd.attack_move or cmd.arrow)
			if cmd.arrow:
				_start_arrow(own)
		SimCommand.Kind.ATTACK:
			_run_attack(own, unit(cmd.target_unit))
		SimCommand.Kind.HOLD:
			for u: SimUnit in own:
				_toggle_hold(u)


## Section 6: moving units between groups and the idle slot (any unit of the
## side, routing ones too; the first ones in an empty group start it afresh),
## changing a group's plan or order, using a general's skill, or handing units
## back to their group. Unit orders are kept, except that a group's new order
## is carried out at once.
func _run_army(cmd: SimCommand) -> void:
	var a: Army = armies[cmd.side]
	if a == null:
		return
	match cmd.kind:
		SimCommand.Kind.SET_PLAN:
			a.set_plan(cmd.group, cmd.plan, tick)
		SimCommand.Kind.GENERAL_SKILL:
			GeneralSkills.use(self, cmd.side, cmd.general)
		SimCommand.Kind.GROUP_ORDER:
			if cmd.order >= 0 and cmd.order < GroupOrder.KIND_COUNT and a.set_order(cmd.group, cmd.order as GroupOrder.Kind, cmd.target, tick, _stroke(cmd.path)):
				Rejoin.recall(self, a, cmd.group)
				GroupLeader.dispatch(self, a, cmd.group)
				if soldier_world != null:
					SquadLeader.dispatch(soldier_world, a, cmd.group)
		SimCommand.Kind.RELEASE:
			for id: int in cmd.unit_ids:
				a.release(id)
		SimCommand.Kind.ASSIGN:
			_open_group(cmd.side, cmd.group)
			for id: int in cmd.unit_ids:
				a.assign(any_unit(id), cmd.group, tick)


## Group `g` of `side` has units on the field or in training.
func group_in_use(side: int, g: int) -> bool:
	var a: Army = armies[side]
	return a != null and a.valid_group(g) and (not a.is_empty(g, group_units()) or Training.count_for(self, side, g) > 0)


## Units are about to join group `g`: when nobody is in it, it starts afresh.
func _open_group(side: int, g: int) -> void:
	if armies[side] != null and armies[side].valid_group(g) and not group_in_use(side, g):
		armies[side].clear_group(g, tick)


## A drawn order's points, none when any is off the map or there are too many.
func _stroke(path: Array[Vector2i]) -> Array[Vector2i]:
	if path.size() > GroupOrder.MAX_POINTS:
		return []
	for c: Vector2i in path:
		if not map.in_bounds(c):
			return []
	return path


# --- Generals' orders (GroupLeader drives units through these) --------------

## Sends `u` to `cell` (attack-moving when `attack`), dropping what it was doing.
func lead_move(u: SimUnit, cell: Vector2i, attack: bool) -> void:
	_lead_reset(u)
	_run_move([u] as Array[SimUnit], cell, false, attack)


## Stops `u` where it is.
func lead_stop(u: SimUnit) -> void:
	_lead_reset(u)
	u.clear_path()
	u.pending_dest = Vector2i(-1, -1)


## Digs `u` in (infantry with nothing else to do).
func lead_hold(u: SimUnit) -> void:
	if u.type.can_hold() and u.hold == SimUnit.Hold.NONE:
		_toggle_hold(u)


## The units move together at the slowest one's pace (an attack arrow).
func lead_together(group: Array[SimUnit]) -> void:
	_start_arrow(group)


func _lead_reset(u: SimUnit) -> void:
	u.clear_orders()
	u.board_id = 0
	u.unload_ticks = 0
	_stop_work(u)
	_drop_target(u)


## Each unit gets its own destination cell near the target so a group does
## not pile onto one cell. Units closest to the target take the closest cells.
## A queued move waits behind the unit's current moves; a unit with nothing
## to do starts it at once.
func _run_move(group: Array[SimUnit], target: Vector2i, queued: bool = false, attack: bool = false) -> void:
	var goal: Vector2i = cell_center(target)
	group.sort_custom(func(a: SimUnit, b: SimUnit) -> bool:
		var da: int = (a.pos - goal).length_squared()
		var db: int = (b.pos - goal).length_squared()
		return da < db or (da == db and a.id < b.id))
	var taken: Dictionary[Vector2i, bool] = {}
	var slots: Array[Vector2i] = slot_offsets(group.size())
	for u: SimUnit in group:
		var dest: Vector2i = target
		for off: Vector2i in slots:
			var c: Vector2i = target + off
			if not taken.has(c) and Movement.passable(map, c, u.type.vehicle):
				dest = c
				break
		taken[dest] = true
		if queued and (u.is_moving() or not u.waypoints.is_empty() or u.forced_target
				or u.pending_dest != Vector2i(-1, -1) or u.hold != SimUnit.Hold.NONE):
			u.waypoints.append(Vector3i(dest.x, dest.y, 1 if attack else 0))
			continue
		u.attack_move = attack
		match u.hold:
			SimUnit.Hold.HELD:
				u.hold = SimUnit.Hold.LEAVING
				u.hold_ticks = HOLD_LEAVE_TICKS
				u.pending_dest = dest
			SimUnit.Hold.LEAVING:
				u.pending_dest = dest
			_:
				u.hold = SimUnit.Hold.NONE
				_path_to(u, dest)


## Force-attack: every armed unit in the group chases and shoots `target`,
## friend or foe, until it dies or the unit gets another order.
func _run_attack(group: Array[SimUnit], target: SimUnit) -> void:
	if target == null or not target.on_map():
		return
	for u: SimUnit in group:
		if u.type.weapon == null or u == target or not u.type.weapon.may_target(target.type.kind):
			continue
		u.target_id = target.id
		u.forced_target = true
		u.chase_cell = Vector2i(-1, -1)
		u.pending_dest = Vector2i(-1, -1)
		u.clear_path()


## Infantry only. Ordering it again cancels: digging in stops at once, a held
## unit takes 2 s to get out, and a unit getting out stays put.
func _toggle_hold(u: SimUnit) -> void:
	if not u.type.can_hold():
		return
	match u.hold:
		SimUnit.Hold.NONE:
			u.clear_path()
			u.hold = SimUnit.Hold.ENTERING
			u.hold_ticks = HOLD_ENTER_TICKS
		SimUnit.Hold.ENTERING:
			u.hold = SimUnit.Hold.NONE
		SimUnit.Hold.HELD:
			u.hold = SimUnit.Hold.LEAVING
			u.hold_ticks = HOLD_LEAVE_TICKS
		SimUnit.Hold.LEAVING:
			u.hold = SimUnit.Hold.HELD
			u.pending_dest = Vector2i(-1, -1)


func _drop_target(u: SimUnit) -> void:
	u.target_id = 0
	u.forced_target = false


func _path_to(u: SimUnit, dest: Vector2i) -> void:
	if not Movement.passable(map, u.cell(), u.type.vehicle):
		_unstick(u)
	var from: Vector2i = u.cell()
	# A goal on ground the unit cannot stand on (an HQ) would make the search
	# comb the whole map; aim for the nearest cell it can stand on instead.
	if not Movement.passable(map, dest, u.type.vehicle):
		for off: Vector2i in slot_offsets(48):
			if Movement.passable(map, dest + off, u.type.vehicle):
				dest += off
				break
	u.path = Movement.smooth(map, from, _search(from, dest, u.type.vehicle), u.type.vehicle)
	u.path_index = 0


## Raw path `from` -> `dest`, reusing a search made this tick when one starts
## and ends close by (see SHARE_START_CELLS).
func _search(from: Vector2i, dest: Vector2i, vehicle: bool) -> Array[Vector2i]:
	if _shared_tick != tick:
		_shared_paths.clear()
		_shared_tick = tick
	for e: Array in _shared_paths:
		var s: Vector2i = e[0]
		var d: Vector2i = e[1]
		if e[2] == vehicle and _chebyshev(s, from) <= SHARE_START_CELLS and _chebyshev(d, dest) <= SHARE_DEST_CELLS:
			var joined: Array[Vector2i] = _join_path(from, dest, vehicle, s, e[3])
			if not joined.is_empty():
				return joined
	var raw: Array[Vector2i] = _pathfinder.find_path(from, dest, vehicle)
	if raw.size() >= SHARE_MIN_CELLS and raw.back() == dest:
		_shared_paths.append([from, dest, vehicle, raw])
	return raw


## `shared` (searched from `shared_from`) shifted to start at `from`, or else
## joined SHARE_JOIN_CELLS in, then on to `dest` from SHARE_JOIN_CELLS before
## its end; empty when an end cannot be reached.
func _join_path(from: Vector2i, dest: Vector2i, vehicle: bool, shared_from: Vector2i, shared: Array[Vector2i]) -> Array[Vector2i]:
	var a: int = SHARE_JOIN_CELLS
	var b: int = shared.size() - 1 - SHARE_JOIN_CELLS
	if b <= a:
		return []
	var shifted: Array[Vector2i] = _shifted(from, from - shared_from, shared, b, vehicle)
	if not shifted.is_empty():
		var rest: Array[Vector2i] = _pathfinder.find_path(shifted.back(), dest, vehicle)
		if shifted.back() == dest or (not rest.is_empty() and rest.back() == dest):
			shifted.append_array(rest)
			return shifted
	var head: Array[Vector2i] = _pathfinder.find_path(from, shared[a], vehicle)
	if from != shared[a] and (head.is_empty() or head.back() != shared[a]):
		return []
	var tail: Array[Vector2i] = _pathfinder.find_path(shared[b], dest, vehicle)
	if shared[b] != dest and (tail.is_empty() or tail.back() != dest):
		return []
	var out: Array[Vector2i] = head
	out.append_array(shared.slice(a + 1, b + 1))
	out.append_array(tail)
	return out


## `path[0..last]` moved by `delta`, when every step of it from `from` is
## one a unit may take; empty otherwise.
func _shifted(from: Vector2i, delta: Vector2i, path: Array[Vector2i], last: int, vehicle: bool) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var prev: Vector2i = from
	for k: int in last + 1:
		var c: Vector2i = path[k] + delta
		if not Movement.can_step(map, prev, c, vehicle):
			return []
		out.append(c)
		prev = c
	return out


static func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## Cell offsets around a target, nearest first, enough for `count` units
## even when some cells are blocked.
static func slot_offsets(count: int) -> Array[Vector2i]:
	var r: int = int(ceil(sqrt(float(count)))) + 2
	var out: Array[Vector2i] = []
	for y: int in range(-r, r + 1):
		for x: int in range(-r, r + 1):
			out.append(Vector2i(x, y))
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var la: int = a.length_squared()
		var lb: int = b.length_squared()
		return la < lb or (la == lb and (a.y < b.y or (a.y == b.y and a.x < b.x))))
	return out


# --- Per-tick updates -------------------------------------------------------

func _update_hold(u: SimUnit) -> void:
	if u.hold != SimUnit.Hold.ENTERING and u.hold != SimUnit.Hold.LEAVING:
		return
	u.hold_ticks -= 1
	if u.hold_ticks > 0:
		return
	if u.hold == SimUnit.Hold.ENTERING:
		u.hold = SimUnit.Hold.HELD
		return
	u.hold = SimUnit.Hold.NONE
	if u.pending_dest != Vector2i(-1, -1):
		_path_to(u, u.pending_dest)
		u.pending_dest = Vector2i(-1, -1)


## Recovers organization once the unit has not been hit for a while; faster
## held or in forest, slower on the move (but not while routing). A routing
## unit rallies at RALLY_AT and stops where it is.
func _update_org(u: SimUnit) -> void:
	if u.org >= u.max_org() or tick - u.last_hit_tick < ORG_RECOVER_DELAY_TICKS or not unit_supplied(u):
		return
	# 強行軍: no recovery for a while once the march is over.
	if u.tired_ticks > 0 and u.boost_ticks <= 0:
		return
	var rate: float = ORG_RECOVER_PER_SEC
	if u.is_held():
		rate *= ORG_RECOVER_HELD
	if map.terrain_at(u.cell()) == Terrain.Type.FOREST:
		rate *= ORG_RECOVER_FOREST
	if u.is_moving() and not u.routing:
		rate *= ORG_RECOVER_MOVING
	rate *= u.mods.mult(UnitMods.Stat.ORG_REGEN)
	u.org = minf(u.max_org(), u.org + rate * TICK_SEC)
	if u.routing and u.org >= u.max_org() * RALLY_AT:
		u.routing = false
		u.clear_path()


## Force-attacking units walk until the target is in range, re-planning as it moves.
func _update_chase(u: SimUnit) -> void:
	if not u.forced_target or u.routing:
		return
	var t: SimUnit = unit(u.target_id)
	if t == null or not t.on_map():
		_drop_target(u)
		u.clear_path()
		return
	# In range is not enough: guns that reach further than they see (artillery,
	# mortars, loitering munitions) keep closing in until their side sees it.
	if can_hit(u, t) and vision.sees(u.side, t):
		u.clear_path()
		return
	if not u.can_move():
		return
	var c: Vector2i = t.cell()
	var due: bool = (tick + u.id) % CHASE_REPATH_TICKS == 0
	if (c != u.chase_cell and (not u.is_moving() or due)) or (not u.is_moving() and due):
		u.chase_cell = c
		_path_to(u, c)


func _move(u: SimUnit) -> void:
	u.prev_pos = u.pos
	if u.type.structure:
		return
	if not Movement.passable(map, u.cell(), u.type.vehicle):
		_unstick(u)
		if u.is_moving():
			_path_to(u, u.destination())
	if not u.is_moving() or _engaged(u) or _group_halted(u):
		return
	var mps: float = speed_mps(u) if u.speed_cap_mps <= 0.0 else minf(speed_mps(u), u.speed_cap_mps)
	var base: float = mps * _subcells_per_tick_per_mps
	if u.routing:
		base *= ROUT_SPEED
	elif u.is_suppressed():
		base *= SUPPRESSED_SPEED
	if u.boost_ticks > 0:
		base *= Support.ASSAULT_SPEED
	# Distance left this tick, as a fraction of a full tick at the current speed.
	var time_left: float = 1.0
	var replanned: bool = false
	while time_left > 0.0 and u.is_moving():
		var target: Vector2i = cell_center(u.path[u.path_index])
		# Pushed off its path, a straight walk to the next waypoint can clip a
		# building corner: go back to the middle of the current cell first.
		# Re-plan only when the waypoint cannot be reached from there either,
		# since a search across the map is costly and separation can push a
		# unit off its line every tick.
		if not replanned and not _straight_ok(u, target):
			replanned = true
			var next_cell: Vector2i = u.path[u.path_index]
			if not Movement.straight_leg_ok(map, u.cell(), next_cell, u.type.vehicle, 0.0):
				_path_to(u, u.destination())
			u.path.insert(u.path_index, u.cell())
			continue
		var d: Vector2 = Vector2(target - u.pos)
		var dist: float = d.length()
		if dist == 0.0:
			u.path_index += 1
			continue
		var speed: float = base * Movement.terrain_speed(map, u.cell(), u.type.vehicle)
		if u.type.vehicle and bridges.slows(u.cell()):
			speed *= Bridges.SLOW_SPEED
		if _climbing(u.pos, d / dist):
			speed *= Movement.UPHILL_FACTOR
		if speed <= 0.0:
			break
		var reach: float = speed * time_left
		if dist <= reach:
			u.pos = target
			time_left -= dist / speed
			u.path_index += 1
		else:
			u.pos += Vector2i((d * (reach / dist)).round())
			time_left = 0.0
	if not u.is_moving():
		u.clear_path()
	if u.is_convoy():
		u.convoy_cells += Vector2(u.pos - u.prev_pos).length() / SUBCELL
	if _crushes_wire(u.type) and map.works_at(u.cell()) == Works.Type.WIRE:
		change_cells([u.cell()] as Array[Vector2i], KEEP, Works.Type.NONE)


static func _crushes_wire(t: UnitType) -> bool:
	return t.vehicle and t.armor >= FieldWorks.CRUSH_ARMOR and t.kind == UnitType.Kind.ARMOR


## The soldiers' world's vehicles on the move flatten wire as card units do.
func _crush_wire() -> void:
	var flat: Array[Vector2i] = []
	for v: CombatVehicle in soldier_world.vehicles:
		if v.moving and not v.dead and _crushes_wire(v.type):
			var c: Vector2i = map.cell_of_m(v.ground_pos())
			if map.works_at(c) == Works.Type.WIRE and not flat.has(c):
				flat.append(c)
	if not flat.is_empty():
		change_cells(flat, KEEP, Works.Type.NONE)


## Whether `u` can walk in a straight line from where it stands to `target`
## (sub-cells) without stepping onto ground it cannot cross.
func _straight_ok(u: SimUnit, target: Vector2i) -> bool:
	var a: Vector2 = Vector2(u.pos) / SUBCELL
	var d: Vector2 = Vector2(target) / SUBCELL - a
	var n: int = ceili(d.length() * Movement.LEG_SAMPLES)
	var prev: Vector2i = u.cell()
	for k: int in range(1, n + 1):
		var c: Vector2i = Vector2i((a + d * (float(k) / n)).floor())
		if c == prev:
			continue
		if not Movement.can_step(map, prev, c, u.type.vehicle):
			return false
		prev = c
	return true


## A unit that somehow stands on ground it cannot cross is put on the
## nearest cell it can, so it never gets stuck there.
func _unstick(u: SimUnit, count: int = 24) -> void:
	for off: Vector2i in slot_offsets(count):
		var c: Vector2i = u.cell() + off
		if Movement.passable(map, c, u.type.vehicle):
			u.pos = cell_center(c)
			return


## Whether moving from `pos` along `dir` climbs a ramp: the cell half a cell
## ahead is higher than the cell half a cell behind, so the slow part is the
## centre-to-centre stretch between a low cell and a high one.
func _climbing(pos: Vector2i, dir: Vector2) -> bool:
	var half: Vector2 = dir * (SUBCELL * 0.5)
	var p: Vector2 = Vector2(pos)
	var back: Vector2i = Vector2i(((p - half) / SUBCELL).floor())
	var ahead: Vector2i = Vector2i(((p + half) / SUBCELL).floor())
	return map.in_bounds(back) and map.in_bounds(ahead) and map.elevation_at(ahead) > map.elevation_at(back)


## Pushes overlapping units apart. Units that cannot move (holding) do not
## budge; a push never moves a unit onto ground it could not walk to.
func _separate() -> void:
	for i: int in units.size():
		var a: SimUnit = units[i]
		if not a.on_map() or a.type.structure:
			continue
		for j: int in range(i + 1, units.size()):
			var b: SimUnit = units[j]
			if not b.on_map() or b.type.structure:
				continue
			var min_d: float = (_radius(a) + _radius(b)) * SUBCELL
			var d: Vector2i = b.pos - a.pos
			var ls: int = d.length_squared()
			if float(ls) >= min_d * min_d:
				continue
			var a_moves: bool = a.can_move()
			var b_moves: bool = b.can_move()
			if not a_moves and not b_moves:
				continue
			var dist: float = sqrt(float(ls))
			# Units on the same spot split along x, lower id to the left.
			var n: Vector2 = Vector2(d) / dist if ls > 0 else Vector2(1.0, 0.0)
			var overlap: float = min_d - dist
			var share_a: float = 0.0 if not a_moves else (1.0 if not b_moves else 0.5)
			_nudge(a, Vector2i((-n * overlap * share_a).round()))
			_nudge(b, Vector2i((n * overlap * (1.0 - share_a)).round()))


func _radius(u: SimUnit) -> float:
	return std_cells(VEHICLE_RADIUS if u.type.vehicle else INFANTRY_RADIUS)


func _nudge(u: SimUnit, by: Vector2i) -> void:
	if by == Vector2i.ZERO:
		return
	var to: Vector2i = u.pos + by
	var from_cell: Vector2i = u.cell()
	var to_cell: Vector2i = Vector2i(to.x / SUBCELL, to.y / SUBCELL)
	if to.x < 0 or to.y < 0:
		return
	if to_cell != from_cell and not Movement.can_step(map, from_cell, to_cell, u.type.vehicle):
		return
	u.pos = to


# --- Combat -----------------------------------------------------------------

## Picks targets and fires every ready weapon from the state at the start of
## the phase, then applies all hits, so the order units are listed in does
## not decide who shoots first.
func _fire() -> void:
	_land_shells()
	var hits: Array = []  # [shooter, target, impact, hit]
	for u: SimUnit in units:
		if u.type.weapon == null:
			continue
		if u.cooldown > 0:
			u.cooldown -= 1
		if u.routing or not u.on_map() or u.is_blueprint():
			continue
		var t: SimUnit = _current_target(u)
		if t == null and u.cooldown <= 0 and may_fire(u) and cross_fire.card_unit_fire(u):
			u.cooldown = maxi(1, roundi(u.type.weapon.cooldown_sec * TICK_RATE))
			continue
		if t == null or u.cooldown > 0:
			continue
		var w: Weapon = u.type.weapon
		if u.burst_left <= 0:
			u.burst_left = w.burst
		u.burst_left -= 1
		var wait: float = w.burst_interval_sec if u.burst_left > 0 else w.cooldown_sec
		if u.is_suppressed():
			wait *= SUPPRESSED_COOLDOWN
		if not _standing(u):
			wait *= MOVING_COOLDOWN
		if u.rapid_ticks > 0:
			wait /= Support.RAPID_FIRE_RATE
		u.cooldown = maxi(1, roundi(wait * TICK_RATE))
		GeneralSkills.fired(u, tick)
		var hit: bool = rng.next_float() < hit_chance(u, t)
		var impact: Vector2i = t.pos if hit else _miss_point(t.pos)
		if w.indirect:
			var sh: Shell = Shell.new()
			sh.src = u
			sh.impact = impact
			var cells: float = Vector2(t.pos - u.pos).length() / SUBCELL
			sh.land_tick = tick + maxi(1, roundi(cells / std_cells(SHELL_CELLS_PER_SEC) * TICK_RATE))
			shells.append(sh)
			continue
		hits.append([u, t, impact, hit])
		var s: Shot = Shot.new()
		s.side = u.side
		s.from = u.pos
		s.to = impact
		s.splash = _splash_subcells(w)
		s.hit = hit
		s.big = u.type.vehicle
		shots.append(s)
	for h: Array in hits:
		var u: SimUnit = h[0]
		if u.type.weapon.is_area():
			_explode(u, h[2])
		elif h[3]:
			_hit(u, h[1])


## Chance that a direct shot from `u` hits `t` this tick.
func hit_chance(u: SimUnit, t: SimUnit) -> float:
	var p: float = 1.0
	if t.pos != t.prev_pos:
		p *= HIT_MOVING_VEHICLE if t.type.vehicle else HIT_MOVING_INFANTRY
	if not _standing(u):
		p *= HIT_SHOOTER_MOVING
	return minf(1.0, p * u.mods.mult(UnitMods.Stat.ACCURACY))


## Standing still for firing: not on the move, or halted by an attack-move.
func _standing(u: SimUnit) -> bool:
	return not u.is_moving() or _engaged(u) or _group_halted(u)


## Where a missed shot at `at` lands: a random point up to MISS_SPREAD_CELLS off.
func _miss_point(at: Vector2i) -> Vector2i:
	var ang: float = rng.next_float() * TAU
	var r: float = (0.5 + 0.5 * rng.next_float()) * std_cells(MISS_SPREAD_CELLS) * SUBCELL
	return at + Vector2i((Vector2.from_angle(ang) * r).round())


## Shells due this tick land; a drawn shot marks each blast.
func _land_shells() -> void:
	var flying: Array[Shell] = []
	for sh: Shell in shells:
		if sh.land_tick > tick:
			flying.append(sh)
			continue
		_explode(sh.src, sh.impact)
		var s: Shot = Shot.new()
		s.side = sh.src.side
		s.from = sh.src.pos
		s.to = sh.impact
		s.splash = _splash_subcells(sh.src.type.weapon)
		shots.append(s)
	shells = flying


## An area weapon of `u` going off at `impact`: every ground unit in the blast,
## and bridges and field works for the heavy guns.
func _explode(u: SimUnit, impact: Vector2i) -> void:
	var r: float = float(_splash_subcells(u.type.weapon))
	for v: SimUnit in units:
		if v.type.kind != UnitType.Kind.AIR and v.on_map() and cells_to(v, Vector2(impact) / SUBCELL) * SUBCELL <= r:
			_hit(u, v)
	if BRIDGE_BREAKERS.has(u.type.id):
		damage_bridges_near(Vector2(impact) / SUBCELL, r / SUBCELL, u.type.weapon.damage * DAMAGE_SCALE * u.strength())
	if u.type.weapon.indirect:
		damage_works_near(Vector2(impact) / SUBCELL, r / SUBCELL, u.type.weapon.damage * DAMAGE_SCALE * u.strength())
		damage_scenery_near(Vector2(impact) / SUBCELL, r / SUBCELL, u.type.weapon.damage * DAMAGE_SCALE * u.strength())


## The unit `u` shoots at this tick, or null. Forced targets are kept until
## they die; otherwise only idle units pick targets (moving orders come first).
## Only targets its side can see (section 10): long guns need a spotter.
func _current_target(u: SimUnit) -> SimUnit:
	if u.forced_target:
		var f: SimUnit = unit(u.target_id)
		return f if f != null and _can_shoot(u, f) and u.type.weapon.may_target(f.type.kind) else null
	if not may_fire(u) or (u.is_moving() and not u.attack_move and u.type.weapon.indirect):
		u.target_id = 0
		return null
	var cur: SimUnit = unit(u.target_id)
	if cur != null and _can_shoot(u, cur):
		return cur
	u.target_id = 0
	var best: SimUnit = null
	var best_mult: float = 0.0
	var best_d: int = 0
	for t: SimUnit in units:
		if t.side == u.side or not u.type.weapon.may_target(t.type.kind) or not _can_shoot(u, t):
			continue
		# Shots that cannot get through the armour are not worth firing.
		var m: float = pen_factor(u, t)
		if m <= 0.0:
			continue
		if u.type.weapon.is_area() and _friend_in_blast(u, t.pos):
			continue
		var d: int = (t.pos - u.pos).length_squared()
		# Best penetration first, then the closest; ids break ties.
		if best == null or m > best_mult or (m == best_mult and d < best_d):
			best = t
			best_mult = m
			best_d = d
	if best != null:
		u.target_id = best.id
	return best


## Whether `u`'s stance lets it pick targets of its own right now.
func may_fire(u: SimUnit) -> bool:
	match u.stance:
		SimUnit.Stance.HOLD_FIRE:
			return false
		SimUnit.Stance.RETURN:
			return u.attacked_tick >= 0 and tick - u.attacked_tick <= RETURN_FIRE_TICKS
	return true


## An attack-moving unit stands still while it has something to shoot.
func _engaged(u: SimUnit) -> bool:
	if not u.attack_move or u.target_id == 0:
		return false
	var t: SimUnit = unit(u.target_id)
	return t != null and _can_shoot(u, t)


func _can_shoot(u: SimUnit, t: SimUnit) -> bool:
	return t.is_alive() and t.on_map() and vision.sees(u.side, t) and can_hit(u, t)


## Area weapons do not pick targets on their own when the blast would hit a friend.
func _friend_in_blast(u: SimUnit, impact: Vector2i) -> bool:
	var r: float = float(_splash_subcells(u.type.weapon))
	for v: SimUnit in units:
		if v.side == u.side and v.on_map() and float((v.pos - impact).length_squared()) <= r * r:
			return true
	return false


func _splash_subcells(w: Weapon) -> int:
	return roundi(MapScale.meters_to_cells(w.splash_m, map.config.meters_per_cell) * SUBCELL)


## One shot of `src` landing on `v`: damage, and organization lost to
## suppression. Both shrink with cover and with armour the shot cannot pierce.
func _hit(src: SimUnit, v: SimUnit) -> void:
	var w: Weapon = src.type.weapon
	if src.side != v.side:
		v.attacker_id = src.id
	_strike(src.side, v, shot_damage(src, v), w.suppression * firepower(src) * pen_factor(src, v),
		w.targets == Weapon.Targets.ARMOR_ONLY, src.pos)


## A shot from the soldiers' world landing on card unit `v` (CrossFire):
## card-scale damage, penetration against its armour as for a support shell.
func world_strike(side: int, v: SimUnit, damage: float, penetration: int, suppression: float, anti_armor: bool, from_m: Vector2) -> void:
	var f: float = Weapon.pen_factor(penetration, v.type.armor)
	v.attacker_id = 0
	_strike(side, v, damage * DAMAGE_SCALE * f, suppression * f, anti_armor, _subcells(from_m))


## A drawn shot between the soldiers' world and a card unit (metres).
func add_world_shot(side: int, from_m: Vector2, to_m: Vector2, hit: bool) -> void:
	var s: Shot = Shot.new()
	s.side = side
	s.from = _subcells(from_m)
	s.to = _subcells(to_m)
	s.hit = hit
	s.flown = true
	shots.append(s)


func _subcells(at_m: Vector2) -> Vector2i:
	return Vector2i((at_m / map.config.meters_per_cell * SUBCELL).round())


## A support card's shell or missile landing on `v` (Support): the pacing
## ×0.7 and penetration against `v`'s armour apply as for a unit's shot.
## `anti_armor` hits are halved by 主動防護系統.
func support_strike(side: int, v: SimUnit, damage: float, penetration: int, suppression: float, anti_armor: bool, from: Vector2i) -> void:
	var f: float = Weapon.pen_factor(penetration, v.type.armor)
	v.attacker_id = 0
	v.hurt_by = 0
	_strike(side, v, damage * DAMAGE_SCALE * f, suppression * f, anti_armor, from)


## `dmg` and `sup` before `v`'s cover. A building never loses organization;
## a 附加裝甲 shield soaks damage first.
func _strike(side: int, v: SimUnit, dmg: float, sup: float, anti_armor: bool, from: Vector2i) -> void:
	if not v.is_alive():
		return
	if side != v.side:
		v.attacked_tick = tick
		v.attacked_from = from
	var taken: float = damage_taken(v)
	sup *= taken
	if sup > 0.0 and not v.type.structure:
		v.org = maxf(0.0, v.org - sup)
		v.last_hit_tick = tick
		if v.org <= 0.0 and not v.routing:
			_rout(v, from)
	var raw: float = dmg * taken
	if anti_armor and v.aps_ticks > 0:
		raw *= Support.APS_TAKEN
	if v.shield > 0.0:
		var soaked: float = minf(v.shield, raw)
		v.shield -= soaked
		raw -= soaked
	var dealt: float = minf(raw, v.hp)
	v.hp -= dealt
	if side != v.side and side >= 0 and side < stats.size():
		stats[side].damage += dealt


## Out of organization: drops every order, leaves its position and walks
## slowly back to its spawn zone (or away from `from`) until it rallies.
## Enemies that keep after it can wipe it out, since it does not fire back.
func _rout(u: SimUnit, from: Vector2i) -> void:
	u.routing = true
	u.clear_orders()
	_drop_target(u)
	_stop_work(u)
	u.pending_dest = Vector2i(-1, -1)
	u.hold = SimUnit.Hold.NONE
	_path_to(u, _rout_cell(u, from))


func _rout_cell(u: SimUnit, from: Vector2i) -> Vector2i:
	var home: CellGroup = map.player_spawn if u.side == GameMap.Side.PLAYER else map.enemy_spawn
	if home != null:
		return Vector2i(home.center.round())
	var away: Vector2 = Vector2(u.pos - from)
	away = away.normalized() if away != Vector2.ZERO else Vector2(1.0, 0.0)
	var c: Vector2i = u.cell() + Vector2i((away * std_cells(ROUT_FALLBACK_CELLS)).round())
	return Vector2i(clampi(c.x, 0, map.width - 1), clampi(c.y, 0, map.height - 1))


## Takes dead and retreated units off the field. A unit card is already
## cycling back from when it was played, so dying costs nothing more and a
## retreat only refunds half its cost (its passengers' too). A destroyed
## transport's passengers get out hurt.
func _remove_gone() -> void:
	var leaving: Dictionary[int, bool] = {}
	for u: SimUnit in _home_cells_reached():
		leaving[u.id] = true
		for id: int in u.passengers:
			leaving[id] = true
	var kept: Array[SimUnit] = []
	for u: SimUnit in units:
		if not u.is_alive():
			deaths.append(u)
			battle.note_gone(u, true, tick)
			if u.type.is_object() and not u.is_blueprint():
				stats[1 - u.side].objects_destroyed += 1
			if not u.type.structure:
				_record_kill(u)
			if not u.passengers.is_empty():
				for id: int in u.passengers:
					unit(id).hp *= 1.0 - WRECKED_CARRIER_LOSS
				_eject(u)
			if u.is_convoy():
				# A truck shot up delivers nothing; its card goes straight back.
				sides[u.side].return_card(u.card)
			if u.type.object_id == &"obj_camp":
				supply.mark_dirty()
		elif u.is_convoy() and convoy_arrived(u):
			retreated.append(u)
			battle.note_gone(u, false, tick)
			var cs: SideState = sides[u.side]
			cs.gain(convoy_payout(u.convoy_cells), map.config.supply_cap)
			cs.return_card(u.card)
		elif u.dismantled:
			# An object that became map works (鐵絲網).
			retreated.append(u)
		elif leaving.has(u.id):
			retreated.append(u)
			battle.note_gone(u, false, tick)
			if u.card != &"":
				var s: SideState = sides[u.side]
				s.gain(Card.cost(u.card) * RETREAT_REFUND, map.config.supply_cap)
		else:
			kept.append(u)
	for u: SimUnit in deaths:
		_by_id.erase(u.id)
		if u.is_convoy():
			supply.mark_dirty()
	for u: SimUnit in retreated:
		_by_id.erase(u.id)
		if u.is_convoy():
			supply.mark_dirty()
	units = kept
	if deaths.is_empty() and retreated.is_empty():
		return
	for u: SimUnit in units:
		if u.target_id != 0 and not _by_id.has(u.target_id):
			if u.forced_target:
				u.clear_path()
			_drop_target(u)


## Forest, or next to a building (section 9 extra cover while holding).
func _in_cover(c: Vector2i) -> bool:
	if map.terrain_at(c) == Terrain.Type.FOREST:
		return true
	for off: Vector2i in Pathfinder.DIRS:
		var n: Vector2i = c + off
		if map.in_bounds(n) and map.terrain_at(n) == Terrain.Type.BUILDING:
			return true
	return false


# --- Support cards, buffs and bridges ----------------------------------------

## Units standing on the ground (not riding, not in the air), buildings too.
func ground_units() -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in units:
		if u.on_map() and u.is_alive() and u.type.kind != UnitType.Kind.AIR:
			out.append(u)
	return out


## Middle of `side`'s spawn zone, or of its HQ, in cells.
func home_centre(side: int) -> Vector2:
	var home: CellGroup = _spawn_zone(side)
	if home != null:
		return home.center
	return Vector2(hq[side].pos) / SUBCELL if hq[side] != null else Vector2(map.width, map.height) * 0.5


## A blast for the view to draw (support cards), radius in cells. `shells`:
## the soldiers' world has its own rounds going off there.
func add_blast(side: int, at: Vector2i, radius_cells: float, shells: bool = false) -> void:
	var s: Shot = Shot.new()
	s.side = side
	s.from = at
	s.to = at
	s.splash = roundi(radius_cells * SUBCELL)
	s.flown = soldier_world != null
	shots.append(s)
	if s.flown and not shells:
		var mpc: float = map.config.meters_per_cell
		soldier_world.rounds.show_burst(side, Vector2(at) / SUBCELL * mpc, radius_cells * mpc)


## Standing bridges with a cell within `r` cells of `at` (cells).
func bridges_near(at: Vector2, r: float) -> Array[int]:
	var out: Array[int] = []
	for y: int in range(floori(at.y - r), ceili(at.y + r) + 1):
		for x: int in range(floori(at.x - r), ceili(at.x + r) + 1):
			var c: Vector2i = Vector2i(x, y)
			var b: int = bridges.at(c)
			if b >= 0 and not bridges.broken[b] and not out.has(b) and (Vector2(c) + Vector2(0.5, 0.5)).distance_to(at) <= r + 0.5:
				out.append(b)
	return out


## Shells landing at `at` wear down every bridge within `r` cells once.
func damage_bridges_near(at: Vector2, r: float, amount: float) -> void:
	for b: int in bridges_near(at, r):
		damage_bridge(b, amount)


func damage_bridge(b: int, amount: float) -> void:
	if bridges.damage(b, amount):
		_break_bridge(b)


## Section 4.4: the bridge turns into water. Whoever was on it takes 200 and
## falls in: vehicles are lost, infantry that lives is washed to the nearest
## bank.
func _break_bridge(b: int) -> void:
	if bridges.broken[b]:
		return
	var on_it: Array[SimUnit] = []
	for u: SimUnit in units:
		if u.on_map() and u.is_alive() and not u.type.structure and bridges.at(u.cell()) == b:
			on_it.append(u)
	bridges.set_broken(b)
	_cells_changed(map.bridges[b].cells)
	if soldier_world != null:
		soldier_world.drop_into_water(map.bridges[b].cells, Bridges.FALL_DAMAGE / UnitType.infantry().max_hp)
	for u: SimUnit in on_it:
		_stop_work(u)
		u.hp = 0.0 if u.type.vehicle else maxf(0.0, u.hp - Bridges.FALL_DAMAGE)
		if u.is_alive():
			_drop_target(u)
			u.hold = SimUnit.Hold.NONE
			u.pending_dest = Vector2i(-1, -1)
			u.clear_path()
			_unstick(u, 200)
	_vision_dirty = true


## Shells landing at `at` (cells) on buildings, woods and cover objects
## within `r` cells.
func damage_scenery_near(at: Vector2, r: float, amount: float) -> void:
	var mpc: float = map.config.meters_per_cell
	scenery.blast(at * mpc, r * mpc, amount)


## What came down this tick changes the ground (RUBBLE, FELLED), men beside a
## collapsing building are shaken, and fuel drums and cars go off, which may
## bring down more next tick.
func _update_scenery() -> void:
	if not scenery.has_news():
		return
	var mpc: float = map.config.meters_per_cell
	var fallen: Array = scenery.take_fallen()
	var rubble: Array[Vector2i] = fallen[0]
	var felled: Array[Vector2i] = fallen[1]
	if not rubble.is_empty():
		change_cells(rubble, Terrain.Type.RUBBLE)
		if soldier_world != null:
			Garrison.collapse(soldier_world, rubble)
		for c: Vector2i in rubble:
			cross_fire.shock((Vector2(c) + Vector2(0.5, 0.5)) * mpc, COLLAPSE_SHOCK_M, COLLAPSE_SHOCK)
	if not felled.is_empty():
		change_cells(felled, Terrain.Type.FELLED)
	for b: Scenery.Burst in scenery.take_bursts():
		var at: Vector2 = b.at / mpc
		var r: float = b.radius_m / mpc
		cross_fire.explode(b.at, b.radius_m, b.damage, BURST_PEN, BURST_SUPPRESS)
		scenery.blast(b.at, b.radius_m, b.damage * DAMAGE_SCALE)
		add_blast(GameMap.Side.PLAYER, Vector2i((at * SUBCELL).round()), r, true)


## Changes the ground of `cells` while the match runs: terrain (a
## Terrain.Type), works (a Works.Type) and their durability, each left as it
## is when KEEP. New works start at Works.START_HP unless `works_hp` says
## otherwise. Paths and sight are worked out again for those cells.
func change_cells(cells: Array[Vector2i], terrain: int = KEEP, works: int = KEEP, works_hp: int = KEEP) -> void:
	var changed: Array[Vector2i] = []
	for c: Vector2i in cells:
		if not map.in_bounds(c):
			continue
		var i: int = map.index_of(c)
		if terrain != KEEP:
			map.terrain[i] = terrain
		if works != KEEP:
			map.works[i] = works
			map.works_hp[i] = Works.START_HP[works]
		if works_hp != KEEP:
			map.works_hp[i] = works_hp
		changed.append(c)
	if not changed.is_empty():
		# Works never block sight, so a works-only change keeps the sight cache.
		_cells_changed(changed, terrain != KEEP)


## Every change to the ground ends here: the pathfinder re-reads the cells,
## sight cached around them is dropped (when the change can affect sight) and
## the view is told to redraw.
func _cells_changed(cells: Array[Vector2i], sight: bool = true) -> void:
	_pathfinder.refresh(cells)
	if soldier_world != null:
		soldier_world.refresh_ground(cells)
	_shared_paths.clear()
	if sight:
		vision.invalidate(cells)
		_vision_dirty = true
		supply.cells_changed(cells)
	map_revision += 1


## Shells landing at `at` (cells) wear down the works on every cell whose
## centre is within `r` cells; works at 0 are gone (a trench filled in, wire
## cut).
func damage_works_near(at: Vector2, r: float, amount: float) -> void:
	var cells: Array[Vector2i] = []
	for y: int in range(floori(at.y - r), ceili(at.y + r) + 1):
		for x: int in range(floori(at.x - r), ceili(at.x + r) + 1):
			var c: Vector2i = Vector2i(x, y)
			if (Vector2(c) + Vector2(0.5, 0.5)).distance_to(at) <= r + 0.5:
				cells.append(c)
	damage_works_cells(cells, amount)


## Takes `amount` off the works on each of `cells` once.
func damage_works_cells(cells: Array[Vector2i], amount: float) -> void:
	var dmg: int = roundi(amount)
	if dmg <= 0:
		return
	var gone: Array[Vector2i] = []
	for c: Vector2i in cells:
		if not map.in_bounds(c):
			continue
		var i: int = map.index_of(c)
		if map.works[i] == Works.Type.NONE:
			continue
		map.works_hp[i] -= dmg
		if map.works_hp[i] <= 0:
			gone.append(c)
	if not gone.is_empty():
		change_cells(gone, KEEP, Works.Type.NONE)


## Cells of a works line from `a` to `b` (FieldWorks.line).
func works_line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	return FieldWorks.line(map, a, b)


## Infantry in `group` shares out the cells of the line, every n-th cell each,
## and works through them in order.
func _run_build(group: Array[SimUnit], cmd: SimCommand) -> void:
	if not FieldWorks.is_buildable_kind(cmd.works) or not map.in_bounds(cmd.target):
		return
	var diggers: Array[SimUnit] = []
	for u: SimUnit in group:
		if u.type.can_dig():
			diggers.append(u)
	var cells: Array[Vector2i] = [cmd.target]
	if FieldWorks.is_line_kind(cmd.works) and map.in_bounds(cmd.target2):
		cells = works_line(cmd.target, cmd.target2)
	for k: int in diggers.size():
		var u: SimUnit = diggers[k]
		u.works_kind = cmd.works
		u.works_queue = []
		for i: int in cells.size():
			if i % diggers.size() == k:
				u.works_queue.append(cells[i])
		_ready_for_works(u)


## Stops whatever the unit was doing so it can go and work.
func _ready_for_works(u: SimUnit) -> void:
	u.clear_path()
	_drop_target(u)
	u.pending_dest = Vector2i(-1, -1)
	if u.hold == SimUnit.Hold.ENTERING:
		u.hold = SimUnit.Hold.NONE
	elif u.hold == SimUnit.Hold.HELD:
		u.hold = SimUnit.Hold.LEAVING
		u.hold_ticks = HOLD_LEAVE_TICKS


## Infantry with field works queued walks next to the first cell still to
## do and starts on it; cells it cannot reach or that need nothing are
## skipped.
func _next_works(u: SimUnit) -> void:
	while not u.works_queue.is_empty() and not FieldWorks.needs_work(map, u.works_queue[0], u.works_kind):
		u.works_queue.pop_front()
	if u.works_queue.is_empty() or not u.can_move() or u.routing:
		return
	var c: Vector2i = u.works_queue[0]
	var d: Vector2i = (u.cell() - c).abs()
	if maxi(d.x, d.y) <= 1:
		u.clear_path()
		u.work = SimUnit.Work.BUILD
		u.work_ticks = work_total_ticks(u)
		u.work_since = tick
		return
	if u.is_moving():
		return
	_path_to(u, c)
	var end: Vector2i = u.destination()
	var e: Vector2i = (end - c).abs()
	if maxi(e.x, e.y) > 1:
		u.clear_path()
		u.works_queue.pop_front()


## 主動防護系統, 裝甲突擊, 強行軍 and 火力壓制 wear off.
func _update_buffs(u: SimUnit) -> void:
	if u.aps_ticks > 0:
		u.aps_ticks -= 1
	if u.boost_ticks > 0:
		u.boost_ticks -= 1
	if u.rapid_ticks > 0:
		u.rapid_ticks -= 1
	if u.tired_ticks > 0:
		u.tired_ticks -= 1


## Infantry (section 4.4): on a standing bridge it plants a charge, next to
## a broken one it rebuilds it for 3 supply. It stops where it is.
func _start_work(u: SimUnit) -> void:
	if not u.type.can_dig():
		return
	if u.work == SimUnit.Work.BUILD or not u.works_queue.is_empty():
		_stop_work(u)
	if u.work != SimUnit.Work.NONE:
		return
	var b: int = bridges.at(u.cell())
	if b >= 0 and not bridges.broken[b]:
		u.work = SimUnit.Work.DEMOLISH
		u.work_ticks = work_total_ticks(u)
	else:
		b = bridges.broken_near(u.cell())
		if b < 0:
			_start_wire_cutting(u)
			return
		if sides[u.side].supply < Bridges.REPAIR_COST:
			return
		sides[u.side].supply -= Bridges.REPAIR_COST
		u.work = SimUnit.Work.REPAIR
		u.work_ticks = work_total_ticks(u)
	u.work_bridge = b
	u.work_since = tick
	u.clear_path()
	_drop_target(u)
	u.pending_dest = Vector2i(-1, -1)


## Length of the work `u` is doing now, in ticks (for progress rings); its
## group's bonuses make field works and bridge repairs quicker.
static func work_total_ticks(u: SimUnit) -> int:
	match u.work:
		SimUnit.Work.DEMOLISH:
			return Bridges.PLANT_TICKS
		SimUnit.Work.REPAIR:
			return ceili(Bridges.REPAIR_TICKS / u.mods.mult(UnitMods.Stat.REPAIR_SPEED))
		SimUnit.Work.BUILD:
			var pace: float = u.mods.total(UnitMods.Stat.WORKS_SPEED)
			if u.works_kind == Works.Type.TRENCH or u.works_kind == Works.Type.WIRE:
				pace += u.mods.total(UnitMods.Stat.TRENCH_WIRE_SPEED)
			return ceili(FieldWorks.work_ticks(u.works_kind) / maxf(UnitMods.MIN_MULT, 1.0 + pace))
	return 1


## No bridge to work on: cut the wire on and around its cell.
func _start_wire_cutting(u: SimUnit) -> void:
	var queue: Array[Vector2i] = []
	for off: Vector2i in slot_offsets(1):
		if maxi(absi(off.x), absi(off.y)) <= 1 and FieldWorks.needs_work(map, u.cell() + off, Works.Type.NONE):
			queue.append(u.cell() + off)
	if queue.is_empty():
		return
	u.works_kind = Works.Type.NONE
	u.works_queue = queue
	_ready_for_works(u)


## Calls work off (field works still queued too); an unfinished repair gives
## its supply back.
func _stop_work(u: SimUnit) -> void:
	if u.work == SimUnit.Work.REPAIR:
		sides[u.side].gain(Bridges.REPAIR_COST, map.config.supply_cap)
	u.work = SimUnit.Work.NONE
	u.work_ticks = 0
	u.work_bridge = -1
	u.works_queue = []


## Getting hit or the bridge changing under them calls the work off.
func _update_work(u: SimUnit) -> void:
	if u.work == SimUnit.Work.NONE:
		if not u.works_queue.is_empty():
			_next_works(u)
		return
	if u.work == SimUnit.Work.BUILD:
		_update_works_cell(u)
		return
	var want_broken: bool = u.work == SimUnit.Work.REPAIR
	if u.last_hit_tick >= u.work_since or u.routing or bridges.broken[u.work_bridge] != want_broken:
		_stop_work(u)
		return
	u.work_ticks -= 1
	if u.work_ticks > 0:
		return
	var b: int = u.work_bridge
	if u.work == SimUnit.Work.DEMOLISH:
		bridges.fuses.append([b, Bridges.FUSE_TICKS])
	else:
		bridges.rebuild(b)
		_cells_changed(map.bridges[b].cells)
	u.work = SimUnit.Work.NONE
	u.work_ticks = 0
	u.work_bridge = -1


## One tick on a field works cell; done, the cell changes and the unit
## moves on to the next one.
func _update_works_cell(u: SimUnit) -> void:
	if u.last_hit_tick >= u.work_since or u.routing or u.works_queue.is_empty():
		_stop_work(u)
		return
	u.work_ticks -= 1
	if u.work_ticks > 0:
		return
	var c: Vector2i = u.works_queue.pop_front()
	u.work = SimUnit.Work.NONE
	u.work_ticks = 0
	if FieldWorks.needs_work(map, c, u.works_kind):
		change_cells([c] as Array[Vector2i], KEEP, u.works_kind)


# --- Queued moves and reacting to fire ---------------------------------------

## Starts the next queued move once the current one is done; an attack-move
## ends with its last leg.
func _update_waypoints(u: SimUnit) -> void:
	if u.is_moving() or u.routing or u.retreating or u.forced_target or not u.can_move() \
			or u.pending_dest != Vector2i(-1, -1):
		return
	if u.waypoints.is_empty():
		u.attack_move = false
		u.arrow_group = 0
		u.speed_cap_mps = 0.0
		return
	var w: Vector3i = u.waypoints.pop_front()
	u.attack_move = w.z == 1
	_path_to(u, Vector2i(w.x, w.y))


## Units shot at this tick that sit idle and cannot answer: advance on an
## enemy they can see and hurt, otherwise back off away from the fire.
## Hold fire means staying hidden, so those units keep still.
func _react() -> void:
	for u: SimUnit in units:
		if u.attacked_tick != tick or not _may_react(u):
			continue
		var cur: SimUnit = unit(u.target_id)
		if cur != null and _can_shoot(u, cur):
			continue
		u.react_tick = tick
		var a: SimUnit = unit(u.attacker_id)
		if a != null and _worth_engaging(u, a):
			u.attack_move = true
			_path_to(u, a.cell())
			continue
		var away: Vector2 = Vector2(u.pos - u.attacked_from)
		if away == Vector2.ZERO:
			away = home_centre(u.side) * SUBCELL - Vector2(u.pos)
		if away == Vector2.ZERO:
			continue
		var want: Vector2i = u.cell() + Vector2i((away.normalized() * std_cells(REACT_FALLBACK_CELLS)).round())
		for off: Vector2i in slot_offsets(9):
			if Movement.passable(map, want + off, u.type.vehicle):
				_path_to(u, want + off)
				break


func _may_react(u: SimUnit) -> bool:
	return (u.on_map() and u.is_alive() and not u.type.structure and not u.is_convoy() and not u.routing
		and not u.retreating and u.can_move() and not u.is_moving() and not u.forced_target
		and u.stance != SimUnit.Stance.HOLD_FIRE and u.work == SimUnit.Work.NONE and u.works_queue.is_empty()
		and u.board_id == 0 and u.unload_ticks == 0 and u.pending_dest == Vector2i(-1, -1)
		and tick - u.react_tick >= REACT_COOLDOWN_TICKS)


## A direct-fire enemy `u` sees, can hurt, and is not too far past its range.
func _worth_engaging(u: SimUnit, a: SimUnit) -> bool:
	if u.type.weapon == null or not a.on_map() or a.type.structure or not u.type.weapon.may_target(a.type.kind):
		return false
	if a.type.weapon != null and a.type.weapon.indirect:
		return false
	if pen_factor(u, a) <= 0.0 or not vision.sees(u.side, a):
		return false
	var d: float = Vector2(a.pos - u.pos).length() / SUBCELL
	return d <= range_cells(u, a) + std_cells(REACT_ADVANCE_CELLS)


# --- Attack arrows -----------------------------------------------------------

## An attack arrow: the group attack-moves together at its slowest member's
## pace and halts as a whole while any member stops to fight.
func _start_arrow(group: Array[SimUnit]) -> void:
	if group.is_empty():
		return
	var slowest: float = INF
	var key: int = group[0].id
	for u: SimUnit in group:
		slowest = minf(slowest, speed_mps(u))
		key = mini(key, u.id)
	for u: SimUnit in group:
		u.arrow_group = key
		u.speed_cap_mps = slowest


## Arrow groups that have a member fighting this tick.
func _update_arrows() -> void:
	_halted.clear()
	for u: SimUnit in units:
		if u.arrow_group != 0 and _engaged(u):
			_halted[u.arrow_group] = true


func _group_halted(u: SimUnit) -> bool:
	return u.arrow_group != 0 and _halted.has(u.arrow_group)
