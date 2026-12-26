extends TestCase
## General bonuses that used to be worked out but never applied (caution note
## for PR #18): health and organization caps, the casualty trait, artillery
## cards, 手續繁多 on buff cards, and the generals' command skills. Also the
## 迂迴 waypoint near water and the map edge.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const W: int = 60
const H: int = 40
## 瓦萊里安・索恩 (armour, org +20%), 伊蓮娜・維斯 (guerrilla, health −10%),
## 祁雲舒 (logistics, losses −30%, cards +1), 朵拉・凡恩 (recon, decrypt
## cooldown −25%, sight −10% while decrypting). All of it for the whole army.
const LINEUP: Array[StringName] = [&"valerian_thorne", &"elena_weiss", &"qi_yunshu", &"dora_vane"]
const VALERIAN: int = 0
const ELENA: int = 1
const QI: int = 2
const DORA: int = 3
## With 塞巴斯蒂安・洛克伍德 (artillery cards +15%) as the recon general.
const GUNS: Array[StringName] = [&"valerian_thorne", &"elena_weiss", &"qi_yunshu", &"sebastian_lockwood"]


static func _rows(water_x: int = -1) -> Array[String]:
	var out: Array[String] = []
	for y: int in H:
		var r: String = ""
		for x: int in W:
			if x == water_x:
				r += "~"
			elif y <= 1 and x <= 1:
				r += "p"
			elif y >= H - 2 and x >= W - 2:
				r += "e"
			else:
				r += "."
		out.append(r)
	return out


static func _sim(water_x: int = -1, lineup: Array[StringName] = LINEUP) -> Simulation:
	var map: GameMap = map_from_rows(_rows(water_x))
	map.config.weight_cap = 40
	map.config.hand_size = 4
	map.config.supply_cap = 20
	var sim: Simulation = Simulation.new(map, 5)
	sim.setup_army(P, lineup)
	return sim


## A unit of `type` at `cell`, put in group `g` and refreshed.
static func _member(sim: Simulation, type: UnitType, cell: Vector2i, g: int) -> SimUnit:
	var u: SimUnit = sim.spawn(type, P, cell)
	sim.armies[P].assign(u, g, sim.tick)
	sim.armies[P].refresh(sim.group_units(), sim.tick)
	return u


static func _run(sim: Simulation, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		sim.step()


# --- Health, organization, losses --------------------------------------------

func test_health_cap_is_the_same_in_and_out_of_a_group() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _member(sim, UnitType.infantry(), Vector2i(10, 10), ELENA)
	check(is_equal_approx(u.max_hp(), u.type.max_hp * 0.9), "防護單薄: health cap −10%")
	check(is_equal_approx(u.hp, u.max_hp()), "a full unit stays full")
	check_eq(u.figures(), u.type.figures, "and keeps all its figures")
	u.hp = u.max_hp() * 0.5
	sim.armies[P].assign(u, Army.IDLE, sim.tick)
	sim.armies[P].refresh(sim.group_units(), sim.tick)
	check(is_equal_approx(u.hp, u.type.max_hp * 0.9 * 0.5), "leaving its group changes nothing: %s" % u.hp)


func test_organization_cap() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _member(sim, UnitType.tank(), Vector2i(10, 10), VALERIAN)
	check(is_equal_approx(u.max_org(), u.type.max_org * 1.2), "嚴格紀律: organization cap +20%")
	check(is_equal_approx(u.org, u.max_org()), "a full unit stays full")
	check(not u.is_suppressed(), "not suppressed")


func test_casualty_trait_cuts_the_counted_loss() -> void:
	var sim: Simulation = _sim()
	var qi: SimUnit = _member(sim, UnitType.infantry(), Vector2i(10, 10), QI)
	var other: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(50, 30))
	other.mods = UnitMods.new()
	check(is_equal_approx(Battle.soldier_value(qi), Battle.unit_value(qi) / qi.type.figures * 0.7), "愛惜兵力: −30%")
	check(is_equal_approx(Battle.soldier_value(other), Battle.unit_value(other) / other.type.figures), "the other side: full value")


# --- Cards ---------------------------------------------------------------------

func test_artillery_cards_hit_harder_with_the_spotters_recon_in_sight() -> void:
	var sim: Simulation = _sim(-1, GUNS)
	var at: Vector2 = Vector2(30.5, 20.5)
	check(is_equal_approx(Support.artillery_mult(sim, P, at), 1.0), "no recon: no bonus")
	var scout: SimUnit = _member(sim, UnitType.of(&"scout_car"), Vector2i(28, 20), 0)
	check(is_equal_approx(Support.artillery_mult(sim, P, at), 1.15), "砲兵觀測: +15% with a scout car seeing it")
	var far: Vector2 = Vector2(28.5, 20.5) + Vector2(sim.vision.sight_cells(scout) + 2.0, 0.0)
	check(is_equal_approx(Support.artillery_mult(sim, P, far), 1.0), "out of its sight: none")
	_member(sim, UnitType.infantry(), Vector2i(29, 20), 1)
	check(is_equal_approx(Support.artillery_mult(sim, E, at), 1.0), "the other side gets nothing")


func test_red_tape_costs_deploy_orders_and_buff_cards_one_more() -> void:
	var sim: Simulation = _sim()
	check_eq(sim.support_cost(P, &"forced_march"), Card.cost(&"forced_march") + 1, "手續繁多: +1")
	check_eq(sim.support_cost(E, &"forced_march"), Card.cost(&"forced_march"), "not for the other side")
	check_eq(sim.support_cost(P, &"artillery"), Card.cost(&"artillery"), "not a buff card: base cost")
	check_eq(DeployOrder.cost(&"deploy_light", sim.armies[P]), DeployOrder.cost(&"deploy_light", null) + 1, "deploy orders too")


# --- Command skills --------------------------------------------------------------

func test_breakthrough_speeds_the_army_then_cools_down() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _member(sim, UnitType.tank(), Vector2i(10, 10), VALERIAN)
	var before: float = u.mods.mult(UnitMods.Stat.SPEED)
	sim.issue(SimCommand.general_skill(P, VALERIAN))
	sim.step()
	var a: Army = sim.armies[P]
	check(a.skill_active(VALERIAN, sim.tick), "running")
	check(is_equal_approx(u.mods.mult(UnitMods.Stat.SPEED), before + 0.4), "突破: speed +40%%: %s" % u.mods.mult(UnitMods.Stat.SPEED))
	check(not GeneralSkills.use(sim, P, VALERIAN), "cannot be used again while cooling down")
	_run(sim, 10.5)
	check(not a.skill_active(VALERIAN, sim.tick), "over after 10 s")
	check(is_equal_approx(u.mods.mult(UnitMods.Stat.SPEED), before), "speed back")
	check(a.skill_cooldown_left(VALERIAN, sim.tick) > 70.0, "cooling down: %s" % a.skill_cooldown_left(VALERIAN, sim.tick))


func test_airdrop_heals_the_army() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _member(sim, UnitType.infantry(), Vector2i(10, 10), QI)
	var idle: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(14, 10))
	u.hp = u.max_hp() * 0.5
	idle.hp = idle.max_hp() * 0.5
	check(GeneralSkills.use(sim, P, QI), "空投補給 used")
	check(is_equal_approx(u.hp, u.max_hp() * 0.7), "member +20%%: %s" % u.hp)
	check(is_equal_approx(idle.hp, idle.max_hp() * 0.7), "idle units too: %s" % idle.hp)


func test_ambush_boosts_the_first_volley_only() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _member(sim, UnitType.infantry(), Vector2i(10, 10), ELENA)
	var t: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(12, 10))
	var plain: float = sim.shot_damage(u, t)
	check(GeneralSkills.use(sim, P, ELENA), "伏擊 used")
	check(is_equal_approx(sim.shot_damage(u, t), plain * 1.5), "armed: +50%")
	GeneralSkills.fired(u, sim.tick)
	check(not u.ambush_armed, "first shot taken")
	check(is_equal_approx(sim.shot_damage(u, t), plain * 1.5), "the rest of the volley too")
	sim.tick += GeneralSkills.AMBUSH_VOLLEY_TICKS + 1
	check(is_equal_approx(sim.shot_damage(u, t), plain), "later shots: normal")


## A squad and a tank section of group `g`.
func _world_group(sim: Simulation, g: int) -> Array:
	sim.map.config.weight_cap = 100
	return [sim.field_card(&"infantry", P, Vector2i(10, 10), g) as Squad, sim.field_card(&"tank", P, Vector2i(10, 14), g) as CombatVehicle]


func test_airdrop_mends_squads_and_vehicles() -> void:
	var sim: Simulation = _sim()
	var l: Array = _world_group(sim, QI)
	var sq: Squad = l[0]
	var tank: CombatVehicle = l[1]
	for s: Soldier in sq.soldiers:
		s.hp = s.max_hp() * 0.5
	tank.hp = tank.max_hp * 0.5
	check(GeneralSkills.use(sim, P, QI), "空投補給 used")
	for s: Soldier in sq.soldiers:
		check(is_equal_approx(s.hp, s.max_hp() * 0.7), "man +20%%: %s" % s.hp)
	check(is_equal_approx(tank.hp, tank.max_hp * 0.7), "vehicle +20%%: %s" % tank.hp)


func test_health_traits_reach_squads_and_vehicles() -> void:
	var plain: Simulation = _sim(-1, [&"helan_ce", &"casimir_lerot", &"murtagh_hard", &"dora_vane"])
	var full: float = (_world_group(plain, 0)[1] as CombatVehicle).max_hp
	var sim: Simulation = _sim()
	var l: Array = _world_group(sim, 0)
	sim.step()
	var man: Soldier = (l[0] as Squad).soldiers[0]
	var tank: CombatVehicle = l[1]
	check(is_equal_approx(man.max_hp(), SoldierRules.SOLDIER_HP * 0.9) and is_equal_approx(man.hp, man.max_hp()), "防護單薄: a man starts at 90 of 90: %s" % man.hp)
	check(is_equal_approx(tank.max_hp, full * 0.9) and is_equal_approx(tank.hp, tank.max_hp), "and a tank 10%% lower, still whole: %s of %s" % [tank.hp, full])
	for i: int in 3 * Simulation.TICK_RATE:
		sim.step()
	check(is_equal_approx(tank.max_hp, full * 0.9), "counted once, not every tick")


func test_organization_trait_reaches_the_morale_of_squads() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _world_group(sim, 0)[0]
	sim.step()
	var man: Soldier = sq.soldiers[0]
	check(is_equal_approx(man.morale, SoldierRules.MORALE_START * 1.2), "嚴格紀律: morale starts at 120: %s" % man.morale)
	man.morale = 110.0
	for i: int in 10 * Simulation.TICK_RATE:
		sim.step()
	check(is_equal_approx(man.morale, SoldierRules.MORALE_START * 1.2), "and recovers up to it, not to 100: %s" % man.morale)


func test_ambush_arms_squads_and_vehicles_for_one_volley() -> void:
	var sim: Simulation = _sim()
	var l: Array = _world_group(sim, ELENA)
	check(GeneralSkills.use(sim, P, ELENA), "伏擊 used")
	for e: GroupUnit in l:
		check(e.ambush_armed, "%s armed" % e.type.id)
	sim.field_card(&"infantry", E, Vector2i(18, 12))
	var fired: Dictionary[int, bool] = {}
	for i: int in 30 * Simulation.TICK_RATE:
		sim.step()
		for e: GroupUnit in l:
			if not e.ambush_armed and not fired.has(e.id):
				fired[e.id] = true
				check(is_equal_approx(GeneralSkills.ambush_mult(e, sim.tick), 1.5), "%s: its first volley +50%%" % e.type.id)
	check_eq(fired.size(), 2, "both fired")
	for e: GroupUnit in l:
		check(is_equal_approx(GeneralSkills.ambush_mult(e, e.ambush_tick + GeneralSkills.AMBUSH_VOLLEY_TICKS + 1), 1.0), "%s: later shots normal" % e.type.id)


func test_a_round_fired_from_ambush_hits_harder() -> void:
	var worst: Array[float] = []
	for armed: bool in [false, true]:
		var sim: Simulation = _sim()
		_world_group(sim, ELENA)
		sim.field_card(&"tank", E, Vector2i(22, 14))
		if armed:
			GeneralSkills.use(sim, P, ELENA)
		var hit: float = 0.0
		for i: int in 8 * Simulation.TICK_RATE:
			sim.step()
			for v: CombatVehicle in sim.vehicles_of(E):
				hit = maxf(hit, v.max_hp - v.hp)
				v.hp = v.max_hp
		worst.append(hit)
	check(worst[0] > 0.0 and is_equal_approx(worst[1], worst[0] * 1.5), "hardest hit %s plain, %s from ambush" % worst)


func test_decrypt_reveals_the_enemy_for_a_while_and_dims_own_sight() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _member(sim, UnitType.infantry(), Vector2i(10, 10), DORA)
	var a: Army = sim.armies[P]
	var sight: float = u.mods.mult(UnitMods.Stat.VISION)
	sim.issue(SimCommand.general_skill(P, DORA))
	sim.step()
	check_eq(sim.vision.reveal[P], 1, "enemy units revealed")
	check(GeneralSkills.decrypting(sim, P), "decrypt running")
	check(is_equal_approx(u.mods.mult(UnitMods.Stat.VISION), sight - 0.1), "全神貫注: own sight −10%")
	check(is_equal_approx(a.skill_cooldown_left(DORA, sim.tick), 90.0), "解碼高手: 120 s −25%%: %s" % a.skill_cooldown_left(DORA, sim.tick))
	_run(sim, 15.5)
	check_eq(sim.vision.reveal[P], 0, "reveal over after 15 s")
	check(not GeneralSkills.decrypting(sim, P), "no longer decrypting")
	check(is_equal_approx(u.mods.mult(UnitMods.Stat.VISION), sight), "sight back")
	var enemy: SideState = SideState.new()
	enemy.hand = [&"artillery", SideState.EMPTY] as Array[StringName]
	enemy.deck = [&"smoke"] as Array[StringName]
	check_eq(HandBar.decrypt_text(enemy), "破譯：敵方手牌 %s，下一張 %s" % [Card.display_name(&"artillery"), Card.display_name(&"smoke")], "shows hand and next card")


func test_group_bar_texts() -> void:
	var sim: Simulation = _sim()
	var a: Army = sim.armies[P]
	check_eq(GroupBar.skill_text(a, VALERIAN, sim.tick), "突破", "ready: its name")
	GeneralSkills.use(sim, P, VALERIAN)
	check_eq(GroupBar.skill_text(a, VALERIAN, sim.tick), "突破 生效 10", "running")


# --- 迂迴 ---------------------------------------------------------------------------

func test_flank_waypoint_stays_on_this_side_of_water() -> void:
	# A river runs north-south at x = 30; the target stands just west of it,
	# attacked from the south: the east flank would be across the river.
	var sim: Simulation = _sim(30)
	var target: Vector2i = Vector2i(26, 20)
	var wp: Vector2i = GroupLeader.flank_waypoint(sim, P, Vector2(26, 38), target)
	check(wp.x < 30, "west of the river: %s" % wp)
	check(Movement.passable(sim.map, wp, false), "on passable ground")


func test_flank_waypoint_keeps_off_the_map_edge() -> void:
	# Target 3 cells from the top edge, attacked from the west: the north
	# flank has no room, so the general swings south.
	var sim: Simulation = _sim()
	var target: Vector2i = Vector2i(40, 3)
	var wp: Vector2i = GroupLeader.flank_waypoint(sim, P, Vector2(5, 3), target)
	check(wp.y > target.y + 10, "south flank: %s" % wp)


# --- Shared path searches -------------------------------------------------------

func test_units_moving_together_share_one_search_and_still_reach_their_own_cells() -> void:
	# A river at x = 30 with one bridge at y = 20.
	var rows: Array[String] = _rows(30)
	rows[20] = rows[20].substr(0, 30) + "b" + rows[20].substr(31)
	var sim: Simulation = Simulation.new(map_from_rows(rows), 5)
	var goal_a: Vector2i = Vector2i(50, 30)
	var goal_b: Vector2i = Vector2i(52, 31)
	var pa: Array[Vector2i] = sim._search(Vector2i(5, 10), goal_a, false)
	var pb: Array[Vector2i] = sim._search(Vector2i(8, 12), goal_b, false)
	check_eq(sim._shared_paths.size(), 1, "the second search reused the first")
	for p: Array[Vector2i] in [pa, pb]:
		var crossed: bool = false
		for k: int in p.size():
			check(Movement.passable(sim.map, p[k], false), "only passable cells: %s" % p[k])
			if k > 0:
				check(_chebyshev(p[k - 1], p[k]) == 1, "steps between neighbours: %s %s" % [p[k - 1], p[k]])
			crossed = crossed or p[k] == Vector2i(30, 20)
		check(crossed, "crosses at the bridge")
	check_eq(pa.back(), goal_a, "first ends at its goal")
	check_eq(pb.back(), goal_b, "second ends at its own goal")
	check_eq(_chebyshev(Vector2i(8, 12), pb[0]), 1, "second starts next to its own cell")


static func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))
