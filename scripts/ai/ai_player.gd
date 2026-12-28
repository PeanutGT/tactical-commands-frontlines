class_name AiPlayer
extends RefCounted
## Rule-based opponent (docs/core_redesign.md section 8). Once a second it
## looks at what its side may know (its own units, cards and generals'
## reports, enemies its side sees now, who holds each point, the battle
## index) and sends commands, nothing else, so it plays under the same fog,
## control-zone and card rules as the player.
##
## It starts from its own 編成 (AiLoadout: generals, unit types, skill
## cards; setup()). Its groups (AiGroups) get orders and battle plans
## (AiGenerals), deploy orders (light, medium and heavy by turns) join the
## group that wants the unit most, the skill cards in its hand are played
## when the situation calls for them (AiSkills for the big ones), and
## objects go down at the front with infantry walked over to build them
## (AiObjects). Units outside any group (idle slot, or a side without
## generals) it still moves one by one, as before the generals.
##
## Difficulty changes only how it reacts and lays out its forces (section
## 8): how late its orders arrive, how often and how eagerly it uses skill
## cards, how far ahead its recon screens and whether its assaults flank a
## defended point. Matches still replay: nothing here draws on chance.

enum Difficulty { EASY, NORMAL, HARD }
## A group's job (role_of).
enum Role { ASSAULT, HOLD, RECON, SUPPORT }

const NAMES: Array[String] = ["簡單", "普通", "困難"]
const THINK_TICKS: int = Simulation.TICK_RATE
## Orders reach the field this many ticks after the AI decides them.
const REACTION_TICKS: Array[int] = [2 * Simulation.TICK_RATE, Simulation.TICK_RATE / 2, 0]
## How often it looks at its skill cards (seconds).
const SKILL_EVERY_SEC: Array[int] = [5, 2, 1]
## Seen enemies close together it takes for a line barrage.
const CLUSTER_MIN: Array[int] = [5, 4, 3]
## Whether it drops paratroopers (空降增援) at all.
const AIRBORNE: Array[bool] = [false, true, true]
## Seen enemies on a point that make an assault group flank it instead of
## attacking head on; 0 never flanks.
const FLANK_DEFENDERS: Array[int] = [0, 3, 2]
## How far from the front point towards the next target the recon group
## screens (share of the way).
const SCREEN_AHEAD: Array[float] = [0.0, 0.35, 0.5]
## Section 12: push for the enemy HQ once field weight reaches this share of
## the cap (70 of the maps' 200).
const ATTACK_AT: float = 0.35
## A point or the HQ counts as attacked with a seen enemy this close (cells).
const THREAT_CELLS: float = 8.0
## Units this close to an attacked place are pulled back to it (cells).
const DEFEND_REACH_CELLS: float = 25.0
## When sharing out points, each unit already sent there counts as this many
## cells further away, so groups spread over several points.
const CROWD_CELLS: float = 15.0
## Infantry on a held point digs in when no other point needs it.
const GARRISON_CELLS: float = 3.0
## How often idle infantry looks for a point to dig in at.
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
## While its side trails on the score, points worth more than most count as
## down to this share of their distance when idle units pick where to go.
const WORTH_PULL: float = 0.5
## Longest barrage line the AI draws, cells (Support caps it too).
const BARRAGE_SPAN_CELLS: float = 8.0
## Own men stay at least this far from the edge of its own shells (cells).
const SHELL_MARGIN_CELLS: float = 1.0
## Deploy order picks: a side with no infantry but object cards to build wants
## some this much more.
const FIRST_BUILDER_SCORE: float = 12.0
## Up to this much more for the emptiest group, going down to nothing at
## FULL_GROUP units and below it past that.
const ROOM_SCORE: float = 3.0
const FULL_GROUP: int = 10
## The deploy orders are always at hand, so it goes through them in this
## order and saves up for the next one; else it would only ever play the
## cheapest.
const ORDER_CYCLE: Array[StringName] = [&"deploy_light", &"deploy_medium", &"deploy_heavy", &"deploy_medium"]
## A skill card wanted at least this much is worth saving up for, once
## between two deploy orders.
const SAVE_SCORE: float = 15.0
## It only saves when what is missing comes in within this time, upkeep paid.
const SAVE_MAX_SEC: float = 60.0
const SKILL_SCORE: Dictionary[StringName, float] = {&"emergency_withdraw": 25.0, &"line_barrage": 21.0, &"airborne_reinforce": 8.0}

var sim: Simulation
var side: int = GameMap.Side.ENEMY
var difficulty: Difficulty = Difficulty.NORMAL
var generals: AiGenerals
var commander: AiCommander
var strike: AiStrike
## Off: every assault group goes for the nearest target on its own, and one
## group answers each threat (to compare).
var plans_attacks: bool = true
var skills: AiSkills
var objects: AiObjects
var groups: AiGroups
var posts: AiPosts
var hospital: AiHospital

## Orders decided but not yet sent: [tick due, SimCommand].
var _queue: Array = []
## Last cell each unit was sent to, so idle orders are not repeated.
var _sent: Dictionary[int, Vector2i] = {}
## Next in ORDER_CYCLE.
var _cycle: int = 0
## It is saving up for a skill card.
var _saving: bool = false
## The last card it paid for was a skill card: a deploy order is next.
var _skill_last: bool = false
## A deploy order was played since the last object was put down.
var _deploy_last: bool = false
## Squads at work on blueprints this second (AiObjects); left alone.
var _reserved: Dictionary[int, bool] = {}


func _init(p_sim: Simulation, p_side: int, p_difficulty: Difficulty, _seed_value: int = 0) -> void:
	sim = p_sim
	side = p_side
	difficulty = p_difficulty
	generals = AiGenerals.new(self)
	commander = AiCommander.new(self)
	strike = AiStrike.new(self)
	skills = AiSkills.new(self)
	objects = AiObjects.new(self)
	posts = AiPosts.new(self)
	hospital = AiHospital.new(self)
	groups = AiGroups.new(self)


## Sets `side` of `s` up with the AI's own 編成 (AiLoadout): deck, unit
## types and generals. Returns what was refused (empty when
## all went in). Call before the first tick.
static func setup(s: Simulation, p_side: int, seed_value: int, catalog: GeneralCatalog = GeneralCatalog.shared()) -> Array[String]:
	var cfg: MapConfig = s.map.config
	return AiLoadout.make(catalog, cfg.deck_size, seed_value).start_side(s, p_side, catalog)


## The job of group `g`: what the specialty it is set up for
## (BattleSetup.GROUP_JOBS) does best.
static func role_of(g: int) -> Role:
	match BattleSetup.job_of(g):
		General.Specialty.ARMOR:
			return Role.ASSAULT
		General.Specialty.GUERRILLA:
			return Role.HOLD
		General.Specialty.RECON:
			return Role.RECON
	return Role.SUPPORT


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
	_reserved = objects.update_builders()
	posts.update(_reserved)
	hospital.update(_reserved)
	if sim.armies[side] != null:
		commander.look()
	groups.think(_reserved)
	_play_card()
	if sim.armies[side] != null:
		_assign_idle()
		generals.think()
	var busy: Dictionary[int, bool] = _dig_in()
	busy.merge(_defend())
	_advance(busy)


## Sends `cmd` after this difficulty's reaction delay.
func send(cmd: SimCommand) -> void:
	var delay: int = REACTION_TICKS[difficulty]
	if delay <= 0:
		sim.issue(cmd)
	else:
		_queue.append([sim.tick + delay, cmd])


func _send(cmd: SimCommand) -> void:
	send(cmd)


func skill_every_ticks() -> int:
	return SKILL_EVERY_SEC[difficulty] * Simulation.TICK_RATE


func cluster_min() -> int:
	return CLUSTER_MIN[difficulty]


func drops_paratroopers() -> bool:
	return AIRBORNE[difficulty]


func can_flank() -> bool:
	return FLANK_DEFENDERS[difficulty] > 0


## Whether an assault on `target` should flank it: this difficulty flanks,
## and its side sees at least FLANK_DEFENDERS enemies on it.
func flanks(target: Vector2i) -> bool:
	var need: int = FLANK_DEFENDERS[difficulty]
	if need <= 0:
		return false
	var n: int = 0
	for p: Vector2 in enemy_spots():
		if p.distance_to(Vector2(target)) <= THREAT_CELLS:
			n += 1
	return n >= need


## Where the recon group screens: SCREEN_AHEAD of the way from the front
## point `front` to the nearest target.
func screen_cell(front: Vector2, targets: Array[Vector2i]) -> Vector2i:
	var goal: Vector2 = Vector2(targets[0])
	for t: Vector2i in targets:
		if front.distance_squared_to(Vector2(t)) < front.distance_squared_to(goal):
			goal = Vector2(t)
	return clamp_cell(front.lerp(goal, SCREEN_AHEAD[difficulty]))


## Centres of the points the side holds, nearest the enemy HQ first.
func held_points_by_front() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] == side:
			out.append(sim.map.pois[i].center)
	var enemy: Vector2 = Vector2(enemy_hq_cell())
	out.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		var da: float = a.distance_squared_to(enemy)
		var db: float = b.distance_squared_to(enemy)
		return da < db or (da == db and (a.x < b.x or (a.x == b.x and a.y < b.y))))
	return out


## The HQ and held points with a seen enemy within THREAT_CELLS, the most
## threatened first.
func threatened_places() -> Array[Vector2]:
	var places: Array[Vector2] = []
	if sim.hq[side] != null:
		places.append(cells_of(sim.hq[side]))
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] == side:
			places.append(sim.map.pois[i].center)
	var enemies: Array[Vector2] = enemy_spots()
	var out: Array[Vector2] = []
	var counts: Dictionary[Vector2, int] = {}
	for p: Vector2 in places:
		var n: int = 0
		for e: Vector2 in enemies:
			if e.distance_to(p) <= THREAT_CELLS:
				n += 1
		if n > 0:
			out.append(p)
			counts[p] = n
	out.sort_custom(func(a: Vector2, b: Vector2) -> bool: return counts[a] > counts[b])
	return out


## Whether group `g` reported `kind` within the last `sec` seconds.
func has_fresh_report(g: int, kind: GroupReport.Kind, sec: float) -> bool:
	var a: Army = sim.armies[side]
	if a == null:
		return false
	for r: GroupReport in a.reports:
		if r.group == g and r.kind == kind and sim.tick - r.tick <= roundi(sec * Simulation.TICK_RATE):
			return true
	return false


## Units in the idle slot (infantry from the setup, paratroopers) join the
## group that suits them best, those with fewer units first.
func _assign_idle() -> void:
	var a: Army = sim.armies[side]
	var units: Array[GroupUnit] = sim.group_units()
	var added: PackedInt32Array = PackedInt32Array()
	for g: int in groups.count:
		added.append(a.card_count(g, units) + Training.count_for(sim, side, g))
	var by_group: Dictionary[int, PackedInt32Array] = {}
	# The vehicles of one section stay together.
	var section_group: Dictionary[int, int] = {}
	var idle: Array[GroupUnit] = []
	idle.append_array(_army())
	idle.append_array(sim.squads_of(side))
	idle.append_array(sim.vehicles_of(side))
	for u: GroupUnit in idle:
		if a.group(u.id) != Army.IDLE or not a.eligible(u) or (u is SimUnit and (u as SimUnit).routing) or _reserved.has(u.id):
			continue
		var best: int = section_group.get(u.section_key(), -1)
		if best < 0:
			var best_score: float = -INF
			for g: int in groups.count:
				var score: float = generals.type_fit(g, u.type) + ROOM_SCORE * _room(added[g])
				if score > best_score:
					best = g
					best_score = score
			section_group[u.section_key()] = best
			added[best] += 1
		if not by_group.has(best):
			by_group[best] = PackedInt32Array()
		by_group[best].append(u.id)
	for g: int in by_group.keys():
		send(SimCommand.assign(side, by_group[g], g))


## How much room a group of `cards` units still has (ROOM_SCORE).
static func _room(cards: int) -> float:
	return 1.0 - float(cards) / FULL_GROUP


# --- What the AI may look at ------------------------------------------------

## Its units, squads and vehicles on the map.
func own_units() -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	out.append_array(_army())
	if sim.soldier_world != null:
		out.append_array(sim.squads_of(side))
		out.append_array(sim.vehicles_of(side))
	return out


## Own units that take orders.
func _army() -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if u.side == side and u.on_map() and not u.type.structure and not u.is_convoy() and not u.retreating:
			out.append(u)
	return out


## Own units the AI moves one by one: not following a group's orders, not building.
func _free() -> Array[SimUnit]:
	var a: Army = sim.armies[side]
	var out: Array[SimUnit] = []
	for u: SimUnit in _army():
		if not _reserved.has(u.id) and (a == null or not a.under_orders(u.id)):
			out.append(u)
	return out


## Enemy units its side sees now, buildings left out.
func seen_enemies() -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if u.side != side and u.on_map() and not u.type.structure and sim.vision.sees(side, u):
			out.append(u)
	return out


func _seen_enemies() -> Array[SimUnit]:
	return seen_enemies()


## Enemy squads and vehicles its side sees now (riders left out).
func seen_world_enemies() -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	if sim.soldier_world == null:
		return out
	for sq: Squad in sim.squads_of(1 - side):
		if sq.riding == null and sim.vision.sees_id(side, sq.id, sq.side):
			out.append(sq)
	for v: CombatVehicle in sim.vehicles_of(1 - side):
		if sim.vision.sees_id(side, v.id, v.side):
			out.append(v)
	return out


## Where every seen enemy stands (cells): card units, squads and vehicles.
func enemy_spots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for e: SimUnit in seen_enemies():
		out.append(_cells(e))
	for e: GroupUnit in seen_world_enemies():
		out.append(sim.world_cells(e))
	return out


## Seen enemies it may shell: shells hit friend and foe, so none with its
## own men within the shells' reach and SHELL_MARGIN_CELLS more.
func shell_spots() -> Array[Vector2]:
	var own: Array[Vector2] = own_spots(false)
	var clear: float = sim.std_cells(Support.ARTILLERY_RADIUS) + SHELL_MARGIN_CELLS
	return enemy_spots().filter(func(p: Vector2) -> bool:
		return not own.any(func(o: Vector2) -> bool: return o.distance_to(p) <= clear))


## Where its own card units, squads and vehicles stand (cells); with
## `armor_only` armour cards only.
func own_spots(armor_only: bool) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for u: SimUnit in _army():
		if not armor_only or u.type.kind == UnitType.Kind.ARMOR:
			out.append(_cells(u))
	if sim.soldier_world != null:
		if not armor_only:
			for sq: Squad in sim.squads_of(side):
				if sq.riding == null:
					out.append(sim.world_cells(sq))
		for v: CombatVehicle in sim.vehicles_of(side):
			if not armor_only or v.type.kind == UnitType.Kind.ARMOR:
				out.append(sim.world_cells(v))
	return out


## The spot with the most others within 3 cells, (-1, -1) for none; with
## `allow_alone` false a lone one does not count.
static func densest_spot(spots: Array[Vector2], allow_alone: bool) -> Vector2:
	var best: Vector2 = Vector2(-1, -1)
	var best_n: int = 0 if allow_alone else 1
	for i: int in spots.size():
		var n: int = 0
		for j: int in spots.size():
			if i != j and spots[i].distance_to(spots[j]) <= 3.0:
				n += 1
		if (allow_alone and best.x < 0.0) or n > best_n:
			best = spots[i]
			best_n = n
	return best


static func cells_of(u: SimUnit) -> Vector2:
	return Vector2(u.pos) / Simulation.SUBCELL


static func _cells(u: SimUnit) -> Vector2:
	return cells_of(u)


func enemy_hq_cell() -> Vector2i:
	var h: SimUnit = sim.hq[1 - side]
	if h != null:
		return h.cell()
	return Vector2i(sim.home_centre(1 - side).floor())


func _enemy_hq_cell() -> Vector2i:
	return enemy_hq_cell()


# --- Cards --------------------------------------------------------------------

## Section 12 rule 1: spend whenever it can, on the best-scoring of the
## next deploy order (_deploy_option), a skill card in the hand and a field
## object to build (AiObjects). Skill cards are looked at every
## SKILL_EVERY_SEC; one worth SAVE_SCORE it cannot pay for yet is saved for.
func _play_card() -> void:
	var s: SideState = sim.sides[side]
	var enemies: Array[SimUnit] = seen_enemies()
	var options: Array[Array] = []  # [slot, card, cell, cell2, score, unit type, group]
	var look: bool = sim.tick % skill_every_ticks() == 0
	if look:
		_saving = false
	for slot: int in s.hand.size():
		var card: StringName = s.hand[slot]
		if card == SideState.EMPTY or (not look and Card.is_support(card)):
			continue
		var short: bool = s.supply < Card.cost(card)
		if short and (Card.is_unit(card) or _skill_last):
			continue
		var plan: Array = _plan_unit(card, enemies) if Card.is_unit(card) else _plan_support(card, enemies)
		if plan.is_empty():
			continue
		if short:
			_saving = _saving or (plan[2] >= SAVE_SCORE
					and Card.cost(card) - s.supply <= sim.supply_rate(side) * SAVE_MAX_SEC)
			continue
		if sim.can_deploy(side, slot, card, plan[0], plan[1]) != Simulation.Deploy.OK:
			continue
		options.append([slot, card, plan[0], plan[1], plan[2], &"", Army.IDLE])
	if not _saving:
		# Nor may cheap objects keep it from ever paying for the next order.
		var wait: bool = not _deploy_last and _saves_for_order(enemies)
		var sites: int = 0
		for id: StringName in AiObjects.WANTED if not wait else [] as Array[StringName]:
			if s.supply < FieldObject.cost(id):
				continue
			var o: Array = objects.plan(id, enemies)
			if not o.is_empty():
				options.append([-1, id, o[0], Vector2i(-1, -1), o[1], &"", Army.IDLE])
				sites += 1
		# Troops nearly always score more: an object it can pay for gets its
		# turn after each of them.
		var next: Array = _deploy_option(enemies) if sites == 0 or not _deploy_last else []
		if not next.is_empty():
			options.append(next)
	if options.is_empty():
		return
	var pick: Array = options[0]
	for o: Array in options:
		if o[4] > pick[4]:
			pick = o
	if Card.is_deploy(pick[1]):
		while ORDER_CYCLE[_cycle] != pick[1]:
			_cycle = (_cycle + 1) % ORDER_CYCLE.size()
		_cycle = (_cycle + 1) % ORDER_CYCLE.size()
		_skill_last = false
		_deploy_last = true
		send(SimCommand.deploy_order(side, -1, pick[1], pick[2], pick[5], pick[6]))
	elif FieldObject.is_object(pick[1]):
		_deploy_last = false
		objects.build(pick[1], pick[2])
	else:
		_skill_last = Card.is_support(pick[1])
		_saving = false
		send(SimCommand.deploy(side, pick[0], pick[1], pick[2], pick[3]))


## The next deploy order with a unit to field costs more than there is, but
## will be paid for within SAVE_MAX_SEC.
func _saves_for_order(enemies: Array[SimUnit]) -> bool:
	for i: int in ORDER_CYCLE.size():
		var order: StringName = ORDER_CYCLE[(_cycle + i) % ORDER_CYCLE.size()]
		if not _deploy_candidates(order, enemies).is_empty():
			var short: float = DeployOrder.cost(order, sim.armies[side]) - sim.sides[side].supply
			return short > 0.0 and short <= sim.supply_rate(side) * SAVE_MAX_SEC
	return false


## The option (_play_card) for the next deploy order of ORDER_CYCLE that has
## a unit to field, or [] while it cannot pay for it yet.
func _deploy_option(enemies: Array[SimUnit]) -> Array:
	var supply: float = sim.sides[side].supply
	for i: int in ORDER_CYCLE.size():
		var order: StringName = ORDER_CYCLE[(_cycle + i) % ORDER_CYCLE.size()]
		var candidates: Array[Array] = _deploy_candidates(order, enemies)
		if candidates.is_empty():
			continue
		if supply < DeployOrder.cost(order, sim.armies[side]):
			return []
		var plan: Array = _plan_deploy(order, candidates)
		return [] if plan.is_empty() else [-1, order, plan[0], plan[1], plan[2], plan[3], plan[4]]
	return []


## [cell, cell2, score, unit type, group] for a deploy order (section 7):
## the best-scoring type it may field (as a unit card, _plan_unit) into the
## group that suits it best (AiGenerals.type_fit, room left, builders
## wanted); with no generals, into the idle slot. [] when none fits now.
## A place to train is only looked for, best first, until one of `candidates`
## (_deploy_candidates) can be played.
func _plan_deploy(card: StringName, candidates: Array[Array]) -> Array:
	var cells: Dictionary[String, Vector2i] = {}
	for c: Array in candidates:
		var t: UnitType = UnitType.of(c[1])
		var key: String = "%s/%d" % [t.vehicle, c[2]]
		if not cells.has(key):
			cells[key] = _training_cell(t.vehicle, c[2])
		var cell: Vector2i = cells[key]
		if cell.x < 0:
			continue
		if sim.can_deploy(side, -1, card, cell, Vector2i(-1, -1), c[1], c[2]) == Simulation.Deploy.OK:
			return [cell, Vector2i(-1, -1), c[0], c[1], c[2]]
	return []


## [score, unit type, group] for each type deploy order `card` may field
## under the weight cap, best first.
func _deploy_candidates(card: StringName, enemies: Array[SimUnit]) -> Array[Array]:
	var a: Army = sim.armies[side]
	var into: Array[int] = [Army.IDLE]
	if a != null:
		into.assign(range(groups.count))
	var no_builders: bool = objects.builders_on_field().is_empty() and not sim.trainings.any(func(o: Training) -> bool:
		return o.side == side and UnitType.of(o.unit_type).can_dig())
	var units: Array[GroupUnit] = []
	if a != null:
		units = sim.group_units()
	var weight: int = sim.committed_weight(side)
	var left: float = AiUpkeep.net(sim, side)
	var candidates: Array[Array] = []  # [score, unit type, group]
	for g: int in into:
		var room: float = 0.0
		if g != Army.IDLE:
			room = ROOM_SCORE * _room(a.card_count(g, units) + Training.count_for(sim, side, g))
		for id: StringName in DeployOrder.choices(card, a, g, sim.sides[side].roster):
			var t: UnitType = UnitType.of(id)
			if weight + (a.weight_of(t) if a != null else t.weight) > sim.map.config.weight_cap or not AiUpkeep.can_keep(id, left):
				continue
			var score: float = unit_score(t, enemies, seen_world_enemies()) + room
			if g != Army.IDLE:
				score += generals.type_fit(g, t)
			if no_builders and t.can_dig():
				score += FIRST_BUILDER_SCORE
			candidates.append([score, id, g])
	candidates.sort_custom(func(x: Array, y: Array) -> bool:
		return x[0] > y[0] or (x[0] == y[0] and (str(x[1]) < str(y[1]) or (x[1] == y[1] and x[2] < y[2]))))
	return candidates


## [cell, cell2, score] for a unit card, or [] when it does not fit now. Seen
## armour calls for anti-tank weapons, a lot of seen infantry for armoured
## personnel carriers, otherwise the dearest unit goes first.
func _plan_unit(card: StringName, enemies: Array[SimUnit], group: int = Army.IDLE) -> Array:
	var t: UnitType = UnitType.of(card)
	if sim.committed_weight(side) + t.weight > sim.map.config.weight_cap or not AiUpkeep.can_keep(card, AiUpkeep.net(sim, side)):
		return []
	var cell: Vector2i = _deploy_cell(t.vehicle, group)
	if cell == Vector2i(-1, -1):
		return []
	return [cell, Vector2i(-1, -1), unit_score(t, enemies, seen_world_enemies())]


## How much the AI wants unit type `t` now: its cost, plus a lot for
## anti-tank weapons while it sees enemy armour, or for armoured personnel
## carriers while it sees a lot of infantry.
static func unit_score(t: UnitType, enemies: Array[SimUnit], world: Array[GroupUnit] = []) -> float:
	var armor: int = 0
	var infantry: int = 0
	var seen: Array[GroupUnit] = []
	seen.append_array(enemies)
	# A section's vehicles count once, as the card would.
	var sections: Dictionary[int, bool] = {}
	for e: GroupUnit in world:
		if not sections.has(e.section_key()):
			sections[e.section_key()] = true
			seen.append(e)
	for e: GroupUnit in seen:
		if e.type.kind == UnitType.Kind.ARMOR:
			armor += 1
		elif e.type.kind == UnitType.Kind.INFANTRY:
			infantry += 1
	var score: float = float(t.cost)
	if armor > 0 and t.weapon != null and t.weapon.penetration >= 12:
		score += 10.0
	elif infantry >= 3 and t.transport_capacity > 0:
		score += 10.0
	return score


## Where group `group` is headed (its order), or else the next
## point to take (or the enemy HQ).
func _goal_of(group: int) -> Vector2:
	var army: Army = sim.armies[side]
	if army != null and army.valid_group(group) and army.orders[group].target != GroupOrder.NO_CELL:
		return Vector2(army.orders[group].target) + Vector2(0.5, 0.5)
	return Vector2(targets_or_hq()[0]) + Vector2(0.5, 0.5)


## Where a deploy order for `group` trains its unit: at the held point
## nearest where the group is headed that has room and no enemy on it, else at
## one under attack; (-1, -1) for none.
func _training_cell(vehicle: bool, group: int) -> Vector2i:
	var goal: Vector2 = _goal_of(group)
	var best: Vector2i = Training.NO_CELL
	var best_d: float = INF
	var attacked_extra: float = Vector2(sim.map.width, sim.map.height).length()
	for p: int in Training.places(sim, side):
		if Training.count_at(sim, side, p) >= Training.MAX_PER_PLACE:
			continue
		var at: Vector2 = Training.centre(sim, side, p)
		var d: float = at.distance_to(goal) + (attacked_extra if p >= 0 and sim.points.under_attack(p, side) else 0.0)
		if d >= best_d:
			continue
		var c: Vector2i = Training.muster_cell(sim, side, p, Vector2i(at.floor()), vehicle)
		if c != Training.NO_CELL:
			best = c
			best_d = d
	return best


## Where new units go: the spawn cell or held-point cell nearest where the
## group joined is headed (its order), or else the next point to
## take (or the enemy HQ).
func _deploy_cell(vehicle: bool, group: int = Army.IDLE) -> Vector2i:
	var goal: Vector2 = _goal_of(group)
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
		&"emergency_withdraw", &"line_barrage", &"airborne_reinforce":
			var at: Vector2i = skills.cell_for(card)
			return [] if at.x < 0 else [at, none, SKILL_SCORE[card]]
		&"artillery":
			var c: Vector2 = densest_spot(shell_spots(), false)
			return [] if c.x < 0.0 else [Vector2i(c.floor()), none, 20.0]
		&"barrage":
			var spots: Array[Vector2] = shell_spots()
			var c: Vector2 = densest_spot(spots, false)
			if c.x < 0.0:
				return []
			var line: Array[Vector2i] = barrage_line_at(spots, c)
			return [line[0], line[1], 20.0]
		&"precision_missile":
			var best: SimUnit = null
			for e: SimUnit in enemies:
				if e.type.kind == UnitType.Kind.ARMOR and (best == null or e.type.cost > best.type.cost):
					best = e
			if best != null:
				return [best.cell(), none, 15.0]
			var tank: GroupUnit = null
			for e: GroupUnit in seen_world_enemies():
				if e is CombatVehicle and e.type.kind == UnitType.Kind.ARMOR and (tank == null or e.type.cost > tank.type.cost):
					tank = e
			return [] if tank == null else [Vector2i(sim.world_cells(tank).floor()), none, 15.0]
		&"field_repair", &"addon_armor":
			for u: SimUnit in _army():
				if u.type.kind == UnitType.Kind.ARMOR and u.hp < u.max_hp() * 0.5:
					return [u.cell(), none, 12.0]
			if sim.soldier_world != null:
				for v: CombatVehicle in sim.vehicles_of(side):
					if v.type.kind == UnitType.Kind.ARMOR and v.hp < v.max_hp * 0.5:
						return [Vector2i(sim.world_cells(v).floor()), none, 12.0]
			return []
		&"call_reserves":
			return [] if sim.trainings.filter(func(t: Training) -> bool: return t.side == side).size() < 3 else [Vector2i(sim.home_centre(side).floor()), none, 8.0]
		&"drone_recon":
			return [] if not enemy_spots().is_empty() else [targets_or_hq()[0], none, 3.0]
		&"fire_suppression":
			var foes: Array[Vector2] = enemy_spots()
			var near: Array[Vector2] = own_spots(false).filter(func(p: Vector2) -> bool: return _near_any(p, foes))
			var front: Vector2 = densest_spot(near, true)
			return [] if front.x < 0.0 else [Vector2i(front.floor()), none, 9.0]
		&"field_mend":
			for u: SimUnit in _army():
				if u.hp < u.type.max_hp * 0.6:
					return [u.cell(), none, 7.0]
			if sim.soldier_world != null:
				for sq: Squad in sim.squads_of(side):
					if sq.riding == null and sq.strength() < 0.6:
						return [Vector2i(sim.world_cells(sq).floor()), none, 7.0]
			return []
		&"forced_march":
			var movers: Array = _army().filter(func(u: SimUnit) -> bool: return u.is_moving())
			var m: SimUnit = _densest(movers, false)
			return [] if m == null or not enemies.is_empty() else [m.cell(), none, 2.0]
		&"aps", &"armored_assault":
			var a: Vector2 = densest_spot(own_spots(true), true)
			return [] if a.x < 0.0 or enemy_spots().is_empty() else [Vector2i(a.floor()), none, 6.0]
	return []


## Within THREAT_CELLS of any of `spots`.
static func _near_any(p: Vector2, spots: Array[Vector2]) -> bool:
	for e: Vector2 in spots:
		if p.distance_to(e) <= THREAT_CELLS:
			return true
	return false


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
	var spots: Array[Vector2] = []
	for e: SimUnit in enemies:
		spots.append(_cells(e))
	return barrage_line_at(spots, _cells(c))


## barrage_line_for on enemy spots (cells) around `c`.
func barrage_line_at(spots: Array[Vector2], c: Vector2) -> Array[Vector2i]:
	var near: Array[Vector2] = []
	var mid: Vector2 = Vector2.ZERO
	for e: Vector2 in spots:
		if e.distance_to(c) <= 5.0:
			near.append(e)
			mid += e
	mid /= float(near.size())
	var far: Vector2 = near[0]
	for p: Vector2 in near:
		if p.distance_squared_to(mid) > far.distance_squared_to(mid):
			far = p
	var axis: Vector2 = (far - mid).normalized()
	if axis == Vector2.ZERO:
		axis = (mid - sim.home_centre(side)).normalized().orthogonal()
	var half: float = clampf(far.distance_to(mid) + 2.0, 2.0, sim.std_cells(BARRAGE_SPAN_CELLS) * 0.5)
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

## Idle infantry digs in at the held point nearest the enemy: a trench across
## the way the enemy comes. Returns the units sent.
func _dig_in() -> Dictionary[int, bool]:
	var busy: Dictionary[int, bool] = {}
	for u: SimUnit in _free():
		if u.type.can_dig() and (not u.works_queue.is_empty() or u.work != SimUnit.Work.NONE):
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
	for u: SimUnit in _free():
		if not u.type.can_dig() or busy.has(u.id) or u.target_id != 0 or u.routing:
			continue
		if _cells(u).distance_to(centre) > DEFEND_REACH_CELLS:
			continue
		var toward: Vector2 = (enemy_hq - centre).normalized()
		var ahead: Vector2 = centre + toward * TRENCH_AHEAD
		# Trenches are free; what costs supply is AiObjects' business.
		if trench >= TRENCH_HALF * 2:
			break
		var across: Vector2 = toward.orthogonal() * TRENCH_HALF
		_send(SimCommand.build(side, PackedInt32Array([u.id]), clamp_cell(ahead - across), clamp_cell(ahead + across), Works.Type.TRENCH))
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
		for u: SimUnit in _free():
			if busy.has(u.id) or u.target_id != 0 or _cells(u).distance_to(p) > DEFEND_REACH_CELLS:
				continue
			busy[u.id] = true
			# Chasing stops where the supply range ends.
			if _cells(u).distance_to(_cells(threat)) > 4.0 and sim.supply.in_supply(side, threat.cell()):
				order_move(u, threat.cell())
	return busy


## Whether to throw the army at the enemy HQ now (docs/core_redesign.md
## section 3). Never when that does not win the match, nor while deploying. About to lose on morale, destroying the
## HQ is the way out, whatever the army's size. Not when the score alone wins,
## nor while a point has to be taken back. Otherwise once no point is left to
## take and the field is 70% full; a front that locks sends a strike (AiStrike).
func pushes_for_hq() -> bool:
	if not hq_wins() or sim.phase() == Battle.Phase.DEPLOY:
		return false
	if must_attack():
		return true
	if is_winning() or must_retake():
		return false
	# Points come first: an HQ has guns of its own, and everyone going there
	# makes one pile of the match.
	if plans_attacks and range(sim.map.pois.size()).any(func(i: int) -> bool: return sim.poi_owner[i] != side):
		return false
	return sim.field_weight(side) >= sim.map.config.weight_cap * ATTACK_AT


## Nearly there on the score: over the point line, or the enemy's morale
## almost gone. It then keeps what it has.
func is_winning() -> bool:
	var s: VictoryScore = sim.battle.score
	if s.has(VictoryScore.Goal.FRONT) and s.over_line(side):
		return true
	return s.has(VictoryScore.Goal.MORALE) and s.morale[1 - side] <= BattleRules.MORALE_LOW and s.morale[side] > s.morale[1 - side]


## Whether destroying the enemy HQ is one of this match's goals.
func hq_wins() -> bool:
	return sim.battle.score.has(VictoryScore.Goal.HQ)


## 據點戰線 with the enemy over the line: one point back stops its count,
## which is nearer than its HQ.
func must_retake() -> bool:
	var s: VictoryScore = sim.battle.score
	return s.has(VictoryScore.Goal.FRONT) and s.over_line(1 - side)


## 雙方士氣 with its own nearly gone and behind: only destroying the enemy HQ
## helps now, where that wins. A point to take back comes before it.
func must_attack() -> bool:
	var s: VictoryScore = sim.battle.score
	return hq_wins() and not must_retake() and s.has(VictoryScore.Goal.MORALE) \
		and s.morale[side] <= BattleRules.MORALE_LOW and s.morale[side] < s.morale[1 - side]


## Section 12 rules 2 and 4: idle units take the nearest point the side does
## not hold, spread out; when pushes_for_hq(), everyone goes for the enemy HQ.
func _advance(busy: Dictionary[int, bool]) -> void:
	var army: Array[SimUnit] = _free()
	var attack: bool = pushes_for_hq()
	var targets: Array[Vector2i] = targets_or_hq()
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
			order_move(u, _nearest_supplied_point(u))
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
				order_move(u, stand)


func clamp_cell(p: Vector2) -> Vector2i:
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
		if u.type.weapon == null:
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
		if sim.poi_owner[i] != side or _cells(u).distance_to(p.center) > sim.std_cells(GARRISON_CELLS):
			continue
		for v: SimUnit in _army():
			if v != u and v.hold != SimUnit.Hold.NONE and _cells(v).distance_to(p.center) <= sim.std_cells(GARRISON_CELLS):
				return false
		if u.hold == SimUnit.Hold.NONE and not u.is_moving():
			_send(SimCommand.hold(side, PackedInt32Array([u.id])))
		return u.hold != SimUnit.Hold.NONE or not u.is_moving()
	return false


## Points the side does not hold, as cells. When it holds all: the enemy HQ,
## where what is left of the enemy comes in; but over the point line with
## nothing to win there, its own foremost point.
func targets_or_hq() -> Array[Vector2i]:
	var out: Array[Vector2i] = targets()
	if out.is_empty():
		var stay: bool = not hq_wins() and sim.battle.score.has(VictoryScore.Goal.FRONT) and sim.points_held(side) > 0
		out.append(Vector2i(held_points_by_front()[0].floor()) if stay else _enemy_hq_cell())
	return out


## Where idle units head (docs/core_redesign.md sections 3 and 8): points
## the side does not hold, then bridges whose ground it does not control
## (its own control zone is its own to know; none while a point has to be
## taken back). The nearest to home first, so
## that both sides choose alike whatever order the map lists them in.
func targets() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] != side:
			out.append(Vector2i(sim.map.pois[i].center.floor()))
	for k: int in 0 if must_retake() else sim.battle.crossings.size():
		var at: Vector2i = Vector2i(sim.battle.crossings[k].center.floor())
		if sim.battle.crossing_holder[k] != side and not (plans_attacks and commander.bridge_done(at)):
			out.append(at)
	var home: Vector2 = sim.home_centre(side)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: float = home.distance_squared_to(Vector2(a))
		var db: float = home.distance_squared_to(Vector2(b))
		return da < db or (da == db and (a.x < b.x or (a.x == b.x and a.y < b.y))))
	return out


## Distance from `from` to target `t` for picking one: shorter, down to
## WORTH_PULL of it, for a point worth more than most while the side trails
## on the score.
func target_distance(from: Vector2, t: Vector2i) -> float:
	var d: float = from.distance_to(Vector2(t))
	if sim.battle.score.lead(side) < 0.0:
		d *= _worth_pull(t)
	return d


func _worth_pull(t: Vector2i) -> float:
	var worth: PackedFloat32Array = sim.battle.point_worth
	var all: float = 0.0
	var own: float = 0.0
	for i: int in worth.size():
		all += worth[i]
		if Vector2i(sim.map.pois[i].center.floor()) == t:
			own = worth[i]
	return clampf(all / worth.size() / own, WORTH_PULL, 1.0) if own > 0.0 else 1.0


## Where a card unit, squad or vehicle is, in cells.
func cells_any(e: GroupUnit) -> Vector2:
	return _cells(e as SimUnit) if e is SimUnit else sim.world_cells(e)


## order_move for a card unit, squad or vehicle.
func order_move_any(e: GroupUnit, cell: Vector2i) -> void:
	if e is SimUnit:
		order_move(e as SimUnit, cell)
		return
	var going: bool = e.get(&"moving") or e.get(&"needs_path")
	if _sent.get(e.id, Vector2i(-1, -1)) == cell and going:
		return
	_sent[e.id] = cell
	_send(SimCommand.move(side, PackedInt32Array([e.id]), cell))


func order_move(u: SimUnit, cell: Vector2i) -> void:
	if _sent.get(u.id, Vector2i(-1, -1)) == cell and u.is_moving():
		return
	_sent[u.id] = cell
	_send(SimCommand.move(side, PackedInt32Array([u.id]), cell))
