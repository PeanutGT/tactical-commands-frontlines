extends TestCase
## Card rework (docs/core_redesign.md section 7): deploy orders, the 增益卡
## and the skill cards.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROWS: Array[String] = [
	"pppp..........................",
	"pppp..........................",
	"pppp..........................",
	"..............................",
	"..............................",
	"..............................",
	"..............................",
	"..........................eeee",
	"..........................eeee",
	"..........................eeee",
]
## 賀蘭策 (armour), 岑無咎 (guerrilla, infantry, +1 weight), 祁雲舒
## (logistics, infantry, cards into his group +1), 嚴懷瑾 (recon), 蘇霽月.
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"]
const CAPS: PackedInt32Array = [12, 8, 8, 8, 4]
const HELAN: int = 0
const QI: int = 2
const SU: int = 4
const SKILLS: Array[StringName] = [&"line_barrage", &"emergency_withdraw", &"airborne_reinforce"]


func _sim(army: bool = true) -> Simulation:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 40
	map.config.hand_size = 4
	map.config.supply_cap = 30
	var sim: Simulation = Simulation.new(map, 3)
	sim.setup_side(P, DeckStore.starter(8), SKILLS)
	sim.setup_side(E, DeckStore.ai_deck(8), SKILLS)
	if army:
		check_eq(sim.setup_army(P, LINEUP, CAPS), Army.Setup.OK, "line-up accepted")
	return sim


func _hand(sim: Simulation, card: StringName, supply: float = 20.0) -> SideState:
	var s: SideState = sim.sides[P]
	s.hand = [card, SideState.EMPTY] as Array[StringName]
	s.deck = []
	s.supply = supply
	return s


func _run(sim: Simulation, ticks: int) -> void:
	for i: int in ticks:
		sim.step()


func _sec(s: float) -> int:
	return roundi(s * Simulation.TICK_RATE)


# --- Deck ---------------------------------------------------------------------

func test_pool_holds_deploy_orders_and_buffs_but_no_unit_cards() -> void:
	var pool: Array[StringName] = Card.pool()
	for id: StringName in [&"deploy_light", &"deploy_medium", &"deploy_heavy", &"forced_march", &"fire_suppression", &"field_mend", &"smoke"]:
		check(pool.has(id), "pool has %s" % id)
	check(not pool.has(&"infantry") and not pool.has(&"tank"), "unit cards are no longer dealt")
	check_eq(Card.kind(&"deploy_heavy"), Card.Kind.DEPLOY, "deploy order kind")
	check_eq(Card.kind(&"forced_march"), Card.Kind.BUFF, "buff kind")
	check_eq(Card.kind(&"artillery"), Card.Kind.SUPPORT, "support kind")
	check_eq(Card.display_name(&"smoke"), "煙幕掩護", "smoke is the 煙幕掩護 buff")
	check_eq([Card.cost(&"deploy_light"), Card.cost(&"deploy_medium"), Card.cost(&"deploy_heavy")], [2, 4, 7], "light / medium / heavy costs")
	for id: StringName in [&"forced_march", &"fire_suppression", &"field_mend", &"smoke"]:
		check(Card.cost(id) >= 2 and Card.cost(id) <= 3, "%s costs 2-3" % id)


func test_deck_takes_three_copies_of_a_deploy_order() -> void:
	var deck: Array[StringName] = [&"deploy_light", &"deploy_light", &"deploy_light", &"deploy_medium", &"deploy_heavy",
		&"forced_march", &"field_mend", &"smoke"]
	check_eq(Card.validate_deck(deck, 8), "", "three light orders are fine")
	deck[3] = &"deploy_light"
	check(Card.validate_deck(deck, 8) != "", "a fourth is not")
	var twice: Array[StringName] = [&"deploy_light", &"deploy_medium", &"deploy_heavy", &"forced_march", &"forced_march",
		&"field_mend", &"smoke", &"artillery"]
	check(Card.validate_deck(twice, 8) != "", "a buff only once")
	for size: int in [8, 10, 12]:
		check_eq(Card.validate_deck(DeckStore.starter(size), size), "", "starter deck legal for %d" % size)
		check_eq(Card.validate_deck(DeckStore.ai_deck(size), size), "", "AI deck legal for %d" % size)
	check_eq(DeckStore.starter(8).count(&"deploy_light"), 2, "starter has two light orders")


func test_loadout_adds_and_removes_copies() -> void:
	var l: Loadout = Loadout.new()
	for i: int in 3:
		check(l.add_card(&"deploy_light", 8), "copy %d goes in" % (i + 1))
	check(not l.add_card(&"deploy_light", 8), "no fourth copy")
	check(l.add_card(&"smoke", 8), "a buff goes in")
	check(not l.add_card(&"smoke", 8), "but once")
	check(l.remove_card(&"deploy_light"), "one copy comes out")
	check_eq(l.deck.count(&"deploy_light"), 2, "two left")
	check(not l.remove_card(&"tank"), "nothing to take out")
	check(l.toggle_card(&"deploy_light", 8), "toggle takes every copy out")
	check(not l.deck.has(&"deploy_light"), "none left")


# --- Deploy orders ------------------------------------------------------------

func test_unit_types_fall_into_light_medium_heavy() -> void:
	check_eq(DeployOrder.order_for(&"conscripts"), &"deploy_light", "conscripts light")
	check_eq(DeployOrder.order_for(&"apc"), &"deploy_light", "APC light")
	check_eq(DeployOrder.order_for(&"light_tank"), &"deploy_medium", "light tank medium")
	check_eq(DeployOrder.order_for(&"ifv"), &"deploy_medium", "IFV medium")
	check_eq(DeployOrder.order_for(&"tank"), &"deploy_heavy", "tank heavy")
	check_eq(DeployOrder.order_for(&"attack_heli"), &"", "air units wait")


func test_choices_come_from_the_groups_establishment() -> void:
	var sim: Simulation = _sim()
	var a: Army = sim.armies[P]
	var heavy: Array[StringName] = DeployOrder.choices(&"deploy_heavy", a, HELAN)
	check(heavy.has(&"tank") and heavy.has(&"heavy_tank"), "armour general fields heavy tanks")
	check(not heavy.has(&"mrl"), "but no rocket launchers")
	check(DeployOrder.choices(&"deploy_heavy", a, QI).is_empty(), "the logistics general has nothing heavy")
	check(DeployOrder.choices(&"deploy_light", a, QI).has(&"infantry"), "but infantry")
	var idle: Array[StringName] = DeployOrder.choices(&"deploy_heavy", a, Army.IDLE)
	check(idle.has(&"tank") and idle.has(&"mrl"), "idle: any general's establishment (嚴懷瑾 brings the MRL)")
	check(DeployOrder.choices(&"deploy_light", null, Army.IDLE).has(&"sniper"), "no army: every type of the class")


func test_deploy_order_fields_the_unit_into_the_group() -> void:
	var sim: Simulation = _sim()
	var s: SideState = _hand(sim, &"deploy_heavy", 10.0)
	check_eq(sim.can_deploy(P, 0, &"deploy_heavy", Vector2i(1, 1)), Simulation.Deploy.OK, "no type yet: supply and place only")
	sim.issue(SimCommand.deploy_order(P, 0, &"deploy_heavy", Vector2i(1, 1), &"tank", HELAN))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "played")
	check(absf(s.supply - (10.0 - 7.0)) < 0.1, "paid the heavy order's 7")
	check_eq(s.hand[0], SideState.EMPTY, "card left the hand")
	check_eq(s.cooldowns.size(), 1, "the order cools down")
	finish_training(sim)
	var tanks: Array[CombatVehicle] = sim.vehicles_of(P)
	check_eq(tanks.size(), UnitType.of(&"tank").figures, "a section of tanks is on the field")
	if tanks.is_empty():
		return
	for u: CombatVehicle in tanks:
		check_eq(sim.armies[P].group(u.id), HELAN, "in 賀蘭策's group")
		check_eq(u.type.id, &"tank", "worth a tank card")
	_run(sim, _sec(Card.cooldown_sec(&"deploy_heavy")) + 1)
	check(s.hand.has(&"deploy_heavy") or s.deck.has(&"deploy_heavy"), "and comes back")


func test_deploy_order_with_no_group_goes_idle() -> void:
	var sim: Simulation = _sim()
	_hand(sim, &"deploy_light")
	sim.issue(SimCommand.deploy_order(P, 0, &"deploy_light", Vector2i(1, 1), &"sniper", Army.IDLE))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "嚴懷瑾 brings snipers")
	finish_training(sim)
	check_eq(sim.squads_of(P).size(), 1, "a squad came in")
	if sim.squads_of(P).is_empty():
		return
	var u: Squad = sim.squads_of(P)[0]
	check_eq(u.type.id, &"sniper", "a sniper")
	check_eq(sim.armies[P].group(u.id), Army.IDLE, "idle")


func test_deploy_order_refusals() -> void:
	var sim: Simulation = _sim()
	_hand(sim, &"deploy_heavy")
	var c: Vector2i = Vector2i(1, 1)
	check_eq(sim.can_deploy(P, 0, &"deploy_heavy", c, Vector2i(-1, -1), &"infantry", HELAN), Simulation.Deploy.BAD_UNIT, "infantry is not heavy")
	check_eq(sim.can_deploy(P, 0, &"deploy_heavy", c, Vector2i(-1, -1), &"mrl", HELAN), Simulation.Deploy.BAD_UNIT, "MRL not in 賀蘭策's establishment")
	check_eq(sim.can_deploy(P, 0, &"deploy_heavy", c, Vector2i(-1, -1), &"tank", SU), Simulation.Deploy.GROUP_FULL, "蘇霽月's cap 4 cannot take a tank (8)")
	check_eq(sim.can_deploy(P, 0, &"deploy_heavy", Vector2i(15, 5), Vector2i(-1, -1), &"tank", HELAN), Simulation.Deploy.BAD_PLACE, "not near the HQ")
	check_eq(sim.can_deploy(P, 0, &"deploy_heavy", c, Vector2i(-1, -1), &"tank", 9), Simulation.Deploy.BAD_UNIT, "no such group")
	sim.issue(SimCommand.deploy(P, 0, &"deploy_heavy", c))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.BAD_UNIT, "playing it needs a unit type")
	_hand(sim, &"deploy_light", 2.0)
	check_eq(sim.can_deploy(P, 0, &"deploy_light", c, Vector2i(-1, -1), &"infantry", QI), Simulation.Deploy.NO_SUPPLY, "祁雲舒's red tape: 2 + 1")
	check_eq(sim.can_deploy(P, 0, &"deploy_light", c, Vector2i(-1, -1), &"infantry", HELAN), Simulation.Deploy.OK, "2 is enough elsewhere")
	sim.map.config.weight_cap = 2
	check_eq(sim.can_deploy(P, 0, &"deploy_light", c, Vector2i(-1, -1), &"infantry", Army.IDLE), Simulation.Deploy.OVER_WEIGHT, "map cap")


func test_red_tape_adds_to_the_order_played_into_his_group() -> void:
	var sim: Simulation = _sim()
	var s: SideState = _hand(sim, &"deploy_light", 10.0)
	sim.issue(SimCommand.deploy_order(P, 0, &"deploy_light", Vector2i(1, 1), &"infantry", QI))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "played")
	check(absf(s.supply - 7.0) < 0.1, "paid 3")


# --- 增益卡 --------------------------------------------------------------------

func test_buffs_need_own_units_nearby() -> void:
	var sim: Simulation = _sim(false)
	_hand(sim, &"forced_march")
	check_eq(sim.can_deploy(P, 0, &"forced_march", Vector2i(10, 5)), Simulation.Deploy.BAD_PLACE, "nobody there")
	sim.spawn(UnitType.infantry(), P, Vector2i(12, 5))
	check_eq(sim.can_deploy(P, 0, &"forced_march", Vector2i(10, 5)), Simulation.Deploy.OK, "a squad 40 m away")
	sim.spawn(UnitType.infantry(), E, Vector2i(27, 8))
	check_eq(sim.can_deploy(P, 0, &"forced_march", Vector2i(27, 8)), Simulation.Deploy.BAD_PLACE, "enemies do not count")


func test_forced_march_speeds_up_then_tires() -> void:
	var sim: Simulation = _sim(false)
	var s: SideState = _hand(sim, &"forced_march")
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(10, 5))
	var far: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(25, 2))
	sim.issue(SimCommand.deploy(P, 0, &"forced_march", Vector2i(10, 5)))
	sim.step()
	check(u.boost_ticks > 0, "speed boost on")
	check_eq(far.boost_ticks, 0, "300 m away: none")
	_run(sim, _sec(Support.MARCH_SEC) + 2)
	check_eq(u.boost_ticks, 0, "boost over after 10 s")
	check(s.deck.has(&"forced_march") or s.hand.has(&"forced_march"), "card back once the march is over")
	u.org = 10.0
	u.last_hit_tick = -10000
	_run(sim, _sec(2.0))
	check(absf(u.org - 10.0) < 0.001, "no organization back while tired")
	_run(sim, _sec(Support.MARCH_TIRED_SEC))
	check(u.org > 10.0, "then it recovers")


func test_forced_march_makes_units_faster() -> void:
	var dist: Array[float] = []
	for marched: bool in [false, true]:
		var sim: Simulation = _sim(false)
		_hand(sim, &"forced_march")
		var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 5))
		if marched:
			sim.issue(SimCommand.deploy(P, 0, &"forced_march", Vector2i(5, 5)))
			sim.step()
		sim.issue(SimCommand.move(P, PackedInt32Array([u.id]), Vector2i(25, 5)))
		var start: Vector2i = u.pos
		_run(sim, _sec(4.0))
		dist.append(Vector2(u.pos - start).length())
	check(dist[1] > dist[0] * 1.3, "marching covers about 40%% more ground (%.0f vs %.0f)" % [dist[1], dist[0]])


func test_fire_suppression_fires_faster() -> void:
	var shots: Array[int] = []
	for rapid: bool in [false, true]:
		var sim: Simulation = _sim(false)
		_hand(sim, &"fire_suppression")
		var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(10, 5))
		var t: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(13, 5))
		t.hp = 1000000.0
		t.org = 1000000.0
		if rapid:
			sim.issue(SimCommand.deploy(P, 0, &"fire_suppression", Vector2i(10, 5)))
		var n: int = 0
		for i: int in _sec(Support.RAPID_FIRE_SEC - 1.0):
			sim.step()
			for sh: Simulation.Shot in sim.shots:
				if sh.side == P:
					n += 1
		shots.append(n)
	check(float(shots[1]) >= float(shots[0]) * 1.15, "more shots with 火力壓制 (%d vs %d)" % [shots[1], shots[0]])


func test_field_mend_restores_fifteen_percent() -> void:
	var sim: Simulation = _sim(false)
	var s: SideState = _hand(sim, &"field_mend")
	var u: SimUnit = sim.spawn(UnitType.of(&"tank"), P, Vector2i(10, 5))
	var full: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(11, 5))
	u.hp = u.type.max_hp * 0.5
	sim.issue(SimCommand.deploy(P, 0, &"field_mend", Vector2i(10, 5)))
	sim.step()
	check(absf(u.hp - u.type.max_hp * 0.65) < 1.0, "half strength + 15%")
	check_eq(full.hp, full.type.max_hp, "a full squad stays full")
	check(s.deck.has(&"field_mend") or s.hand.has(&"field_mend"), "card straight back")


# --- Skill cards --------------------------------------------------------------

func test_skill_cards_not_ready_cannot_be_made_active() -> void:
	check_eq(SkillCard.ready_ids().size(), 3, "three skill cards ready")
	check_eq(Loadout.default_skills(), SKILLS, "the defaults are the ready ones")
	check(not SkillCard.is_ready(&"blockade"), "封鎖 not ready")
	var sim: Simulation = _sim()
	sim.setup_side(P, DeckStore.starter(8), [&"blockade", &"line_barrage", &"emergency_withdraw"] as Array[StringName])
	sim.issue(SimCommand.pick_skill(P, 0))
	sim.step()
	check_eq(sim.last_skill[P], SkillPlay.Use.NOT_READY, "picked on the 編成 screen, but cannot be made active")
	check_eq(sim.sides[P].active_skill, -1, "nothing active")


func test_first_pick_is_at_once_then_switching_takes_fifteen_seconds() -> void:
	var sim: Simulation = _sim()
	var s: SideState = sim.sides[P]
	s.supply = 30.0
	check_eq(SkillPlay.can_use(sim, P, Vector2i(1, 1), HELAN), SkillPlay.Use.NO_SKILL, "nothing picked")
	sim.issue(SimCommand.pick_skill(P, 1))
	sim.step()
	check_eq(s.active_skill, 1, "緊急撤退 active")
	check_eq(SkillPlay.can_use(sim, P, Vector2i(1, 1), HELAN), SkillPlay.Use.OK, "and ready at once")
	sim.issue(SimCommand.pick_skill(P, 0))
	sim.step()
	check_eq(s.active_skill, 0, "switched to 線狀砲擊")
	check_eq(SkillPlay.can_use(sim, P, Vector2i(1, 1), HELAN), SkillPlay.Use.SWITCHING, "still switching")
	sim.issue(SimCommand.pick_skill(P, 2))
	sim.step()
	check_eq(sim.last_skill[P], SkillPlay.Use.SWITCHING, "no second switch meanwhile")
	check_eq(s.active_skill, 0, "still 線狀砲擊")
	_run(sim, _sec(SkillCard.SWITCH_SEC))
	check(s.skill_switch == 0, "switch done after 15 s")
	sim.issue(SimCommand.pick_skill(P, 9))
	sim.step()
	check_eq(sim.last_skill[P], SkillPlay.Use.NO_SKILL, "no slot 10")


func test_using_a_skill_costs_supply_and_starts_its_cooldown() -> void:
	var sim: Simulation = _sim()
	var s: SideState = sim.sides[P]
	sim.spawn(UnitType.infantry(), P, Vector2i(1, 1))
	sim.issue(SimCommand.pick_skill(P, 1))
	sim.step()
	s.supply = 3.0
	sim.issue(SimCommand.use_skill(P, Vector2i(-1, -1), HELAN))
	sim.step()
	check_eq(sim.last_skill[P], SkillPlay.Use.NO_SUPPLY, "緊急撤退 costs 4")
	s.supply = 10.0
	sim.issue(SimCommand.use_skill(P, Vector2i(-1, -1), Army.IDLE))
	sim.step()
	check_eq(sim.last_skill[P], SkillPlay.Use.BAD_TARGET, "needs a group")
	sim.issue(SimCommand.use_skill(P, Vector2i(-1, -1), HELAN))
	sim.step()
	check_eq(sim.last_skill[P], SkillPlay.Use.OK, "fired")
	check(absf(s.supply - 6.0) < 0.1, "paid 4")
	sim.issue(SimCommand.use_skill(P, Vector2i(-1, -1), HELAN))
	sim.step()
	check_eq(sim.last_skill[P], SkillPlay.Use.COOLING, "cooling down")
	_run(sim, _sec(SkillCard.cooldown_sec(&"emergency_withdraw")))
	check_eq(SkillPlay.can_use(sim, P, Vector2i(-1, -1), HELAN), SkillPlay.Use.OK, "ready again")


func test_line_barrage_hits_along_its_line_and_keeps_out_of_the_deck() -> void:
	var sim: Simulation = _sim(false)
	var s: SideState = sim.sides[P]
	s.supply = 20.0
	var spotter: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(1, 1))
	var on_line: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(12, 5))
	var off_line: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(14, 5))
	for u: SimUnit in [spotter, on_line, off_line]:
		u.stance = SimUnit.Stance.HOLD_FIRE
	sim.step()
	sim.issue(SimCommand.pick_skill(P, 0))
	sim.step()
	check_eq(SkillPlay.can_use(sim, P, Vector2i(29, 9), -1), SkillPlay.Use.BAD_TARGET, "not where it cannot see")
	sim.issue(SimCommand.use_skill(P, Vector2i(12, 5)))
	sim.step()
	check_eq(sim.last_skill[P], SkillPlay.Use.OK, "fired")
	var deck: int = s.deck.size() + s.hand.count(SideState.EMPTY)
	_run(sim, _sec(SkillPlay.LINE_DELAY_SEC) + 1)
	check(on_line.hp < on_line.type.max_hp or not on_line.is_alive(), "the line hits the squad on it")
	check_eq(off_line.hp, off_line.type.max_hp, "and misses the one off it")
	check_eq(s.deck.size() + s.hand.count(SideState.EMPTY), deck, "no card goes to the deck")
	check(not s.deck.has(&"line_barrage") and not s.hand.has(&"line_barrage"), "skill cards stay out of the deck")


func test_emergency_withdraw_pulls_the_group_back_into_supply() -> void:
	var sim: Simulation = _sim()
	var a: Army = sim.armies[P]
	sim.sides[P].supply = 20.0
	var out: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(20, 5))
	var other: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(21, 5))
	sim.issue(SimCommand.assign(P, PackedInt32Array([out.id]), HELAN))
	sim.step()
	sim.issue(SimCommand.group_order(P, HELAN, GroupOrder.Kind.ATTACK, Vector2i(28, 8)))
	sim.issue(SimCommand.move(P, PackedInt32Array([out.id]), Vector2i(25, 8)))
	sim.step()
	check(a.is_manual(out.id), "taken over")
	sim.issue(SimCommand.pick_skill(P, 1))
	sim.issue(SimCommand.use_skill(P, Vector2i(-1, -1), HELAN))
	sim.step()
	sim.step()
	check_eq(sim.last_skill[P], SkillPlay.Use.OK, "fired")
	check_eq(a.orders[HELAN].kind, GroupOrder.Kind.STANDBY, "group on standby")
	check(not a.is_manual(out.id), "handed back to its general")
	check(out.boost_ticks > 0, "running faster")
	check_eq(other.boost_ticks, 0, "only the group")
	if not sim.unit_supplied(out):
		check(out.destination().x < 10, "heading home for supply")


func test_airborne_reinforce_drops_two_idle_squads() -> void:
	var sim: Simulation = _sim()
	var s: SideState = sim.sides[P]
	s.supply = 20.0
	sim.spawn(UnitType.infantry(), P, Vector2i(1, 1))
	sim.step()
	sim.issue(SimCommand.pick_skill(P, 2))
	sim.step()
	var before: int = sim.squads_of(P).size()
	check_eq(SkillPlay.can_use(sim, P, Vector2i(29, 9), -1), SkillPlay.Use.BAD_TARGET, "not in the dark")
	sim.issue(SimCommand.use_skill(P, Vector2i(9, 5)))
	sim.step()
	check_eq(sim.last_skill[P], SkillPlay.Use.OK, "dropped")
	check_eq(sim.squads_of(P).size(), before + 2, "two squads")
	var u: Squad = sim.squads_of(P)[sim.squads_of(P).size() - 1]
	check_eq(u.type.id, &"infantry", "infantry")
	check_eq(sim.armies[P].group(u.id), Army.IDLE, "idle")
	check(Vector2(sim.map.cell_of_m(u.anchor)).distance_to(Vector2(9, 5)) <= 2.0, "where it was aimed")
	check(absf(s.supply - 13.0) < 0.1, "paid 7")
	sim.map.config.weight_cap = sim.field_weight(P) + 5
	s.skill_cooldowns[2] = 0
	check_eq(SkillPlay.can_use(sim, P, Vector2i(9, 5), -1), SkillPlay.Use.OVER_WEIGHT, "two squads would not fit")


func test_skill_state_is_in_the_replay_hash() -> void:
	var a: Simulation = _sim()
	var b: Simulation = _sim()
	check_eq(a.state_hash(), b.state_hash(), "same start")
	a.issue(SimCommand.pick_skill(P, 0))
	a.step()
	b.step()
	check(a.state_hash() != b.state_hash(), "picking a skill changes the hash")


# --- Dragging a card over the map ----------------------------------------------

func test_dragging_a_deploy_order_marks_cells_like_can_deploy() -> void:
	var sim: Simulation = _sim()
	var overlay: DeployOverlay = DeployOverlay.new()
	overlay.setup(sim, StylePack.new())
	for order: StringName in Card.deploy_ids():
		_hand(sim, order)
		overlay.set_card(order)
		for c: Vector2i in [Vector2i(1, 1), Vector2i(28, 8)] as Array[Vector2i]:
			check_eq(overlay.unit_cell_ok(c), sim.can_deploy(P, 0, order, c) == Simulation.Deploy.OK, "%s at %s" % [order, c])
		check(overlay.unit_cell_ok(Vector2i(1, 1)), "%s fits the own spawn zone" % order)
	overlay.set_card(&"tank")
	check(overlay.unit_cell_ok(Vector2i(1, 1)), "a unit card still works")
	overlay.free()
