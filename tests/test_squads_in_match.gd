extends TestCase
## Squads of individual soldiers in a real match (core_redesign.md section
## 10): infantry deploy orders bring in a squad in the match's SoldierWorld,
## which joins the general's group, counts against the weight cap and is
## stepped (and hashed) with the match.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROWS: Array[String] = [
	"pppp..........................",
	"pppp..........................",
	"pppp..........................",
	"..............................",
	"..............................",
	"..............................",
	"..........................eeee",
	"..........................eeee",
]
## 岑無咎 (guerrilla) carries engineers and infantry.
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"]
const CAPS: PackedInt32Array = [12, 8, 8, 8, 4]
const CEN: int = 1


func _sim() -> Simulation:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 40
	map.config.hand_size = 4
	map.config.supply_cap = 30
	var sim: Simulation = Simulation.new(map, 5)
	sim.setup_side(P, DeckStore.starter(8))
	sim.setup_side(E, DeckStore.ai_deck(8))
	check_eq(sim.setup_army(P, LINEUP, CAPS), Army.Setup.OK, "line-up accepted")
	return sim


func _deploy(sim: Simulation, unit_type: StringName, g: int, cell: Vector2i = Vector2i(1, 1)) -> void:
	var s: SideState = sim.sides[P]
	s.hand = [&"deploy_light", SideState.EMPTY] as Array[StringName]
	s.deck = []
	s.supply = 20.0
	sim.issue(SimCommand.deploy_order(P, 0, &"deploy_light", cell, unit_type, g))
	sim.step()


func test_infantry_order_brings_in_a_squad_of_soldiers() -> void:
	var sim: Simulation = _sim()
	check(sim.soldier_world == null, "no soldiers' world before a squad")
	_deploy(sim, &"infantry", CEN)
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "played")
	check(sim.soldier_world != null, "made with the first squad")
	var squads: Array[Squad] = sim.squads_of(P)
	check_eq(squads.size(), 1, "one squad")
	var sq: Squad = squads[0]
	check_eq(sq.soldiers.size(), UnitType.of(&"infantry").figures, "one soldier per figure")
	check_eq(sq.type.id, &"infantry", "from the infantry card")
	check_eq(sim.armies[P].group(sq.id), CEN, "joins the named group")
	check(sq.id >= Simulation.SQUAD_FIRST_ID, "ids clear of the card units'")
	for u: SimUnit in sim.units:
		check(u.type.id != &"infantry" or u.side != P, "no card unit for it")


func test_squads_count_against_the_weight_cap() -> void:
	var sim: Simulation = _sim()
	var before: int = sim.field_weight(P)
	_deploy(sim, &"infantry", Army.IDLE)
	check_eq(sim.field_weight(P), before + UnitType.of(&"infantry").weight, "the card's weight")
	check(sim.group_units().has(sim.squads_of(P)[0]), "a group unit of the match")


func test_which_cards_come_in_as_what() -> void:
	check(Simulation.is_squad_card(&"sniper"), "every infantry card is a squad (2B)")
	check(Simulation.is_squad_card(&"engineer"), "engineers too")
	check(Simulation.is_section_card(&"tank"), "tanks are single vehicles (1B)")
	check(Simulation.is_section_card(&"spg"), "so is artillery")
	check(not Simulation.is_section_card(&"bridge_layer"), "the bridge layer stays a card unit")
	check(not Simulation.is_section_card(&"attack_heli"), "aircraft stay card units")


func test_tank_order_brings_in_one_vehicle_per_figure() -> void:
	var sim: Simulation = _sim()
	var s: SideState = sim.sides[P]
	s.hand = [&"deploy_heavy", SideState.EMPTY] as Array[StringName]
	s.deck = []
	s.supply = 20.0
	sim.issue(SimCommand.deploy_order(P, 0, &"deploy_heavy", Vector2i(2, 1), &"tank", 0))
	sim.step()
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "played")
	var tanks: Array[CombatVehicle] = sim.vehicles_of(P)
	var t: UnitType = UnitType.of(&"tank")
	check_eq(tanks.size(), t.figures, "one vehicle per figure")
	var w: int = 0
	for v: CombatVehicle in tanks:
		w += v.base_weight()
		check_eq(v.section, tanks[0].id, "one section")
		check_eq(sim.armies[P].group(v.id), 0, "all in the named group")
		check_eq(v.armor, t.armor, "card armour")
		check(v.weapon != null and v.weapon.pierce == t.weapon.penetration, "card gun")
		check(v.mg != null, "and a machine gun for infantry")
	check_eq(w, t.weight, "the section weighs the card")
	check_eq(sim.field_weight(P), t.weight, "and counts so against the cap")


func test_a_section_counts_once_against_ten_cards() -> void:
	var sim: Simulation = _sim()
	var a: Army = sim.armies[P]
	a.caps[0] = 100
	for i: int in GeneralRules.MAX_UNITS - 1:
		sim.field_card(&"infantry", P, Vector2i(1, 1), 0)
	var sec: GroupUnit = sim.field_card(&"tank", P, Vector2i(2, 2), 0)
	for v: CombatVehicle in sim.soldier_world.section(sec.id):
		check_eq(a.group(v.id), 0, "the whole tank section joined as the tenth card")
	check(a.is_full(0, sim.group_units()), "now full")


func test_tank_gun_beats_rifles_on_armour() -> void:
	var gun: SoldierWeapon = SoldierWeapon.from_card(UnitType.of(&"tank").weapon)
	var rifle: SoldierWeapon = SoldierWeapon.rifle()
	var armor: int = UnitType.of(&"tank").armor
	check(SoldierCombat.damage(rifle, true, armor) < rifle.damage * 0.1, "a rifle barely scratches a tank")
	check_eq(SoldierCombat.damage(gun, true, armor), gun.damage, "a tank gun goes through")
	check(SoldierCombat.damage(rifle, true, UnitType.of(&"scout_car").armor) > SoldierCombat.damage(rifle, true, armor),
		"light armour takes more")


func test_tanks_fight_infantry_in_the_match() -> void:
	var sim: Simulation = _sim()
	var tanks: GroupUnit = sim.field_card(&"tank", P, Vector2i(8, 3))
	sim.field_card(&"infantry", E, Vector2i(14, 3))
	var squad: Squad = sim.squads_of(E)[0]
	for i: int in 30 * Simulation.TICK_RATE:
		sim.step()
	var down: int = 0
	for s: Soldier in squad.soldiers:
		if not s.is_ok():
			down += 1
	check(down >= 3, "the tanks shot the squad up: %d down" % down)
	check(not (tanks as CombatVehicle).dead, "rifles did not kill the lead tank")


func test_setup_takes_back_a_whole_section() -> void:
	var sim: Simulation = _sim()
	var first: GroupUnit = sim.field_card(&"tank", P, Vector2i(2, 2))
	check(BattleSetup.remove(sim, P, first.id), "taken back")
	check_eq(sim.vehicles_of(P).size(), 0, "with all its vehicles")


func test_squads_step_with_the_match_and_replay() -> void:
	var hashes: Array[int] = []
	for i: int in 2:
		var sim: Simulation = _sim()
		_deploy(sim, &"infantry", Army.IDLE)
		var sq: Squad = sim.squads_of(P)[0]
		var start: Vector2 = sq.anchor
		sim.soldier_world.order_move(sq, sq.anchor + Vector2(200, 0))
		for t: int in 200:
			sim.step()
		check(sq.anchor.x > start.x + 10.0, "walked east (10 s at walking pace): %s" % sq.anchor)
		hashes.append(sim.state_hash())
	check_eq(hashes[0], hashes[1], "same seed, same orders, same match")
