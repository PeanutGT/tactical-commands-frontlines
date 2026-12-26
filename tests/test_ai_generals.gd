extends TestCase
## The AI with generals (docs/core_redesign.md section 8): its own 編成,
## group orders and plans, skill cards, infantry building objects, and
## difficulty changing only reactions and layout.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
## HQs at both ends, points centred (8.5, 2.5), (26.5, 2.5) and (44.5, 2.5).
const ROWS: Array[String] = [
	"hhh..................................................hhh",
	"hhh....yyy...............yyy...............yyy.......hhh",
	"hhh....yyy...............yyy...............yyy.......hhh",
	"ppp....yyy...............yyy...............yyy.......eee",
	"ppp..................................................eee",
	"ppp..................................................eee",
	"ppp..................................................eee",
	"........................................................",
]
const LEFT: int = 0
const MIDDLE: int = 1
const RIGHT: int = 2


func _sim(seed_value: int = 4, rows: Array[String] = ROWS) -> Simulation:
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 40
	map.config.hand_size = 4
	map.config.deck_size = 8
	map.config.start_supply = 5
	map.config.supply_cap = 10
	var sim: Simulation = Simulation.new(map, seed_value)
	sim.setup_side(P, DeckStore.starter(8))
	check(AiPlayer.setup(sim, E, seed_value).is_empty(), "the AI's 編成 is legal")
	# The two it takes on first in a battle, so there is every kind of group.
	for id: StringName in [&"su_jiyue", &"helan_ce", &"valerian_thorne"]:
		if sim.armies[E].group_count() == 3 and sim.armies[E].recruits().has(id):
			sim.armies[E].recruit(id, 0)
	sim.armies[E].recruit(&"qi_yunshu", 0)
	return sim


func _ai(sim: Simulation, d: AiPlayer.Difficulty = AiPlayer.Difficulty.HARD) -> AiPlayer:
	return AiPlayer.new(sim, E, d, 4)


func _play(sim: Simulation, ai: AiPlayer, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		sim.step()
		ai.update()


func _hold(sim: Simulation, poi: int, side: int) -> void:
	sim.poi_owner[poi] = side
	sim.points.owner[poi] = side


func _group_of(sim: Simulation, role: AiPlayer.Role) -> int:
	var a: Army = sim.armies[E]
	for g: int in a.group_count():
		if AiPlayer.role_of(a.generals[g]) == role:
			return g
	return -1


## Spawns `id` for E at `cell` straight into group `g`.
func _member(sim: Simulation, id: StringName, cell: Vector2i, g: int) -> SimUnit:
	var u: SimUnit = sim.spawn(UnitType.of(id), E, cell)
	sim.armies[E].assign(u, g, sim.tick, sim.group_units())
	return u


func _point(sim: Simulation, poi: int) -> Vector2i:
	return Vector2i(sim.map.pois[poi].center.floor())


func _commands(sim: Simulation, kind: SimCommand.Kind, side: int = E) -> Array[SimCommand]:
	var out: Array[SimCommand] = []
	for c: SimCommand in sim.command_log:
		if c.kind == kind and c.side == side:
			out.append(c)
	return out


## The AI brings nothing its deploy orders could field, so only what a test
## gives it is played.
func _no_orders(sim: Simulation) -> void:
	for order: StringName in Card.deploy_ids():
		sim.sides[E].roster[order] = []


# --- 編成 ---------------------------------------------------------------------

func test_its_loadout_is_legal_and_replays() -> void:
	var catalog: GeneralCatalog = GeneralCatalog.shared()
	var seen: Dictionary[String, bool] = {}
	for s: int in range(1, 9):
		var l: Loadout = AiLoadout.make(catalog, 8, s)
		check_eq(l.problem(8, catalog), "", "seed %d is a legal 編成" % s)
		check_eq(DeployOrder.validate_roster(l.roster), "", "four unit types for each order")
		check_eq(AiLoadout.make(catalog, 8, s).roster, l.roster, "same seed, same unit types")
		check(not l.deck.any(FieldObject.is_object), "its infantry builds without cards")
		check_eq(AiLoadout.make(catalog, 8, s).generals, l.generals, "same seed, same generals")
		seen[str(l.generals)] = true
	check(seen.size() > 1, "generals differ between seeds")


func test_its_decks_bring_support_and_differ_between_matches() -> void:
	var decks: Dictionary[String, bool] = {}
	for sd: int in range(1, 13):
		var d: Array[StringName] = AiLoadout.make(GeneralCatalog.shared(), 8, sd).deck
		check(d.has(&"artillery"), "guns to call on, seed %d" % sd)
		decks[str(d)] = true
	check(decks.size() >= 2, "%d different decks in 12 matches" % decks.size())


func test_setup_gives_the_side_generals_and_unit_types() -> void:
	var sim: Simulation = _sim()
	check(sim.armies[E] != null, "the AI has an army")
	check_eq(sim.armies[E].group_count(), 5, "three at the start and two recruited (_sim)")
	check_eq(DeployOrder.validate_roster(sim.sides[E].roster), "", "and its unit types")
	for r: AiPlayer.Role in [AiPlayer.Role.ASSAULT, AiPlayer.Role.HOLD, AiPlayer.Role.RECON, AiPlayer.Role.SUPPORT]:
		check(_group_of(sim, r) >= 0, "a group for role %d" % r)


func test_deploy_orders_join_groups_from_their_establishment() -> void:
	var sim: Simulation = _sim()
	var ai: AiPlayer = _ai(sim)
	var start: Array[int] = []
	for sq: Squad in sim.squads_of(E):
		start.append(sq.id)
	# Long enough for the paratroopers of 空降增援 to join a group too.
	_play(sim, ai, 100.0)
	var a: Army = sim.armies[E]
	var fielded: int = 0
	var fielded_units: Array[GroupUnit] = []
	for u: SimUnit in sim.units:
		if u.side == E and not u.type.structure and u.card != &"":
			fielded_units.append(u)
	# Infantry comes in as squads (those there at the start hold the points).
	for sq: Squad in sim.squads_of(E):
		if not start.has(sq.id):
			fielded_units.append(sq)
	fielded_units.append_array(sim.vehicles_of(E))
	for u: GroupUnit in fielded_units:
		fielded += 1
		var g: int = a.group(u.id)
		check(g != Army.IDLE, "%s joined a group" % u.type.id)
		if g != Army.IDLE:
			check(a.generals[g].units.has(u.type.id), "%s is in its general's establishment" % u.type.id)
	check(fielded >= 3, "fielded units: %d" % fielded)
	check(sim.group_units().any(func(u: GroupUnit) -> bool: return u.side == E and u.type.can_dig()), "it fields infantry to build")


func test_idle_units_join_groups() -> void:
	var sim: Simulation = _sim()
	var ai: AiPlayer = _ai(sim)
	var u: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(50, 5))
	_play(sim, ai, 2.0)
	check(sim.armies[E].group(u.id) != Army.IDLE, "the idle squad was put in a group")


# --- Orders -------------------------------------------------------------------

func test_assault_attacks_the_next_point_and_hold_defends_the_front() -> void:
	var sim: Simulation = _sim()
	_hold(sim, RIGHT, E)
	var assault: int = _group_of(sim, AiPlayer.Role.ASSAULT)
	var hold: int = _group_of(sim, AiPlayer.Role.HOLD)
	_member(sim, &"tank", Vector2i(48, 5), assault)
	_member(sim, &"infantry", Vector2i(48, 6), hold)
	var ai: AiPlayer = _ai(sim)
	_play(sim, ai, 2.0)
	var a: Army = sim.armies[E]
	check_eq(a.orders[assault].kind, GroupOrder.Kind.ATTACK, "the assault group attacks")
	check_eq(a.orders[assault].target, _point(sim, MIDDLE), "the nearest point it does not hold")
	check_eq(a.orders[hold].kind, GroupOrder.Kind.DEFEND, "the hold group defends")
	check_eq(a.orders[hold].target, _point(sim, RIGHT), "at the front point")


func test_orders_and_plans_are_not_repeated() -> void:
	var sim: Simulation = _sim()
	_hold(sim, RIGHT, E)
	_member(sim, &"tank", Vector2i(48, 5), _group_of(sim, AiPlayer.Role.ASSAULT))
	_member(sim, &"infantry", Vector2i(48, 6), _group_of(sim, AiPlayer.Role.HOLD))
	var ai: AiPlayer = _ai(sim)
	_play(sim, ai, 40.0)
	var per_group: Dictionary[int, int] = {}
	for c: SimCommand in _commands(sim, SimCommand.Kind.GROUP_ORDER):
		per_group[c.group] = per_group.get(c.group, 0) + 1
	for g: int in per_group.keys():
		check(per_group[g] <= 4, "group %d got %d orders in 40 s" % [g, per_group[g]])
	var plans: Dictionary[int, Array] = {}
	for c: SimCommand in _commands(sim, SimCommand.Kind.SET_PLAN):
		if not plans.has(c.group):
			plans[c.group] = []
		plans[c.group].append(c.tick)
	for g: int in plans.keys():
		var t: Array = plans[g]
		for i: int in range(1, t.size()):
			check(t[i] - t[i - 1] >= roundi(AiGenerals.PLAN_MIN_SEC * Simulation.TICK_RATE), "group %d switched plans %s" % [g, t])


func test_a_group_whose_order_was_cleared_gets_it_again() -> void:
	var sim: Simulation = _sim()
	_hold(sim, MIDDLE, E)
	_hold(sim, RIGHT, E)
	var g: int = _group_of(sim, AiPlayer.Role.ASSAULT)
	_member(sim, &"tank", Vector2i(48, 5), g)
	var ai: AiPlayer = _ai(sim)
	_play(sim, ai, 3.0)
	var a: Army = sim.armies[E]
	var target: Vector2i = a.orders[g].target
	check_eq(a.orders[g].kind, GroupOrder.Kind.ATTACK, "it attacks")
	a.set_order(g, GroupOrder.Kind.STANDBY, GroupOrder.NO_CELL, sim.tick)
	_play(sim, ai, 5.0)
	check_eq(a.orders[g].kind, GroupOrder.Kind.STANDBY, "a withdrawal gets time to happen")
	_play(sim, ai, AiGenerals.STANDBY_SEC)
	check_eq(a.orders[g].kind, GroupOrder.Kind.ATTACK, "then it attacks again")
	check_eq(a.orders[g].target, target, "the same target")


func test_plans_follow_the_generals_jobs() -> void:
	var sim: Simulation = _sim()
	_hold(sim, RIGHT, E)
	var assault: int = _group_of(sim, AiPlayer.Role.ASSAULT)
	var hold: int = _group_of(sim, AiPlayer.Role.HOLD)
	var support: int = _group_of(sim, AiPlayer.Role.SUPPORT)
	_member(sim, &"tank", Vector2i(48, 5), assault)
	_member(sim, &"infantry", Vector2i(48, 6), hold)
	_member(sim, &"infantry", Vector2i(50, 6), support)
	var ai: AiPlayer = _ai(sim)
	_play(sim, ai, 3.0)
	var a: Army = sim.armies[E]
	check_eq(a.plans[assault], BattlePlan.Plan.ASSAULT, "assault plan")
	check_eq(a.plans[hold], BattlePlan.Plan.HOLD, "hold plan")
	check_eq(a.plans[support], BattlePlan.Plan.SUPPLY, "supply plan")


func test_a_cut_off_group_takes_the_supply_plan() -> void:
	var sim: Simulation = _sim(4, widen_rows(ROWS, 26, 60))
	var assault: int = _group_of(sim, AiPlayer.Role.ASSAULT)
	var u: SimUnit = _member(sim, &"tank", Vector2i(30, 7), assault)
	var ai: AiPlayer = _ai(sim)
	_play(sim, ai, 3.0)
	check(not sim.unit_supplied(u), "the tank stands out of supply")
	check_eq(sim.armies[E].plans[assault], BattlePlan.Plan.SUPPLY, "its group goes for the supply plan")


func test_an_attacked_point_draws_a_defender() -> void:
	var sim: Simulation = _sim()
	_hold(sim, MIDDLE, E)
	_hold(sim, RIGHT, E)
	for x: int in [40, 41]:
		_member(sim, &"infantry", Vector2i(x, 6), _group_of(sim, AiPlayer.Role.HOLD))
	# A player tank on the rear point, right next to the AI's squad: seen.
	sim.spawn(UnitType.tank(), P, Vector2i(44, 4))
	sim.spawn(UnitType.infantry(), E, Vector2i(45, 5))
	var ai: AiPlayer = _ai(sim)
	_play(sim, ai, 2.0)
	var a: Army = sim.armies[E]
	var sent: bool = false
	for g: int in a.group_count():
		if a.orders[g].kind == GroupOrder.Kind.DEFEND and Vector2(a.orders[g].target).distance_to(sim.map.pois[RIGHT].center) <= 1.5:
			sent = true
	check(sent, "a group defends the attacked point")


func test_a_pinned_assault_digs_in_where_it_is() -> void:
	var sim: Simulation = _sim()
	_hold(sim, RIGHT, E)
	var assault: int = _group_of(sim, AiPlayer.Role.ASSAULT)
	_member(sim, &"tank", Vector2i(40, 5), assault)
	var ai: AiPlayer = _ai(sim)
	_play(sim, ai, 2.0)
	check_eq(sim.armies[E].orders[assault].kind, GroupOrder.Kind.ATTACK, "attacking first")
	sim.armies[E].add_report(GroupReport.make(GroupReport.Kind.PINNED, assault, sim.tick, ai.generals.centre(assault)))
	_play(sim, ai, 2.0)
	var o: GroupOrder = sim.armies[E].orders[assault]
	check_eq(o.kind, GroupOrder.Kind.DEFEND, "pinned down: it holds")
	check(Vector2(o.target).distance_to(ai.generals.centre(assault)) <= 3.0, "where it stands")


## The assault group facing a point held by three seen player squads.
func _defended(d: AiPlayer.Difficulty) -> GroupOrder.Kind:
	var sim: Simulation = _sim()
	_hold(sim, RIGHT, E)
	var assault: int = _group_of(sim, AiPlayer.Role.ASSAULT)
	for y: int in [5, 6]:
		_member(sim, &"tank", Vector2i(33, y), assault)
	for x: int in [25, 26, 27]:
		sim.spawn(UnitType.infantry(), P, Vector2i(x, 3))
	var ai: AiPlayer = _ai(sim, d)
	_play(sim, ai, 4.0)
	return sim.armies[E].orders[assault].kind


func test_hard_flanks_a_defended_point_easy_attacks_head_on() -> void:
	check_eq(_defended(AiPlayer.Difficulty.HARD), GroupOrder.Kind.FLANK, "hard flanks")
	check_eq(_defended(AiPlayer.Difficulty.EASY), GroupOrder.Kind.ATTACK, "easy goes straight in")


func test_recon_screens_further_ahead_on_hard() -> void:
	var ahead: Array[float] = []
	for d: AiPlayer.Difficulty in [AiPlayer.Difficulty.EASY, AiPlayer.Difficulty.HARD]:
		var sim: Simulation = _sim()
		_hold(sim, RIGHT, E)
		_hold(sim, MIDDLE, P)
		_hold(sim, LEFT, P)
		var recon: int = _group_of(sim, AiPlayer.Role.RECON)
		_member(sim, &"scout_car", Vector2i(48, 5), recon)
		var ai: AiPlayer = _ai(sim, d)
		_play(sim, ai, 4.0)
		var o: GroupOrder = sim.armies[E].orders[recon]
		check_eq(o.kind, GroupOrder.Kind.SCREEN, "the recon group screens")
		ahead.append(sim.map.pois[RIGHT].center.x - float(o.target.x))
	check(ahead[1] > ahead[0] + 3.0, "hard screens further towards the next point: %s" % [ahead])


# --- The commander (AiCommander) ----------------------------------------------

func test_the_recon_group_takes_a_point_nobody_defends() -> void:
	var sim: Simulation = _sim()
	_hold(sim, RIGHT, E)
	_hold(sim, LEFT, P)
	var recon: int = _group_of(sim, AiPlayer.Role.RECON)
	_member(sim, &"scout_car", Vector2i(48, 5), recon)
	_play(sim, _ai(sim), 3.0)
	var o: GroupOrder = sim.armies[E].orders[recon]
	check_eq(o.kind, GroupOrder.Kind.ATTACK, "it goes there")
	check_eq(o.target, _point(sim, MIDDLE), "to nobody's point")


func test_each_side_lists_the_targets_near_its_own_hq_first() -> void:
	var sim: Simulation = _sim()
	for side: int in [P, E]:
		var ai: AiPlayer = AiPlayer.new(sim, side, AiPlayer.Difficulty.HARD, 4)
		var near: int = LEFT if side == P else RIGHT
		check_eq(ai.targets(), [_point(sim, near), _point(sim, MIDDLE), _point(sim, LEFT + RIGHT - near)] as Array[Vector2i], "side %d" % side)


func test_the_hq_waits_while_a_point_stands_open() -> void:
	var sim: Simulation = _sim()
	sim.map.config.weight_cap = 5
	_member(sim, &"tank", Vector2i(48, 5), _group_of(sim, AiPlayer.Role.ASSAULT))
	sim.tick = roundi(BattleRules.DEPLOY_SEC + 1.0) * Simulation.TICK_RATE
	var ai: AiPlayer = _ai(sim)
	check(not ai.pushes_for_hq(), "points nobody defends come first")
	ai.plans_attacks = false
	check(ai.pushes_for_hq(), "strong enough otherwise")


func test_behind_shields_the_hq_waits_for_the_last_point() -> void:
	var sim: Simulation = _sim()
	sim.map.config.weight_cap = 5
	var g: int = _group_of(sim, AiPlayer.Role.ASSAULT)
	_member(sim, &"tank", Vector2i(48, 5), g)
	sim.tick = roundi(BattleRules.DEPLOY_SEC + 1.0) * Simulation.TICK_RATE
	_hold(sim, RIGHT, E)
	_hold(sim, MIDDLE, E)
	var ai: AiPlayer = _ai(sim)
	# With its group sent there the last point is no longer open; the target
	# must not swing to the HQ and back every second.
	for i: int in 3:
		check_eq(ai.generals.desired_orders()[g][1], _point(sim, LEFT), "the last point, look %d" % i)
	_hold(sim, LEFT, E)
	check(ai.pushes_for_hq(), "nothing else left")


func test_a_second_assault_group_joins_an_attack_that_is_too_weak() -> void:
	var sim: Simulation = _sim()
	_hold(sim, RIGHT, E)
	var assault: Array[int] = []
	for g: int in sim.armies[E].group_count():
		if AiPlayer.role_of(sim.armies[E].generals[g]) == AiPlayer.Role.ASSAULT:
			assault.append(g)
	_member(sim, &"tank", Vector2i(36, 5), assault[0])
	_member(sim, &"tank", Vector2i(36, 6), assault[1])
	for x: int in [26, 27, 28]:
		sim.spawn(UnitType.tank(), P, Vector2i(x, 3))
	_play(sim, _ai(sim), 2.0)
	var orders: Array[GroupOrder] = sim.armies[E].orders
	check_eq(orders[assault[0]].target, orders[assault[1]].target, "both at one target")


## Three points a long way apart up the map, E's two armour groups at home.
func _lanes() -> Array:
	var rows: Array[String] = []
	for y: int in 90:
		var hq: bool = y >= 42 and y <= 44
		var mid: String = "yyy" if y in [4, 5, 6, 44, 45, 46, 84, 85, 86] else "..."
		var spawn: bool = y >= 45 and y <= 50
		rows.append(("hhh" if hq else ("ppp" if spawn else "...")) + ".".repeat(24) + mid + ".".repeat(24) + ("hhh" if hq else ("eee" if spawn else "...")))
	var sim: Simulation = _sim(4, rows)
	var assault: Array[int] = []
	for g: int in sim.armies[E].group_count():
		if AiPlayer.role_of(sim.armies[E].generals[g]) == AiPlayer.Role.ASSAULT:
			assault.append(g)
	_member(sim, &"tank", Vector2i(44, 47), assault[0])
	_member(sim, &"tank", Vector2i(44, 49), assault[1])
	return [sim, assault, {assault[0]: Vector2(44, 47), assault[1]: Vector2(44, 49)} as Dictionary[int, Vector2]]


func test_armour_charges_the_last_stretch_and_not_before() -> void:
	var l: Array = _lanes()
	var sim: Simulation = l[0]
	var a: Army = sim.armies[E]
	var g: int = -1
	for i: int in l[1]:
		if a.generals[i].skill.id == GeneralSkills.BREAKTHROUGH:
			g = i
	check(g >= 0, "an armour general with 突破")
	var ai: AiPlayer = _ai(sim)
	sim.issue(SimCommand.group_order(E, g, GroupOrder.Kind.ATTACK, Vector2i(28, 45)))
	sim.step()
	ai.generals.charge(g)
	check(_commands(sim, SimCommand.Kind.GENERAL_SKILL).is_empty(), "still 16 cells off and nobody met")
	sim.issue(SimCommand.group_order(E, g, GroupOrder.Kind.ATTACK, Vector2i(38, 48)))
	sim.step()
	ai.generals.charge(g)
	check(_commands(sim, SimCommand.Kind.GENERAL_SKILL).is_empty(), "close, but nobody there to charge")
	sim.spawn(UnitType.tank(), P, Vector2i(38, 48))
	for i: int in 25:
		sim.step()
	ai.generals.charge(g)
	for i: int in 25:
		sim.step()
	check(a.skill_active(g, sim.tick), "charging")


func _with_skill(sim: Simulation, id: StringName) -> int:
	for g: int in sim.armies[E].group_count():
		if sim.armies[E].generals[g].skill.id == id:
			return g
	return -1


func test_supplies_are_dropped_on_a_worn_group_only() -> void:
	var sim: Simulation = _sim()
	var g: int = _with_skill(sim, GeneralSkills.AIRDROP)
	check(g >= 0, "a logistics general")
	var u: SimUnit = _member(sim, &"infantry", Vector2i(48, 5), g)
	var ai: AiPlayer = _ai(sim)
	sim.step()
	ai.generals.use_skill(g)
	for i: int in 25:
		sim.step()
	check(_commands(sim, SimCommand.Kind.GENERAL_SKILL).is_empty(), "nothing to mend yet")
	u.hp = u.max_hp() * 0.6
	ai.generals.use_skill(g)
	for i: int in 25:
		sim.step()
	check_eq(_commands(sim, SimCommand.Kind.GENERAL_SKILL).size(), 1, "dropped")
	check(u.hp > u.max_hp() * 0.75, "and mended")


func test_an_ambush_is_laid_when_the_enemy_comes_near() -> void:
	var sim: Simulation = _sim()
	var g: int = _with_skill(sim, GeneralSkills.AMBUSH)
	check(g >= 0, "a guerrilla general")
	_member(sim, &"infantry", Vector2i(48, 5), g)
	var ai: AiPlayer = _ai(sim)
	sim.step()
	ai.generals.use_skill(g)
	check(_commands(sim, SimCommand.Kind.GENERAL_SKILL).is_empty(), "nobody near")
	sim.spawn(UnitType.tank(), P, Vector2i(40, 5))
	for i: int in 2:
		sim.step()
	ai.generals.use_skill(g)
	for i: int in 25:
		sim.step()
	check_eq(_commands(sim, SimCommand.Kind.GENERAL_SKILL).size(), 1, "laid")


func test_assault_groups_go_for_different_parts_of_the_front() -> void:
	var l: Array = _lanes()
	var sim: Simulation = l[0]
	# The middle point is held too strongly for one group.
	for y: int in [44, 45, 46]:
		sim.spawn(UnitType.tank(), P, Vector2i(28, y))
	_play(sim, _ai(sim), 2.0)
	var orders: Array[GroupOrder] = sim.armies[E].orders
	var apart: float = Vector2(orders[l[1][0]].target).distance_to(Vector2(orders[l[1][1]].target))
	check(apart >= 25.0, "%.0f cells between their targets" % apart)


func test_an_assault_leaves_the_part_of_the_front_already_held_to_those_there() -> void:
	var l: Array = _lanes()
	var sim: Simulation = l[0]
	_hold(sim, 1, E)
	var ai: AiPlayer = _ai(sim)
	# One target just past the held point, one a little further off to the side.
	var two: Array[Vector2i] = [Vector2i(14, 45), Vector2i(28, 12)]
	var t: Vector2i = ai.commander.attack_orders([l[1][0]] as Array[int], l[2], two)[l[1][0]][1]
	check_eq(t, two[1], "round the side, not into the same place again")


## A long map: E holds two points of its own 100 cells apart, a holding and
## a support group standing at one each.
func _two_posts() -> Array:
	var rows: Array[String] = []
	for y: int in 130:
		var hq: bool = y >= 62 and y <= 64
		var mid: String = "yyy" if y in [14, 15, 16, 114, 115, 116] else "..."
		var spawn: bool = y >= 65 and y <= 70
		rows.append(("hhh" if hq else ("ppp" if spawn else "...")) + "....." + mid + ".".repeat(24) + mid + "....." + ("hhh" if hq else ("eee" if spawn else "...")))
	var sim: Simulation = _sim(4, rows)
	var at: Dictionary[int, Vector2] = {}
	for i: int in sim.map.pois.size():
		if sim.map.pois[i].center.x > 20.0:
			_hold(sim, i, E)
	var hold: int = _group_of(sim, AiPlayer.Role.HOLD)
	var support: int = _group_of(sim, AiPlayer.Role.SUPPORT)
	at[hold] = Vector2(36, 115)
	at[support] = Vector2(36, 15)
	for g: int in at:
		_member(sim, &"infantry", Vector2i(at[g]), g)
	sim.step()
	return [sim, hold, support]


func test_holding_groups_stay_at_the_point_they_hold() -> void:
	var r: Array = _two_posts()
	var sim: Simulation = r[0]
	var ai: AiPlayer = _ai(sim)
	var o: Dictionary[int, Array] = ai.generals.desired_orders()
	check(absi((o[r[1]][1] as Vector2i).y - 115) <= 2, "the holding group where it is: %s" % [o[r[1]]])
	check(absi((o[r[2]][1] as Vector2i).y - 15) <= 2, "the support group where it is: %s" % [o[r[2]]])


func test_a_lost_point_frees_its_group_for_the_other_one() -> void:
	var r: Array = _two_posts()
	var sim: Simulation = r[0]
	var ai: AiPlayer = _ai(sim)
	ai.generals.desired_orders()
	for i: int in sim.map.pois.size():
		if sim.map.pois[i].center.y > 100.0:
			_hold(sim, i, P)
	check(absi((ai.generals.desired_orders()[r[1]][1] as Vector2i).y - 15) <= 2, "on to the one still held")


func test_no_group_crosses_the_whole_map_to_help() -> void:
	var r: Array = _two_posts()
	var sim: Simulation = r[0]
	sim.spawn(UnitType.of(&"scout_car"), P, Vector2i(33, 17))
	var ai: AiPlayer = _ai(sim)
	for i: int in 2:
		sim.step()
	ai.commander.look()
	var out: Dictionary[int, Array] = ai.commander.defend_orders([r[1]] as Array[int], {r[1]: Vector2(36, 115)} as Dictionary[int, Vector2])
	check(out.is_empty(), "100 cells are too far: %s" % [out])


func test_recon_looks_where_nobody_else_is() -> void:
	var ai: AiPlayer = _ai(_lanes()[0])
	var centre: Vector2i = Vector2i(20, 45)
	var side: Vector2i = Vector2i(28, 5)
	check_eq(ai.commander.uncovered(Vector2(28, 45), [centre, side] as Array[Vector2i]), [side] as Array[Vector2i], "not ahead of the group holding the front point")
	check_eq(ai.commander.uncovered(Vector2(28, 45), [centre] as Array[Vector2i]), [centre] as Array[Vector2i], "unless there is nothing else")


func test_an_attack_that_gets_nowhere_goes_elsewhere() -> void:
	var l: Array = _lanes()
	var sim: Simulation = l[0]
	var ai: AiPlayer = _ai(sim)
	var foe: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(28, 45))
	var g: Array[int] = [l[1][0]]
	var middle: Vector2i = Vector2i(28, 45)
	var two: Array[Vector2i] = [middle, Vector2i(28, 5)]
	var first: Vector2i = ai.commander.attack_orders(g, l[2], two)[g[0]][1]
	check_eq(first, middle, "the nearest first")
	sim.tick += roundi((AiCommander.STALL_SEC + 1.0) * Simulation.TICK_RATE)
	ai.commander._known[foe.id] = [Vector2(28.5, 45.5), 7.0, sim.tick]
	var then: Vector2i = ai.commander.attack_orders(g, l[2], two)[g[0]][1]
	check(then != middle, "no nearer in all that time, with the enemy still there: it goes elsewhere")


func test_a_defending_group_stays_when_the_attackers_drop_out_of_sight() -> void:
	var sim: Simulation = _sim()
	_hold(sim, RIGHT, E)
	var hold: int = _group_of(sim, AiPlayer.Role.HOLD)
	for x: int in [47, 48]:
		_member(sim, &"tank", Vector2i(x, 5), hold)
	var foe: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(44, 3))
	var ai: AiPlayer = _ai(sim)
	var at: Dictionary[int, Vector2] = {hold: Vector2(47, 5)}
	sim.step()
	ai.commander.look()
	check(ai.commander.defend_orders([hold], at).has(hold), "sent to the point")
	foe.pos = Vector2i(9, 3) * Simulation.SUBCELL
	sim.step()
	check(ai.threatened_places().is_empty(), "nobody seen there now")
	check(ai.commander.defend_orders([hold], at).has(hold), "still there a moment later")
	sim.tick += roundi((AiCommander.GUARD_SEC + 1.0) * Simulation.TICK_RATE)
	check(not ai.commander.defend_orders([hold], at).has(hold), "free again after a while")


func test_an_assault_does_not_switch_back_and_forth_between_flank_and_attack() -> void:
	var sim: Simulation = _sim()
	var g: int = _group_of(sim, AiPlayer.Role.ASSAULT)
	var ai: AiPlayer = _ai(sim)
	var t: Vector2i = _point(sim, MIDDLE)
	ai.generals._give(g, [GroupOrder.Kind.FLANK, t, true])
	sim.step()
	ai.generals._give(g, [GroupOrder.Kind.ATTACK, t, true])
	sim.step()
	check_eq(sim.armies[E].orders[g].kind, GroupOrder.Kind.FLANK, "goes on round the side")


func test_known_enemies_fade_and_a_hopeless_point_is_given_up() -> void:
	var sim: Simulation = _sim()
	_hold(sim, RIGHT, E)
	var hold: int = _group_of(sim, AiPlayer.Role.HOLD)
	_member(sim, &"scout_car", Vector2i(47, 5), hold)
	for x: int in [43, 44, 45]:
		sim.spawn(UnitType.tank(), P, Vector2i(x, 3))
	var ai: AiPlayer = _ai(sim)
	sim.step()
	ai.commander.look()
	var at: Vector2 = sim.map.pois[RIGHT].center
	var known: float = ai.commander.foe_at(at, 8.0)
	check(known >= 14.0, "three tanks known: %.1f" % known)
	check(ai.commander.defend_orders([hold], {hold: Vector2(47, 5)}).is_empty(), "one scout car does not save it")
	for id: int in ai.commander._known:
		ai.commander._known[id][2] = sim.tick - 30 * Simulation.TICK_RATE
	check(absf(ai.commander.foe_at(at, 8.0) - known * 0.5) < 0.1, "half as sure after half a minute")


# --- Skill cards --------------------------------------------------------------

func _skill_used(sim: Simulation, id: StringName) -> bool:
	return _commands(sim, SimCommand.Kind.DEPLOY).any(func(c: SimCommand) -> bool: return c.card == id)


## Puts `card` alone in the AI's hand, so it goes to the one that is tested.
func _only(sim: Simulation, card: StringName, supply: float = 10.0) -> void:
	var s: SideState = sim.sides[E]
	s.hand = [card, SideState.EMPTY, SideState.EMPTY, SideState.EMPTY] as Array[StringName]
	s.deck = []
	s.supply = supply
	_no_orders(sim)


func test_line_barrage_on_a_seen_cluster() -> void:
	var sim: Simulation = _sim()
	_hold(sim, RIGHT, E)
	_member(sim, &"infantry", Vector2i(40, 5), _group_of(sim, AiPlayer.Role.HOLD))
	for x: int in [33, 34, 35]:
		sim.spawn(UnitType.infantry(), P, Vector2i(x, 5))
	var ai: AiPlayer = _ai(sim)
	_only(sim, &"line_barrage")
	_play(sim, ai, 3.0)
	check(_skill_used(sim, &"line_barrage"), "it shelled the cluster")


func test_no_barrage_on_its_own_men() -> void:
	var sim: Simulation = _sim()
	_hold(sim, RIGHT, E)
	_member(sim, &"infantry", Vector2i(34, 6), _group_of(sim, AiPlayer.Role.HOLD))
	for x: int in [33, 34, 35]:
		sim.spawn(UnitType.infantry(), P, Vector2i(x, 5))
	var ai: AiPlayer = _ai(sim)
	sim.step()
	check_eq(ai.enemy_spots().size(), 3, "it sees them")
	check(ai.shell_spots().is_empty(), "too close to its own squad to shell")


func test_no_barrage_on_enemies_it_cannot_see() -> void:
	var sim: Simulation = _sim(4, widen_rows(ROWS, 26, 40))
	for x: int in [10, 11, 12, 13]:
		sim.spawn(UnitType.infantry(), P, Vector2i(x, 5))
	var ai: AiPlayer = _ai(sim)
	_only(sim, &"line_barrage")
	_play(sim, ai, 3.0)
	check(not ai.seen_enemies().any(func(u: SimUnit) -> bool: return u.cell().x < 20), "out of its sight")
	check(not _skill_used(sim, &"line_barrage"), "no barrage on what it cannot see")


func test_emergency_withdraw_for_a_cut_off_group() -> void:
	var sim: Simulation = _sim(4, widen_rows(ROWS, 26, 60))
	var assault: int = _group_of(sim, AiPlayer.Role.ASSAULT)
	# A player tank that takes the AI tank's fire and holds its own, so the
	# AI tank neither wins nor breaks in the test's time.
	_member(sim, &"tank", Vector2i(40, 6), assault)
	var p: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(37, 6))
	p.hp = 1.0e6
	p.stance = SimUnit.Stance.HOLD_FIRE
	var ai: AiPlayer = _ai(sim)
	_only(sim, &"emergency_withdraw")
	_play(sim, ai, 25.0)
	check(_skill_used(sim, &"emergency_withdraw"), "it pulled the cut-off group out")


func test_paratroopers_on_hard_not_on_easy() -> void:
	var dropped: Array[bool] = []
	for d: AiPlayer.Difficulty in [AiPlayer.Difficulty.HARD, AiPlayer.Difficulty.EASY]:
		var sim: Simulation = _sim()
		_hold(sim, RIGHT, E)
		_member(sim, &"scout_car", Vector2i(40, 5), _group_of(sim, AiPlayer.Role.RECON))
		var ai: AiPlayer = _ai(sim, d)
		_only(sim, &"airborne_reinforce", 15.0)
		_play(sim, ai, 25.0)
		dropped.append(_skill_used(sim, &"airborne_reinforce"))
	check(dropped[0], "hard drops paratroopers")
	check(not dropped[1], "easy does not")


func test_it_takes_turns_with_its_deploy_orders() -> void:
	var sim: Simulation = _sim()
	var ai: AiPlayer = _ai(sim)
	sim.sides[E].hand.fill(SideState.EMPTY)
	sim.sides[E].deck = []
	for i: int in 4:
		sim.sides[E].supply = 10.0
		_play(sim, ai, 20.0)
	var used: Dictionary[StringName, bool] = {}
	for c: SimCommand in _commands(sim, SimCommand.Kind.DEPLOY):
		used[c.card] = true
	for order: StringName in Card.deploy_ids():
		check(used.has(order), "%s played" % order)


func test_it_saves_up_for_a_skill_it_wants() -> void:
	var sim: Simulation = _sim()
	_hold(sim, RIGHT, E)
	_member(sim, &"infantry", Vector2i(42, 5), _group_of(sim, AiPlayer.Role.HOLD))
	for x: int in [33, 34, 35]:
		sim.spawn(UnitType.infantry(), P, Vector2i(x, 5))
	var ai: AiPlayer = _ai(sim)
	sim.sides[E].hand = [&"line_barrage", SideState.EMPTY] as Array[StringName]
	sim.sides[E].deck = []
	for i: int in ai.skill_every_ticks():
		sim.step()
	sim.sides[E].supply = Card.cost(&"line_barrage") - 1.0
	ai.update()
	check(ai._saving, "the barrage is worth waiting for")
	check(not _commands(sim, SimCommand.Kind.DEPLOY).any(func(c: SimCommand) -> bool: return Card.is_deploy(c.card)), "no deploy order meanwhile")
	sim.command_log.clear()
	sim.sides[E].supply = 2.0
	for x: int in 8:
		_member(sim, &"breakthrough_tank", Vector2i(46 + x % 4, 1 + x / 4), 0)
	check(sim.supply_rate(E) * AiPlayer.SAVE_MAX_SEC < Card.cost(&"line_barrage") - 2.0, "upkeep eats the income")
	ai.update()
	check(not ai._saving, "then it does not wait for it")


func test_objects_get_their_turn_between_deploy_orders() -> void:
	var r: Array = _builder_setup()
	var sim: Simulation = r[0]
	sim.sides[E].roster = DeployOrder.default_roster()
	_play(sim, r[2], 4.0)
	check(_object(sim, &"obj_mg") != null, "the MG post went down although troops were on offer")
	check(_commands(sim, SimCommand.Kind.DEPLOY).any(func(c: SimCommand) -> bool: return Card.is_deploy(c.card)), "and troops came too")


# --- Objects and infantry ----------------------------------------------------

func _object(sim: Simulation, id: StringName) -> SimUnit:
	for u: SimUnit in sim.units:
		if u.side == E and u.type.object_id == id and u.is_alive():
			return u
	return null


## The AI with an empty hand, a camp standing already, a squad in its support
## group at home, and plenty of supply.
func _builder_setup(d: AiPlayer.Difficulty = AiPlayer.Difficulty.HARD) -> Array:
	var sim: Simulation = _sim()
	var eng: SimUnit = _member(sim, &"infantry", Vector2i(50, 6), _group_of(sim, AiPlayer.Role.SUPPORT))
	var s: SideState = sim.sides[E]
	s.hand = [SideState.EMPTY, SideState.EMPTY, SideState.EMPTY, SideState.EMPTY] as Array[StringName]
	s.deck = []
	s.supply = 10.0
	_no_orders(sim)
	ObjectWorks.finish(sim, ObjectWorks.place(sim, E, &"obj_camp", Vector2i(51, 1)))
	return [sim, eng, _ai(sim, d)]


func test_infantry_build_the_ais_blueprints() -> void:
	var r: Array = _builder_setup()
	var sim: Simulation = r[0]
	var eng: SimUnit = r[1]
	var ai: AiPlayer = r[2]
	_play(sim, ai, 2.0)
	var mg: SimUnit = _object(sim, &"obj_mg")
	check(mg != null, "the MG post blueprint went down")
	if mg == null:
		return
	check(sim.blueprint_cell_ok(E, mg.cell()), "in its own zone")
	_play(sim, ai, 30.0)
	check(not mg.is_blueprint(), "its squad built it")
	check(not sim.armies[E].is_manual(eng.id), "and went back to its general")


func test_slow_orders_still_hand_the_infantry_back() -> void:
	var r: Array = _builder_setup(AiPlayer.Difficulty.EASY)
	var sim: Simulation = r[0]
	var eng: SimUnit = r[1]
	_play(sim, r[2], 45.0)
	var mg: SimUnit = _object(sim, &"obj_mg")
	check(mg != null and not mg.is_blueprint(), "built on easy too")
	check(not sim.armies[E].is_manual(eng.id), "the squad is its general's again")


func test_a_destroyed_object_is_rebuilt_on_the_same_spot() -> void:
	var r: Array = _builder_setup()
	var sim: Simulation = r[0]
	var ai: AiPlayer = r[2]
	_play(sim, ai, 32.0)
	var mg: SimUnit = _object(sim, &"obj_mg")
	check(mg != null and not mg.is_blueprint(), "built first")
	if mg == null:
		return
	var spot: Vector2i = mg.cell()
	mg.hp = 0.0
	sim.sides[E].supply = 10.0
	_play(sim, ai, 32.0)
	var again: SimUnit = _object(sim, &"obj_mg")
	check(again != null and again != mg, "put down again")
	if again != null:
		check_eq(again.cell(), spot, "on the same spot")
		check(not again.is_blueprint(), "and rebuilt")


func test_the_ai_keeps_one_of_each_object_and_pays_once() -> void:
	var r: Array = _builder_setup(AiPlayer.Difficulty.EASY)
	var sim: Simulation = r[0]
	sim.sides[E].supply = 30.0
	_play(sim, r[2], 120.0)
	for id: StringName in [&"obj_camp", &"obj_mg", &"obj_at_gun"] as Array[StringName]:
		var n: int = sim.units.filter(func(u: SimUnit) -> bool: return u.side == E and u.type.object_id == id).size()
		check_eq(n, 1, "one %s" % id)


func test_the_ai_builds_nothing_without_infantry() -> void:
	var sim: Simulation = _sim()
	var s: SideState = sim.sides[E]
	s.hand = [SideState.EMPTY, SideState.EMPTY, SideState.EMPTY, SideState.EMPTY] as Array[StringName]
	s.deck = []
	s.supply = 10.0
	var ai: AiPlayer = _ai(sim)
	_play(sim, ai, 10.0)
	check(_object(sim, &"obj_mg") == null, "nobody to build it")
	_member(sim, &"infantry", Vector2i(50, 6), _group_of(sim, AiPlayer.Role.SUPPORT))
	_play(sim, ai, 60.0)
	check(_object(sim, &"obj_mg") != null and not _object(sim, &"obj_mg").is_blueprint(), "a squad that turns up builds it")


func test_each_point_it_holds_gets_a_machine_gun_nest() -> void:
	var l: Array = _lanes()
	var sim: Simulation = l[0]
	_hold(sim, 0, E)
	_hold(sim, 1, E)
	for y: int in [5, 45]:
		sim.spawn(UnitType.tank(), E, Vector2i(30, y))
		sim.spawn(UnitType.of(&"infantry"), E, Vector2i(30, y + 1))
	for i: int in 26 * Simulation.TICK_RATE:
		sim.step()
	var ai: AiPlayer = _ai(sim)
	var spots: Array[Vector2i] = []
	for i: int in 2:
		var at: Vector2i = ai.objects.spot(&"obj_mg")
		spots.append(at)
		sim.spawn(FieldObject.type_of(&"obj_mg"), E, at)
	check(absi(spots[0].y - spots[1].y) >= 30, "one at each: %s" % [spots])
	check_eq(ai.objects.spot(&"obj_mg"), Vector2i(-1, -1), "and no third")


## The AI holding the right-hand point as its own ground, a squad there and
## a camp.
func _point_setup(supply: float) -> Array:
	var r: Array = _builder_setup()
	var sim: Simulation = r[0]
	_hold(sim, RIGHT, E)
	sim.spawn(UnitType.of(&"infantry"), E, Vector2i(46, 3))
	for i: int in 26 * Simulation.TICK_RATE:
		sim.step()
	sim.sides[E].supply = supply
	return r


func test_it_does_not_build_where_a_blueprint_was_just_shot_to_pieces() -> void:
	var r: Array = _point_setup(10.0)
	var sim: Simulation = r[0]
	var ai: AiPlayer = r[2]
	_play(sim, ai, 3.0)
	var b: SimUnit = _object(sim, &"obj_mg")
	check(b != null and b.is_blueprint(), "a blueprint")
	if b == null:
		return
	var at: Vector2 = AiPlayer.cells_of(b)
	b.hp = 0.0
	var before: Array[SimUnit] = sim.units.duplicate()
	for i: int in 40:
		sim.sides[E].supply = 10.0
		_play(sim, ai, 1.0)
		for u: SimUnit in sim.units:
			if u.side == E and u.type.is_object() and u.is_alive() and not before.has(u):
				check(AiPlayer.cells_of(u).distance_to(at) > AiObjects.LOST_CELLS, "%s goes elsewhere" % u.type.object_id)


func test_it_does_not_build_under_the_enemys_eyes() -> void:
	var r: Array = _point_setup(10.0)
	var sim: Simulation = r[0]
	var foe: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(38, 3))
	foe.type.weapon = null
	_play(sim, r[2], 10.0)
	for u: SimUnit in sim.units:
		if u.side == E and u.type.is_object() and u.type.object_id != &"obj_camp":
			check(AiPlayer.cells_of(u).distance_to(AiPlayer.cells_of(foe)) > AiObjects.SAFE_CELLS, "well away from it")


func test_a_squad_far_away_is_not_sent_across_the_map_to_build() -> void:
	var rows: Array[String] = widen_rows(ROWS, 12, 60)
	var sim: Simulation = _sim(4, rows)
	_member(sim, &"infantry", Vector2i(110, 6), _group_of(sim, AiPlayer.Role.SUPPORT))
	_hold(sim, LEFT, E)
	sim.spawn(UnitType.tank(), E, Vector2i(9, 3))
	for i: int in 26 * Simulation.TICK_RATE:
		sim.step()
	check(sim.blueprint_cell_ok(E, Vector2i(9, 3)), "its own zone")
	var ai: AiPlayer = _ai(sim)
	var o: Array = ai.objects.plan(&"obj_mg", [] as Array[SimUnit])
	check(o.is_empty() or (o[0] as Vector2i).x > 60, "nobody there to build: %s" % [o])


func test_spare_supply_goes_into_an_observation_post_and_a_signal_station() -> void:
	var kinds: Array[StringName] = [&"obj_obs_post", &"obj_comm", &"obj_wire"]
	for spare: bool in [false, true]:
		var r: Array = _point_setup(0.0)
		var sim: Simulation = r[0]
		for i: int in 4:
			sim.spawn(UnitType.tank(), E, Vector2i(46 + i, 5))
		for i: int in 150:
			sim.sides[E].supply = AiObjects.SPARE_SUPPLY + 2.0 if spare else 2.5
			_play(sim, r[2], 1.0)
		var ordered: Array[StringName] = []
		for c: SimCommand in _commands(sim, SimCommand.Kind.BUILD_OBJECT):
			ordered.append(c.object_id)
		for id: StringName in kinds:
			check_eq(ordered.has(id), spare, "%s with %s supply (%s)" % [id, "spare" if spare else "little", ordered])


# --- Whole matches ------------------------------------------------------------

func test_ai_against_ai_replays() -> void:
	var hashes: Array[int] = []
	for run: int in 2:
		var map: GameMap = map_from_rows(ROWS)
		map.config.weight_cap = 40
		map.config.hand_size = 4
		map.config.deck_size = 8
		map.config.start_supply = 5
		map.config.supply_cap = 10
		var sim: Simulation = Simulation.new(map, 9)
		AiPlayer.setup(sim, P, 1)
		AiPlayer.setup(sim, E, 2)
		var a: AiPlayer = AiPlayer.new(sim, P, AiPlayer.Difficulty.NORMAL, 1)
		var b: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)
		for i: int in 120 * Simulation.TICK_RATE:
			sim.step()
			a.update()
			b.update()
		check(not _commands(sim, SimCommand.Kind.GROUP_ORDER, P).is_empty(), "the player AI leads its generals")
		check(not _commands(sim, SimCommand.Kind.GROUP_ORDER, E).is_empty(), "so does the enemy AI")
		hashes.append(sim.state_hash())
	check_eq(hashes[0], hashes[1], "same seed, same match")


# --- More generals --------------------------------------------------------------

func _start_sim(supply_cap: float = 15.0) -> Simulation:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 200
	map.config.hand_size = 4
	map.config.deck_size = 8
	map.config.supply_cap = supply_cap
	var sim: Simulation = Simulation.new(map, 4)
	AiPlayer.setup(sim, E, 4)
	return sim


func test_it_recruits_once_its_generals_have_enough_units_and_shares_them_out() -> void:
	var sim: Simulation = _start_sim()
	var a: Army = sim.armies[E]
	check_eq(a.group_count(), GeneralRules.START_GENERALS, "starts like a player")
	var ai: AiPlayer = _ai(sim)
	check_eq(ai.recruit.think({}), 0.0, "nothing to save for with no units")
	for i: int in 12:
		_member(sim, &"light_tank", Vector2i(34 + i % 6, 4 + i / 6), i % 3)
	sim.sides[E].supply = 5.0
	check_eq(ai.recruit.think({}), float(GeneralRules.RECRUIT_COST), "saves up")
	sim.sides[E].supply = 12.0
	ai.recruit.think({})
	for i: int in 2 * Simulation.TICK_RATE:
		sim.step()
		ai.update()
	check_eq(a.group_count(), 4, "one more")
	check_eq(_commands(sim, SimCommand.Kind.RECRUIT).size(), 1, "asked once")
	check_eq(a.generals[3].specialty, General.Specialty.ARMOR, "a second armour general")
	check_eq(a.card_count(3, sim.group_units()), 3, "with a quarter of the units")


func test_it_does_not_save_for_what_the_map_cannot_hold() -> void:
	var sim: Simulation = _start_sim(10.0)
	for i: int in 12:
		_member(sim, &"light_tank", Vector2i(34 + i % 6, 4 + i / 6), i % 3)
	check_eq(_ai(sim).recruit.think({}), 0.0, "a supply cap under 12")
