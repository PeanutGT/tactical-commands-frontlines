extends TestCase
## Generals leading squads (docs/core_redesign.md sections 6 and 10, task 5):
## 攻擊、防守、掩護、迂迴、待命 place a group's squads and vehicles in a line
## and keep them there; a squad the player orders directly is taken over until
## H hands it back; plans switch after 10 s; generals report contact and
## being pinned down.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const SEC: int = SoldierRules.TICK_RATE
const W: int = 80
const H: int = 50
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"]
const CAPS: PackedInt32Array = [24, 4, 4, 4, 4]
## Map is W×H cells of 20 m: 1600 m × 1000 m.
const START_M: Vector2 = Vector2(200, 500)
const TARGET: Vector2i = Vector2i(40, 25)

var world: SoldierWorld


func _setup(seed_value: int = 5) -> void:
	var rows: Array[String] = []
	for y: int in H:
		rows.append(".".repeat(W))
	var map: GameMap = map_from_rows(rows, [], 20.0)
	map.config.weight_cap = 40
	world = SoldierWorld.new(map, seed_value)
	check_eq(world.setup_army(P, LINEUP, CAPS), Army.Setup.OK, "line-up accepted")


## `count` infantry squads in a column at START_M, in group `g`.
func _squads(count: int, g: int = 0) -> Array[Squad]:
	var out: Array[Squad] = []
	for i: int in count:
		var sq: Squad = world.add_squad(P, START_M + Vector2(0, (i - count * 0.5) * 40.0))
		check(world.assign(P, sq.id, g), "squad joins group %d" % g)
		out.append(sq)
	return out


func _run(sec: float) -> void:
	for i: int in int(sec * SEC):
		world.step()


func _target_m() -> Vector2:
	return (Vector2(TARGET) + Vector2(0.5, 0.5)) * world.map.config.meters_per_cell


func _army() -> Army:
	return world.armies[P]


func test_attack_puts_the_group_in_a_line_at_the_target() -> void:
	_setup()
	var squads: Array[Squad] = _squads(3)
	check(world.group_order(P, 0, GroupOrder.Kind.ATTACK, TARGET), "order accepted")
	check(not world.group_order(P, 0, GroupOrder.Kind.DEFEND, Vector2i(W + 5, 3)), "a target off the map is refused")
	check(not world.group_order(P, 0, GroupOrder.Kind.ATTACK), "attack needs a target")
	check_eq(_army().orders[0].kind, GroupOrder.Kind.ATTACK, "order kept")
	_run(2.0)
	for sq: Squad in squads:
		check(sq.moving or sq.needs_path, "squad on its way")
		check_eq(sq.formation, Squad.Shape.WEDGE, "attacks in a wedge")
	_run(600.0)
	var ys: Array[float] = []
	for sq: Squad in squads:
		check(sq.anchor.distance_to(_target_m()) <= 2.0 * SoldierRules.GROUP_LINE_SPACING_M, "squad at the target, %s" % sq.anchor)
		check(absf(sq.anchor.x - _target_m().x) <= SoldierRules.GROUP_ARRIVE_M, "a line square to the advance")
		ys.append(sq.anchor.y)
	ys.sort()
	check(ys[1] - ys[0] >= SoldierRules.GROUP_LINE_SPACING_M * 0.8 and ys[2] - ys[1] >= SoldierRules.GROUP_LINE_SPACING_M * 0.8,
		"squads spread along the line, %s" % [ys])


func test_defend_digs_in_and_screen_spreads_wider() -> void:
	_setup()
	var squads: Array[Squad] = _squads(3)
	world.group_order(P, 0, GroupOrder.Kind.DEFEND, TARGET)
	_run(2.0)
	for sq: Squad in squads:
		check_eq(sq.formation, Squad.Shape.LINE, "a defensive line")
		check_eq(sq.posture, Squad.Posture.AUTO, "not prone while walking up")
	_run(600.0)
	for sq: Squad in squads:
		check_eq(sq.posture, Squad.Posture.PRONE, "dug in at the line")
		check(sq.facing.x > 0.9, "facing the enemy side, %s" % sq.facing)
	var defend_span: float = _span(squads)
	world.group_order(P, 0, GroupOrder.Kind.SCREEN, TARGET)
	_run(2.0)
	for sq: Squad in squads:
		check_eq(sq.posture, Squad.Posture.AUTO, "a screen does not dig in")
	_run(600.0)
	check(_span(squads) > defend_span * 1.5, "screen is wider than the defence: %.0f vs %.0f" % [_span(squads), defend_span])


func _span(squads: Array[Squad]) -> float:
	var lo: float = INF
	var hi: float = -INF
	for sq: Squad in squads:
		lo = minf(lo, sq.anchor.y)
		hi = maxf(hi, sq.anchor.y)
	return hi - lo


func test_standby_stops_the_group_where_it_is() -> void:
	_setup()
	var squads: Array[Squad] = _squads(2)
	world.group_order(P, 0, GroupOrder.Kind.ATTACK, TARGET)
	_run(20.0)
	check(world.group_order(P, 0, GroupOrder.Kind.STANDBY), "standby needs no target")
	var where: Array[Vector2] = []
	for sq: Squad in squads:
		where.append(sq.anchor)
	_run(30.0)
	for i: int in squads.size():
		check(not squads[i].moving and not squads[i].needs_path, "stopped")
		check(squads[i].anchor.distance_to(where[i]) < 1.0, "stays put")


func test_flank_goes_round_first_then_attacks() -> void:
	_setup()
	var squads: Array[Squad] = _squads(2)
	world.group_order(P, 0, GroupOrder.Kind.FLANK, TARGET)
	var o: GroupOrder = _army().orders[0]
	var off: float = (Vector2(o.waypoint) - Vector2(TARGET)).length() * world.map.config.meters_per_cell
	check(off >= GeneralRules.FLANK_OFFSET_M * 0.8, "waypoint to one side of the target, %.0f m" % off)
	_run(2.0)
	for sq: Squad in squads:
		check_eq(sq.formation, Squad.Shape.COLUMN, "marches in column")
	_run(900.0)
	check(o.turned, "turned towards the target")
	for sq: Squad in squads:
		check(sq.anchor.distance_to(_target_m()) <= 2.0 * SoldierRules.GROUP_LINE_SPACING_M, "ends at the target, %s" % sq.anchor)
		check_eq(sq.formation, Squad.Shape.WEDGE, "attacks in a wedge")


func test_vehicles_take_a_place_in_the_line_too() -> void:
	_setup()
	var squads: Array[Squad] = _squads(2)
	var apc: CombatVehicle = world.add_vehicle(P, START_M + Vector2(-40, 0), &"apc")
	check(world.assign(P, apc.id, 0), "vehicle joins")
	world.group_order(P, 0, GroupOrder.Kind.ATTACK, TARGET)
	_run(300.0)
	check(apc.ground_pos().distance_to(_target_m()) <= 2.0 * SoldierRules.GROUP_LINE_SPACING_M, "vehicle at the target, %s" % apc.ground_pos())
	for sq: Squad in squads:
		check(sq.anchor.distance_to(apc.ground_pos()) >= SoldierRules.GROUP_LINE_SPACING_M * 0.8, "own spot in the line")


func test_ordering_a_member_takes_it_over_until_h() -> void:
	_setup()
	var squads: Array[Squad] = _squads(2)
	var mine: Squad = squads[0]
	var aside: Vector2 = START_M + Vector2(0, -300)
	check(world.command_move(P, mine.id, aside), "player order accepted")
	check(_army().is_manual(mine.id), "taken over")
	world.group_order(P, 0, GroupOrder.Kind.ATTACK, TARGET)
	_run(300.0)
	check(mine.anchor.distance_to(aside) < 5.0, "the general leaves it alone, %s" % mine.anchor)
	check(squads[1].anchor.distance_to(_target_m()) <= 2.0 * SoldierRules.GROUP_LINE_SPACING_M, "the rest attack")
	check_eq(world.hand_back(P, PackedInt32Array([mine.id, squads[1].id])), 1, "only the taken-over squad goes back")
	check(not _army().is_manual(mine.id), "back under its general")
	_run(400.0)
	check(mine.anchor.distance_to(_target_m()) <= 2.0 * SoldierRules.GROUP_LINE_SPACING_M, "rejoins the line, %s" % mine.anchor)


func test_player_orders_on_idle_squads_or_the_enemy_side() -> void:
	_setup()
	var idle: Squad = world.add_squad(P, START_M)
	var enemy: Squad = world.add_squad(E, START_M + Vector2(600, 0))
	check(world.command_move(P, idle.id, START_M + Vector2(100, 0)), "idle squads take orders")
	check(not _army().is_manual(idle.id), "nothing to take over outside a group")
	check(not world.command_move(P, enemy.id, START_M), "cannot order the enemy")
	world.group_order(P, 0, GroupOrder.Kind.ATTACK, TARGET)
	_run(200.0)
	check(idle.anchor.distance_to(START_M + Vector2(100, 0)) < 5.0, "the general does not lead idle squads")


func test_posture_and_formation_orders_also_take_over() -> void:
	_setup()
	var sq: Squad = _squads(1)[0]
	check(world.command_posture(P, sq.id, Squad.Posture.CROUCH), "posture order")
	check_eq(sq.posture, Squad.Posture.CROUCH, "posture set")
	check(_army().is_manual(sq.id), "taken over")
	world.hand_back(P, PackedInt32Array([sq.id]))
	check(world.command_formation(P, sq.id, Squad.Shape.COLUMN), "formation order")
	check_eq(sq.formation, Squad.Shape.COLUMN, "formation set")
	check(_army().is_manual(sq.id), "taken over again")


func test_shaken_squads_fall_back_and_rejoin() -> void:
	_setup()
	var squads: Array[Squad] = _squads(2)
	world.group_order(P, 0, GroupOrder.Kind.DEFEND, TARGET)
	_run(600.0)
	var shaken: Squad = squads[0]
	var line: Vector2 = shaken.anchor
	for s: Soldier in shaken.soldiers:
		s.morale = SoldierRules.GROUP_FALLBACK_MORALE - 10.0
	_run(2.0)
	check(_army().falling_back.has(shaken.id), "falling back")
	var furthest: float = line.x
	for i: int in 30:
		_run(5.0)
		furthest = minf(furthest, shaken.anchor.x)
	check(furthest < line.x - GeneralRules.FALLBACK_M * 0.5, "pulled back towards home, to x %.0f from %.0f" % [furthest, line.x])
	_run(400.0)
	check(not _army().falling_back.has(shaken.id), "recovered")
	check(shaken.anchor.distance_to(line) <= SoldierRules.GROUP_ARRIVE_M * 2.0, "back in the line, %s" % shaken.anchor)


func test_plans_switch_after_ten_seconds_and_speed_the_squads() -> void:
	_setup()
	var sq: Squad = _squads(1)[0]
	check(world.set_plan(P, 0, BattlePlan.Plan.ASSAULT), "plan accepted")
	_run(GeneralRules.PLAN_TRANSITION_SEC - 1.0)
	check_eq(_army().active_plan(0, world.tick), BattlePlan.Plan.NONE, "no plan while switching")
	var before: float = sq.mods.mult(UnitMods.Stat.SPEED)
	_run(2.0)
	check_eq(_army().active_plan(0, world.tick), BattlePlan.Plan.ASSAULT, "in effect after 10 s")
	check(sq.mods.mult(UnitMods.Stat.SPEED) > before + 0.1, "assault speeds the squad: %.2f -> %.2f" % [before, sq.mods.mult(UnitMods.Stat.SPEED)])
	check(not world.set_plan(P, 9, BattlePlan.Plan.HOLD), "no such group")


func test_generals_report_contact_and_being_pinned() -> void:
	_setup()
	var squads: Array[Squad] = _squads(2)
	world.add_squad(E, START_M + Vector2(150, 0))
	_run(2.0)
	var kinds: Array[int] = []
	for r: GroupReport in _army().reports:
		kinds.append(r.kind)
		check_eq(r.group, 0, "the group's own report")
	check(kinds.has(GroupReport.Kind.CONTACT), "contact reported")
	var before: int = _army().reports.size()
	for sq: Squad in squads:
		for s: Soldier in sq.soldiers:
			s.suppression = SoldierRules.SUPPRESS_MAX
	_run(1.1)
	var pinned: int = 0
	for r: GroupReport in _army().reports:
		if r.kind == GroupReport.Kind.PINNED:
			pinned += 1
	check_eq(pinned, 1, "pinned down reported once")
	check(_army().reports.size() > before, "new report")
	var text: String = GroupText.report_text(_army().reports[-1], _army(), world.map)
	check(text.begins_with(_army().generals[0].display_name), "vague line names the general: %s" % text)


func test_same_orders_give_the_same_battle() -> void:
	var hashes: Array[int] = []
	for run: int in 2:
		_setup(9)
		_squads(3)
		world.add_squad(E, START_M + Vector2(700, 0))
		world.group_order(P, 0, GroupOrder.Kind.FLANK, TARGET)
		world.set_plan(P, 0, BattlePlan.Plan.HOLD)
		_run(60.0)
		hashes.append(world.state_hash())
		world.dispose()
	check_eq(hashes[0], hashes[1], "deterministic")
