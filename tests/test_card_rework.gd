extends TestCase
## Card rework (docs/core_redesign.md section 7): the three deploy orders
## and what a side brings for them, and the skill cards that go round the hand.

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
const LINEUP: Array[StringName] = [&"helan_ce", &"casimir_lerot", &"murtagh_hard", &"yan_huaijin"]
## Group numbers.
const HELAN: int = 0
const QI: int = 2
const SU: int = 4


func _sim(army: bool = true) -> Simulation:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 40
	map.config.hand_size = 4
	map.config.supply_cap = 30
	var sim: Simulation = Simulation.new(map, 3)
	sim.setup_side(P, DeckStore.starter(8))
	sim.setup_side(E, DeckStore.ai_deck(8))
	if army:
		check_eq(sim.setup_army(P, LINEUP), Army.Setup.OK, "line-up accepted")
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

func test_pool_holds_skill_cards_only() -> void:
	var pool: Array[StringName] = Card.pool()
	for id: StringName in [&"forced_march", &"fire_suppression", &"field_mend", &"smoke", &"artillery",
			&"line_barrage", &"emergency_withdraw", &"airborne_reinforce"]:
		check(pool.has(id), "pool has %s" % id)
	for id: StringName in Card.deploy_ids() + ([&"infantry", &"tank"] as Array[StringName]):
		check(not pool.has(id), "%s is not dealt" % id)
	check_eq(Card.kind(&"deploy_heavy"), Card.Kind.DEPLOY, "deploy order kind")
	check_eq(Card.kind(&"forced_march"), Card.Kind.BUFF, "buff kind")
	check_eq(Card.kind(&"artillery"), Card.Kind.SUPPORT, "support kind")
	check_eq([Card.cost(&"deploy_light"), Card.cost(&"deploy_medium"), Card.cost(&"deploy_heavy")], [2, 4, 7], "light / medium / heavy costs")


func test_every_card_can_be_paid_for_on_every_map() -> void:
	for id: StringName in Card.pool() + Card.deploy_ids():
		check(Card.cost(id) >= 1 and Card.cost(id) <= 15, "%s costs %d, within the supply cap" % [id, Card.cost(id)])
		check(Card.display_name(id) != "" and Card.text(id) != "", "%s has a name and text" % id)


func test_deck_takes_each_skill_card_once_and_no_deploy_order() -> void:
	for size: int in [8, 10, 12]:
		check_eq(Card.validate_deck(DeckStore.starter(size), size), "", "starter deck legal for %d" % size)
		check_eq(Card.validate_deck(DeckStore.ai_deck(size), size), "", "AI deck legal for %d" % size)
	var deck: Array[StringName] = DeckStore.starter(8)
	deck[0] = &"deploy_light"
	check(Card.validate_deck(deck, 8) != "", "no deploy order")
	deck[0] = deck[1]
	check(Card.validate_deck(deck, 8).ends_with("重複"), "no card twice")


# --- What a side brings ---------------------------------------------------------

func test_every_class_has_enough_types_to_pick_from() -> void:
	for order: StringName in Card.deploy_ids():
		check(DeployOrder.class_types(order).size() >= DeployOrder.PICKS, "%s has %d types" % [order, DeployOrder.class_types(order).size()])
	check_eq(DeployOrder.validate_roster(DeployOrder.default_roster()), "", "the default is legal")
	check_eq(DeployOrder.default_roster().values().map(func(v: Array) -> int: return v.size()), [4, 4, 4], "four each")


func test_roster_needs_four_different_types_of_the_class() -> void:
	var r: Dictionary[StringName, Array] = DeployOrder.default_roster()
	r[&"deploy_light"].pop_back()
	check_eq(DeployOrder.validate_roster(r), "輕型部署令要帶 4 種兵種，目前 3 種", "one short")
	r[&"deploy_light"].append(r[&"deploy_light"][0])
	check(DeployOrder.validate_roster(r).contains("重複"), "the same one twice")
	r[&"deploy_light"][3] = &"tank"
	check(DeployOrder.validate_roster(r).contains("不能帶"), "a tank is not light")
	r[&"deploy_light"][3] = &"nobody"
	check(DeployOrder.validate_roster(r) != "", "unknown type")
	var mended: Dictionary[StringName, Array] = DeployOrder.mended_roster(r)
	check_eq(DeployOrder.validate_roster(mended), "", "mended")
	check_eq(mended[&"deploy_light"].slice(0, 3), r[&"deploy_light"].slice(0, 3), "what was legal stays")


func test_only_brought_types_can_be_fielded() -> void:
	var sim: Simulation = _sim()
	var r: Dictionary[StringName, Array] = DeployOrder.default_roster()
	r[&"deploy_light"] = [&"infantry", &"apc", &"sf_recon", &"bazooka"] as Array[StringName]
	check_eq(DeployOrder.validate_roster(r), "", "legal")
	sim.sides[P].roster = r
	sim.sides[P].supply = 20.0
	var c: Vector2i = Vector2i(1, 1)
	var none: Vector2i = Vector2i(-1, -1)
	check_eq(sim.can_deploy(P, -1, &"deploy_light", c, none, &"infantry", QI), Simulation.Deploy.OK, "brought")
	check_eq(sim.can_deploy(P, -1, &"deploy_light", c, none, &"sniper", Army.IDLE), Simulation.Deploy.BAD_UNIT, "left at home")
	var idle: Array[StringName] = DeployOrder.choices(&"deploy_light", sim.armies[P], Army.IDLE, r)
	check_eq(idle.size(), DeployOrder.PICKS, "the idle slot takes all four")
	var idle_heavy: Array[StringName] = DeployOrder.choices(&"deploy_heavy", sim.armies[P], Army.IDLE, r)
	var heavy: Array[StringName] = DeployOrder.choices(&"deploy_heavy", sim.armies[P], HELAN, r)
	check_eq(heavy, idle_heavy, "a group takes the same as the idle slot")
	check_eq(BattleSetup.check(sim, P, &"sniper", Army.IDLE, c), BattleSetup.Result.BAD_UNIT, "nor set up before the battle")
	check_eq(BattleSetup.check(sim, P, &"infantry", Army.IDLE, c), BattleSetup.Result.OK, "a brought one is")


func test_deploy_orders_are_always_at_hand() -> void:
	var sim: Simulation = _sim()
	var s: SideState = sim.sides[P]
	s.supply = 20.0
	var hand: Array[StringName] = s.hand.duplicate()
	for i: int in 2:
		sim.issue(SimCommand.deploy_order(P, -1, &"deploy_light", Vector2i(1, 1), &"infantry", HELAN))
		sim.step()
		check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "time %d, at once" % (i + 1))
	check_eq(s.hand, hand, "the hand is untouched")
	check(s.cooldowns.is_empty(), "nothing cools down")


# --- Deploy orders ------------------------------------------------------------

func test_unit_types_fall_into_light_medium_heavy() -> void:
	check_eq(DeployOrder.order_for(&"conscripts"), &"deploy_light", "conscripts light")
	check_eq(DeployOrder.order_for(&"apc"), &"deploy_light", "APC light")
	check_eq(DeployOrder.order_for(&"light_tank"), &"deploy_medium", "light tank medium")
	check_eq(DeployOrder.order_for(&"ifv"), &"deploy_medium", "IFV medium")
	check_eq(DeployOrder.order_for(&"tank"), &"deploy_heavy", "tank heavy")
	check_eq(DeployOrder.order_for(&"attack_heli"), &"", "air units wait")


func test_any_type_may_join_any_group() -> void:
	var sim: Simulation = _sim()
	var a: Army = sim.armies[P]
	for order: StringName in Card.deploy_ids():
		for g: int in [HELAN, QI, SU, Army.IDLE]:
			check_eq(DeployOrder.choices(order, a, g), DeployOrder.class_types(order), "%s for group %d" % [order, g])
	check(DeployOrder.choices(&"deploy_light", a, 9).is_empty(), "no such group")
	_hand(sim, &"smoke")
	sim.issue(SimCommand.deploy_order(P, -1, &"deploy_heavy", Vector2i(1, 1), &"mrl", QI))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "rocket launchers in any group")


func test_deploy_order_fields_the_unit_into_the_group() -> void:
	var sim: Simulation = _sim()
	var s: SideState = _hand(sim, &"deploy_heavy", 10.0)
	check_eq(sim.can_deploy(P, 0, &"deploy_heavy", Vector2i(1, 1)), Simulation.Deploy.OK, "no type yet: supply and place only")
	sim.issue(SimCommand.deploy_order(P, 0, &"deploy_heavy", Vector2i(1, 1), &"tank", HELAN))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "played")
	check(absf(s.supply - (10.0 - 7.0)) < 0.1, "paid the heavy order's 7")
	finish_training(sim)
	var tanks: Array[CombatVehicle] = sim.vehicles_of(P)
	check_eq(tanks.size(), UnitType.of(&"tank").figures, "a section of tanks is on the field")
	if tanks.is_empty():
		return
	for u: CombatVehicle in tanks:
		check_eq(sim.armies[P].group(u.id), HELAN, "in the first group")
		check_eq(u.type.id, &"tank", "worth a tank card")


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
	check_eq(sim.can_deploy(P, 0, &"deploy_heavy", c, Vector2i(-1, -1), &"mrl", HELAN), Simulation.Deploy.OK, "an MRL in a group")
	check_eq(sim.can_deploy(P, 0, &"deploy_heavy", Vector2i(15, 5), Vector2i(-1, -1), &"tank", HELAN), Simulation.Deploy.BAD_PLACE, "not near the HQ")
	check_eq(sim.can_deploy(P, 0, &"deploy_heavy", c, Vector2i(-1, -1), &"tank", 9), Simulation.Deploy.BAD_UNIT, "no such group")
	sim.issue(SimCommand.deploy(P, 0, &"deploy_heavy", c))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.BAD_UNIT, "playing it needs a unit type")
	_hand(sim, &"deploy_light", 1.0)
	check_eq(sim.can_deploy(P, 0, &"deploy_light", c, Vector2i(-1, -1), &"infantry", QI), Simulation.Deploy.NO_SUPPLY, "costs 2")
	_hand(sim, &"deploy_light", 2.0)
	check_eq(sim.can_deploy(P, 0, &"deploy_light", c, Vector2i(-1, -1), &"infantry", HELAN), Simulation.Deploy.OK, "2 is enough")
	sim.map.config.weight_cap = 2
	check_eq(sim.can_deploy(P, 0, &"deploy_light", c, Vector2i(-1, -1), &"infantry", Army.IDLE), Simulation.Deploy.OVER_WEIGHT, "map cap")


func test_red_tape_adds_to_every_deploy_order() -> void:
	var sim: Simulation = _sim(false)
	sim.setup_army(P, [&"helan_ce", &"casimir_lerot", &"qi_yunshu", &"yan_huaijin"])
	var s: SideState = _hand(sim, &"deploy_light", 10.0)
	sim.issue(SimCommand.deploy_order(P, 0, &"deploy_light", Vector2i(1, 1), &"infantry", Army.IDLE))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "played")
	check(absf(s.supply - 7.0) < 0.1, "paid 2 + 1")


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
	check_eq(u.boost_ticks, 0, "not at once")
	land_cards(sim)
	check(u.boost_ticks > 0, "speed boost on")
	check_eq(far.boost_ticks, 0, "300 m away: none")
	_run(sim, _sec(Support.MARCH_SEC) + 2)
	check_eq(u.boost_ticks, 0, "boost over")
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
			land_cards(sim)
		sim.issue(SimCommand.move(P, PackedInt32Array([u.id]), Vector2i(25, 5)))
		var start: Vector2i = u.pos
		_run(sim, _sec(4.0))
		dist.append(Vector2(u.pos - start).length())
	check(dist[1] > dist[0] * 1.5, "marching covers about 70%% more ground (%.0f vs %.0f)" % [dist[1], dist[0]])


func test_fire_suppression_fires_faster() -> void:
	var shots: Array[int] = []
	for rapid: bool in [false, true]:
		var sim: Simulation = _sim(false)
		_hand(sim, &"fire_suppression")
		var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(10, 5))
		var t: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(13, 5))
		t.hp = 1000000.0
		t.org = 1000000.0
		t.stance = SimUnit.Stance.HOLD_FIRE
		if rapid:
			sim.issue(SimCommand.deploy(P, 0, &"fire_suppression", Vector2i(10, 5)))
			sim.step()
			land_cards(sim)
		var n: int = 0
		for i: int in _sec(Support.RAPID_FIRE_SEC - 1.0):
			sim.step()
			for sh: Simulation.Shot in sim.shots:
				if sh.side == P:
					n += 1
		shots.append(n)
	check(float(shots[1]) >= float(shots[0]) * 1.15, "more shots with 火力壓制 (%d vs %d)" % [shots[1], shots[0]])


func test_field_mend_restores_its_share() -> void:
	var sim: Simulation = _sim(false)
	var s: SideState = _hand(sim, &"field_mend")
	var u: SimUnit = sim.spawn(UnitType.of(&"tank"), P, Vector2i(10, 5))
	var full: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(11, 5))
	u.hp = u.type.max_hp * 0.5
	sim.issue(SimCommand.deploy(P, 0, &"field_mend", Vector2i(10, 5)))
	sim.step()
	land_cards(sim)
	check(absf(u.hp - u.type.max_hp * (0.5 + Support.MEND_SHARE)) < 1.0, "half strength + 35%")
	check_eq(full.hp, full.type.max_hp, "a full squad stays full")
	check(s.deck.has(&"field_mend") or s.hand.has(&"field_mend"), "card back")


# --- Skill cards --------------------------------------------------------------

func test_line_barrage_hits_along_its_line() -> void:
	var sim: Simulation = _sim(false)
	var s: SideState = _hand(sim, &"line_barrage")
	var spotter: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(1, 1))
	var on_line: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(12, 5))
	var off_line: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(14, 5))
	for u: SimUnit in [spotter, on_line, off_line]:
		u.stance = SimUnit.Stance.HOLD_FIRE
	sim.step()
	check_eq(sim.can_deploy(P, 0, &"line_barrage", Vector2i(29, 9)), Simulation.Deploy.BAD_PLACE, "not where it cannot see")
	sim.issue(SimCommand.deploy(P, 0, &"line_barrage", Vector2i(12, 5)))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "fired")
	check(absf(s.supply - (20.0 - Card.cost(&"line_barrage"))) < 0.1, "paid")
	_run(sim, _sec(Card.wait_sec(&"line_barrage")) + 1)
	check(on_line.hp < on_line.type.max_hp or not on_line.is_alive(), "the line hits the squad on it")
	check_eq(off_line.hp, off_line.type.max_hp, "and misses the one off it")
	check(s.deck.has(&"line_barrage") or s.hand.has(&"line_barrage"), "the card goes round again")


func test_emergency_withdraw_pulls_the_group_back_into_supply() -> void:
	var sim: Simulation = _sim()
	var a: Army = sim.armies[P]
	_hand(sim, &"emergency_withdraw")
	var out: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(20, 5))
	var other: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(21, 5))
	check_eq(sim.can_deploy(P, 0, &"emergency_withdraw", Vector2i(20, 5)), Simulation.Deploy.BAD_PLACE, "nobody there is in a group")
	sim.issue(SimCommand.assign(P, PackedInt32Array([out.id]), HELAN))
	sim.step()
	sim.issue(SimCommand.group_order(P, HELAN, GroupOrder.Kind.ATTACK, Vector2i(28, 8)))
	sim.issue(SimCommand.move(P, PackedInt32Array([out.id]), Vector2i(25, 8)))
	sim.step()
	check(a.is_manual(out.id), "taken over")
	sim.issue(SimCommand.deploy(P, 0, &"emergency_withdraw", Vector2i(21, 5)))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "played")
	land_cards(sim)
	sim.step()
	check_eq(a.orders[HELAN].kind, GroupOrder.Kind.STANDBY, "group on standby")
	check(not a.is_manual(out.id), "handed back to its group")
	check(out.boost_ticks > 0, "running faster")
	check_eq(other.boost_ticks, 0, "only the group")
	if not sim.unit_supplied(out):
		check(out.destination().x < 10, "heading home for supply")


func test_airborne_reinforce_drops_idle_squads() -> void:
	var sim: Simulation = _sim()
	var s: SideState = _hand(sim, &"airborne_reinforce")
	sim.spawn(UnitType.infantry(), P, Vector2i(1, 1))
	sim.step()
	var before: int = sim.squads_of(P).size()
	check_eq(sim.can_deploy(P, 0, &"airborne_reinforce", Vector2i(29, 9)), Simulation.Deploy.BAD_PLACE, "not in the dark")
	sim.issue(SimCommand.deploy(P, 0, &"airborne_reinforce", Vector2i(9, 5)))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "played")
	check(absf(s.supply - (20.0 - Card.cost(&"airborne_reinforce"))) < 0.1, "paid")
	check_eq(sim.squads_of(P).size(), before, "still in the air")
	check_eq(sim.committed_weight(P), sim.field_weight(P) + SkillPlay.airborne_weight(), "but their weight counts")
	land_cards(sim)
	check_eq(sim.committed_weight(P), sim.field_weight(P), "counted once when down")
	check_eq(sim.squads_of(P).size(), before + SkillPlay.AIRBORNE_SQUADS, "the squads are there")
	var u: Squad = sim.squads_of(P)[sim.squads_of(P).size() - 1]
	check_eq(u.type.id, &"infantry", "infantry")
	check_eq(sim.armies[P].group(u.id), Army.IDLE, "idle")
	check(Vector2(sim.map.cell_of_m(u.anchor)).distance_to(Vector2(9, 5)) <= 3.0, "where it was aimed")
	sim.map.config.weight_cap = sim.field_weight(P) + SkillPlay.airborne_weight() - 1
	_hand(sim, &"airborne_reinforce")
	check_eq(sim.can_deploy(P, 0, &"airborne_reinforce", Vector2i(9, 5)), Simulation.Deploy.OVER_WEIGHT, "they would not fit")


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
