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
const LINEUP: Array[StringName] = [&"helan_ce", &"casimir_lerot", &"murtagh_hard", &"yan_huaijin"]
const CEN: int = 1


func _sim() -> Simulation:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 40
	map.config.hand_size = 4
	map.config.supply_cap = 30
	var sim: Simulation = Simulation.new(map, 5)
	sim.setup_side(P, DeckStore.starter(8))
	sim.setup_side(E, DeckStore.ai_deck(8))
	check_eq(sim.setup_army(P, LINEUP), Army.Setup.OK, "line-up accepted")
	return sim


func _deploy(sim: Simulation, unit_type: StringName, g: int, cell: Vector2i = Vector2i(1, 1)) -> void:
	var s: SideState = sim.sides[P]
	s.hand = [&"deploy_light", SideState.EMPTY] as Array[StringName]
	s.deck = []
	s.supply = 20.0
	sim.issue(SimCommand.deploy_order(P, 0, &"deploy_light", cell, unit_type, g))
	sim.step()
	finish_training(sim)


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
	check(Simulation.is_squad_card(&"infantry"), "infantry too")
	check(Simulation.is_section_card(&"tank"), "tanks are single vehicles (1B)")
	check(Simulation.is_section_card(&"spg"), "so is artillery")
	check(Simulation.is_section_card(&"bridge_layer") and Simulation.is_section_card(&"recovery_vehicle"), "and the support vehicles")
	check(not Simulation.is_section_card(&"attack_heli"), "aircraft stay card units")


func test_tank_order_brings_in_one_vehicle_per_figure() -> void:
	var sim: Simulation = _sim()
	var s: SideState = sim.sides[P]
	s.hand = [&"deploy_heavy", SideState.EMPTY] as Array[StringName]
	s.deck = []
	s.supply = 20.0
	sim.issue(SimCommand.deploy_order(P, 0, &"deploy_heavy", Vector2i(2, 1), &"tank", 0))
	sim.step()
	finish_training(sim)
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


func test_a_section_joins_a_group_whole_and_counts_once() -> void:
	var sim: Simulation = _sim()
	var a: Army = sim.armies[P]
	sim.field_card(&"infantry", P, Vector2i(1, 1), 0)
	var sec: GroupUnit = sim.field_card(&"tank", P, Vector2i(2, 2), 0)
	for v: CombatVehicle in sim.soldier_world.section(sec.id):
		check_eq(a.group(v.id), 0, "the whole tank section joined")
	check_eq(a.card_count(0, sim.group_units()), 2, "two cards")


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


# --- Infantry weapons (slice 3) -------------------------------------------------

func _squad(sim: Simulation, card: StringName) -> Squad:
	return sim.field_card(card, P, Vector2i(5, 3)) as Squad


func test_rifle_cards_keep_riflemen_machine_gun_and_medic() -> void:
	var sq: Squad = _squad(_sim(), &"infantry")
	check_eq(sq.soldiers[1].role, Soldier.Role.MG, "a machine gunner")
	check_eq(sq.soldiers[sq.soldiers.size() - 1].role, Soldier.Role.MEDIC, "a medic")
	check_eq(sq.soldiers[0].weapon.name, &"rifle", "the leader has a rifle")


func test_weapon_teams_carry_their_card_weapon() -> void:
	var sim: Simulation = _sim()
	var jav: Squad = _squad(sim, &"javelin")
	check_eq(jav.soldiers[0].weapon.name, &"rifle", "the team leader keeps a rifle")
	for i: int in range(1, jav.soldiers.size()):
		var w: SoldierWeapon = jav.soldiers[i].weapon
		check(w.pierce >= UnitType.of(&"tank").armor, "javelins go through tank armour")
		check(not w.vs_soldiers, "and are for armour only")
	var sniper: Squad = _squad(sim, &"sniper")
	for s: Soldier in sniper.soldiers:
		check(s.weapon.range_m > SoldierRules.RIFLE_RANGE_M * 2.0, "every sniper outranges rifles: %.0f" % s.weapon.range_m)
		check(not s.weapon.vs_vehicles, "snipers shoot men only")
	var thermo: Squad = _squad(sim, &"thermobaric")
	check(thermo.soldiers[1].weapon.splash_m > 0.0, "thermobaric rockets blast an area")


func test_conscripts_shoot_worse_than_special_forces() -> void:
	var sim: Simulation = _sim()
	var c: Squad = _squad(sim, &"conscripts")
	var sf: Squad = _squad(sim, &"sf_recon")
	check(c.soldiers[0].weapon.hit_near < sf.soldiers[0].weapon.hit_near, "conscripts miss more")


func test_javelin_team_kills_a_tank() -> void:
	var sim: Simulation = _sim()
	sim.field_card(&"javelin", P, Vector2i(8, 3))
	var tank: CombatVehicle = sim.field_card(&"tank", E, Vector2i(20, 3)) as CombatVehicle
	var section: Array[CombatVehicle] = sim.soldier_world.section(tank.id)
	var hp0: float = 0.0
	for v: CombatVehicle in section:
		hp0 += v.hp
		# The tanks see the team as well: hold their fire, or it is gone
		# before its second missile.
		v.cooldown = 60.0
	for i: int in 40 * Simulation.TICK_RATE:
		sim.step()
	var hp1: float = 0.0
	for v: CombatVehicle in section:
		hp1 += v.hp
	check(hp1 < hp0, "the javelins hit the tanks: %.0f of %.0f left" % [hp1, hp0])
	var jav: SoldierWeapon = SoldierWeapon.from_card(UnitType.of(&"javelin").weapon)
	check(SoldierCombat.damage(jav, true, tank.armor) >= tank.max_hp * 0.3, "one javelin hit takes a third of a tank")


# --- Cross-fire and ammunition (slice 4) -----------------------------------------

func test_squad_and_card_unit_shoot_each_other() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(8, 3)) as Squad
	var foe: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(14, 3))
	var hp0: float = foe.hp
	for i: int in 20 * Simulation.TICK_RATE:
		sim.step()
	check(foe.hp < hp0 or not foe.is_alive(), "the squad shot the card unit: %.0f of %.0f" % [foe.hp, hp0])
	var hurt: int = 0
	for s: Soldier in sq.soldiers:
		if s.hp < 100.0:
			hurt += 1
	check(hurt >= 1, "and the card unit shot back")


func test_shells_land_on_soldiers() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(8, 3)) as Squad
	sim.step()
	var at: Vector2 = sq.center / sim.map.config.meters_per_cell
	sim.cross_fire.shell_circle(E, at, 3.0, Support.ARTILLERY_DAMAGE, Support.ARTILLERY_PEN, Support.ARTILLERY_SUP)
	_step(sim, RoundFlight.FALL_SEC * 0.5)
	for s: Soldier in sq.soldiers:
		check_eq(s.hp, s.max_hp(), "the first shell is still in the air")
	_step(sim, 2.5)
	var down: int = 0
	for s: Soldier in sq.soldiers:
		if not s.is_ok():
			down += 1
		check(s.suppression > 0.0 or not s.is_ok(), "everyone in the blast is suppressed")
	check(down >= 1, "and some are hit: %d" % down)


func test_shots_use_ammunition_and_supply_refills_it() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(1, 1)) as Squad
	var w: SoldierWeapon = sq.soldiers[0].weapon
	check_eq(w.ammo, SoldierRules.AMMO[&"rifle"], "a full load")
	w.ammo = 0
	check(not w.can_fire(), "an empty rifle does not fire")
	for i: int in 2 * Simulation.TICK_RATE:
		sim.step()
	check(sim.world_supplied(sq), "standing at home is in supply")
	check(w.ammo > 0, "supply brought some back: %d" % w.ammo)


func test_vehicles_carry_ammunition() -> void:
	var sim: Simulation = _sim()
	var v: CombatVehicle = sim.field_card(&"javelin", P, Vector2i(1, 1)) as CombatVehicle
	check(v == null, "javelins are a squad")
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(2, 2)) as CombatVehicle
	check(tank.weapon.max_ammo > 0 and tank.mg.max_ammo > 0, "main gun and machine gun both count rounds")
	var jav: Squad = sim.squads_of(P)[0]
	check_eq(jav.soldiers[1].weapon.max_ammo, SoldierRules.CARD_AMMO[&"javelin"], "a javelin team carries few missiles")


# --- Sight, points, supply and the battle index (slice 5) -------------------------

func test_squads_see_and_are_seen() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(10, 3)) as Squad
	var foe: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(13, 3))
	var far: Squad = sim.field_card(&"infantry", E, Vector2i(28, 7)) as Squad
	for i: int in 3:
		sim.step()
	check(sim.vision.sees(P, foe), "the squad spots a card unit nearby")
	check(sim.vision.sees_id(E, sq.id, P), "and is spotted by it")
	check(not sim.vision.sees_id(P, far.id, E) or sim.vision.cell_visible(P, Vector2i(28, 7)), "a squad far off stays in the fog")


func test_squads_take_points() -> void:
	var map: GameMap = map_from_rows(["pp....y......ee", "pp...........ee", "...............", "..............."])
	var sim: Simulation = Simulation.new(map, 2)
	var poi: int = -1
	for i: int in map.pois.size():
		if map.pois[i].owner == CellGroup.NO_OWNER:
			poi = i
	check(poi >= 0, "a neutral point")
	if poi < 0:
		return
	sim.field_card(&"infantry", P, Vector2i(map.pois[poi].center.floor()))
	for i: int in CapturePoints.CAPTURE_TICKS + 5:
		sim.step()
	check_eq(sim.poi_owner[poi], P, "the squad took the point")


func test_lost_soldiers_count_for_the_war_part() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(5, 3)) as Squad
	var before: float = Battle.world_lost_value(sim, P)
	sim.soldier_world.kill(sq.soldiers[0])
	sim.soldier_world.kill(sq.soldiers[1])
	var each: float = float(Card.cost(&"infantry")) / UnitType.of(&"infantry").figures
	check(absf(Battle.world_lost_value(sim, P) - before - 2.0 * each) < 0.01, "two soldiers' worth")


func test_cut_off_squads_shoot_weaker() -> void:
	var map: GameMap = map_from_rows(ROWS, [], 100.0)
	var sim: Simulation = Simulation.new(map, 5)
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(28, 0)) as Squad
	for i: int in 2 * Simulation.TICK_RATE:
		sim.step()
	check(not sim.world_supplied(sq), "far from home")
	check(absf(sq.fire_scale - Simulation.UNSUPPLIED_FIREPOWER) < 0.001, "shoots at the cut-off rate")


# --- Orders and the three-level pick (slice 6) -------------------------------------

func _ctl(sim: Simulation) -> SelectionController:
	var ctl: SelectionController = SelectionController.new()
	var layer: UnitLayer = UnitLayer.new()
	layer.sim = sim
	ctl.setup(sim, layer, StylePack.new(), null)
	return ctl


func test_player_orders_move_squads_and_vehicles() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 3), CEN) as Squad
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(4, 5), 0) as CombatVehicle
	sim.issue(SimCommand.move(P, PackedInt32Array([sq.id, tank.id]), Vector2i(12, 4)))
	sim.step()
	check(sim.armies[P].is_manual(sq.id), "the squad is taken over from its general")
	check(sq.target.distance_to((Vector2(12, 4) + Vector2(0.5, 0.5)) * 20.0) < 60.0, "and heads for the cell: %s" % sq.target)
	check(tank.needs_path or tank.moving, "the tank drives too")
	sim.issue(SimCommand.squad_posture(P, PackedInt32Array([sq.id]), Squad.Posture.PRONE))
	sim.issue(SimCommand.squad_formation(P, PackedInt32Array([sq.id]), Squad.Shape.COLUMN))
	sim.step()
	check_eq(sq.posture, Squad.Posture.PRONE, "posture order")
	check_eq(sq.formation, Squad.Shape.COLUMN, "formation order")


func test_squads_board_a_transport() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 3)) as Squad
	var apc: CombatVehicle = sim.field_card(&"apc", P, Vector2i(4, 3)) as CombatVehicle
	sim.issue(SimCommand.board(P, PackedInt32Array([sq.id]), apc.id))
	for i: int in 40 * Simulation.TICK_RATE:
		sim.step()
	check(sq.riding == apc, "the squad got in")


func test_clicks_step_from_squad_to_soldier_to_group() -> void:
	var sim: Simulation = _sim()
	var a: Squad = sim.field_card(&"infantry", P, Vector2i(3, 3), CEN) as Squad
	var b: Squad = sim.field_card(&"infantry", P, Vector2i(3, 6), CEN) as Squad
	var ctl: SelectionController = _ctl(sim)
	var levels: Array[Array] = ctl.world_levels(a)
	check_eq(levels.size(), 3, "squad, soldier, group")
	check_eq(levels[2][0], PackedInt32Array([a.id, b.id]), "the general's whole group last")
	ctl._drill(a, a.soldiers[2], false)
	check_eq(ctl.selected_ids(), PackedInt32Array([a.id]), "click 1: the squad")
	check_eq(ctl.focus_soldier, 0, "no single soldier yet")
	ctl._drill(a, a.soldiers[2], false)
	check_eq(ctl.focus_soldier, a.soldiers[2].id, "click 2: the one soldier")
	ctl._drill(b, b.soldiers[0], false)
	check_eq(ctl.selected_ids(), PackedInt32Array([b.id]), "another squad starts with that squad")
	check_eq(ctl.focus_soldier, 0, "and all of it")
	ctl._drill(b, b.soldiers[0], false)
	ctl._drill(b, b.soldiers[0], false)
	check_eq(ctl.selected_ids(), PackedInt32Array([a.id, b.id]), "click 3: the group")
	ctl._drill(a, a.soldiers[2], false)
	check_eq(ctl.selected_ids(), PackedInt32Array([a.id]), "from the group, one click takes the squad out of it")
	ctl.free()


func test_vehicle_levels_are_section_vehicle_group() -> void:
	var sim: Simulation = _sim()
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(4, 5), 0) as CombatVehicle
	sim.field_card(&"infantry", P, Vector2i(3, 3), 0)
	var ctl: SelectionController = _ctl(sim)
	var levels: Array[Array] = ctl.world_levels(sim.soldier_world.section(tank.id)[1])
	check_eq(levels.size(), 3, "section, vehicle, group")
	check_eq(levels[0][0].size(), UnitType.of(&"tank").figures, "the section is the card's vehicles")
	check_eq(levels[1][0].size(), 1, "then one vehicle")
	ctl.free()


func test_general_bar_lists_squads_with_their_state() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 3), 0) as Squad
	sim.field_card(&"tank", P, Vector2i(4, 5), 0)
	sim.soldier_world.kill(sq.soldiers[0])
	var lines: Array[Array] = GroupBar.member_lines(sim, sim.armies[P], 0)
	check_eq(lines.size(), 2, "one line per card")
	check((lines[0][1] as String).contains("8/9人"), "men left: %s" % lines[0][1])
	check((lines[0][1] as String).contains("彈 100%"), "and ammunition: %s" % lines[0][1])
	check((lines[1][1] as String).contains("4/4輛"), "vehicles left: %s" % lines[1][1])
	check_eq((lines[1][0] as PackedInt32Array).size(), 4, "the line picks the whole section")
	check(GroupBar.card_text_for(sim.armies[P], sim.group_units(), 0, 0).contains("2 支"), "the card counts cards, not vehicles")


# --- Support cards, skills, infantry and the AI (slice 7) -------------------------

func _step(sim: Simulation, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		sim.step()


func test_buff_cards_reach_squads_and_vehicles() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 3)) as Squad
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(4, 4)) as CombatVehicle
	sim.step()
	check(Support.can_aim(sim, P, &"forced_march", Vector2i(3, 3)), "squads count as own units to aim at")
	Support.begin(sim, Support.play(sim, P, &"forced_march", Vector2i(3, 3)))
	check(sq.boost_until > sim.tick and tank.boost_until > sim.tick, "強行軍 speeds both up")
	check_eq(sim.soldier_world.boost(sq), Support.ASSAULT_SPEED, "at the card's rate")
	Support.begin(sim, Support.play(sim, P, &"fire_suppression", Vector2i(3, 3)))
	check(sq.rapid_until > sim.tick, "火力壓制 quickens fire")
	Support.begin(sim, Support.play(sim, P, &"aps", Vector2i(4, 4)))
	check(tank.aps_until > sim.tick, "主動防護 on the tank")
	check(sq.aps_until <= sim.tick, "but not on infantry")


func test_mend_repair_and_addon_armor_on_squads_and_sections() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 3)) as Squad
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(4, 4)) as CombatVehicle
	sim.step()
	sim.soldier_world.wound(sq.soldiers[1])
	sim.soldier_world.wound(sq.soldiers[2])
	Support.begin(sim, Support.play(sim, P, &"field_mend", Vector2i(3, 3)))
	var up: int = 0
	for s: Soldier in sq.soldiers:
		if s.is_ok():
			up += 1
	check_eq(up, mini(sq.soldiers.size(), sq.soldiers.size() - 2 + maxi(1, roundi(sq.soldiers.size() * Support.MEND_SHARE))), "some of the wounded get up")
	tank.hp = tank.max_hp * 0.3
	check(Support.can_aim(sim, P, &"field_repair", Vector2i(4, 4)), "a tank section is own armour")
	Support.begin(sim, Support.play(sim, P, &"field_repair", Vector2i(4, 4)))
	check(tank.hp > tank.max_hp * 0.3, "repaired: %.0f / %.0f" % [tank.hp, tank.max_hp])
	var e: SupportEffect = Support.play(sim, P, &"addon_armor", Vector2i(4, 4))
	e.delay = 0
	check(not Support.begin(sim, e), "add-on armour runs")
	for v: CombatVehicle in sim.soldier_world.section(tank.id):
		check(v.shield > 0.0, "every vehicle of the section shielded")
	var before: float = tank.hp
	sim.soldier_world.damage_vehicle(tank, tank.shield * 0.5)
	check_eq(tank.hp, before, "the shield soaks the hit")
	sim.effects.append(e)
	_step(sim, Support.ADDON_SEC + 1.0)
	check_eq(tank.shield, 0.0, "and is gone when it runs out")


func test_precision_missile_hits_a_seen_vehicle() -> void:
	var sim: Simulation = _sim()
	sim.field_card(&"infantry", P, Vector2i(10, 4))
	var tank: CombatVehicle = sim.field_card(&"tank", E, Vector2i(13, 4)) as CombatVehicle
	_step(sim, 1.0)
	var cell: Vector2i = Vector2i(sim.world_cells(tank).floor())
	check(Support.can_aim(sim, P, &"precision_missile", cell), "a seen tank is a target")
	var hp: float = tank.hp
	Support.begin(sim, Support.play(sim, P, &"precision_missile", cell))
	check_eq(tank.hp, hp, "it has to come down first")
	_step(sim, 1.5)
	check(tank.hp < hp, "hit: %.0f -> %.0f" % [hp, tank.hp])


func test_infantry_squad_digs_a_trench() -> void:
	var sim: Simulation = _sim()
	var eng: Squad = sim.field_card(&"infantry", P, Vector2i(5, 3), CEN) as Squad
	sim.step()
	var a: Vector2i = Vector2i(8, 3)
	var b: Vector2i = Vector2i(8, 4)
	sim.issue(SimCommand.build(P, PackedInt32Array([eng.id]), a, b, Works.Type.TRENCH))
	sim.step()
	check(sim.squad_works.busy(eng.id), "the squad takes the job")
	check(sim.armies[P].is_manual(eng.id), "under the player's orders")
	_step(sim, 90.0)
	check_eq(sim.map.works_at(a), Works.Type.TRENCH, "first cell dug")
	check_eq(sim.map.works_at(b), Works.Type.TRENCH, "second cell dug")
	check(not sim.squad_works.busy(eng.id), "job done")


func test_infantry_squad_builds_a_blueprint() -> void:
	var sim: Simulation = _sim()
	var eng: Squad = sim.field_card(&"infantry", P, Vector2i(3, 3)) as Squad
	sim.step()
	var bp: SimUnit = ObjectWorks.place(sim, P, &"obj_wire", Vector2i(3, 4))
	var left: float = bp.build_left
	_step(sim, 2.0)
	check(bp.build_left < left, "the squad works on it: %.1f -> %.1f" % [left, bp.build_left])
	check(eng != null, "infantry squad")


func test_only_infantry_not_fighting_builds() -> void:
	var sim: Simulation = _sim()
	sim.field_card(&"tank", P, Vector2i(3, 3))
	sim.step()
	var bp: SimUnit = ObjectWorks.place(sim, P, &"obj_wire", Vector2i(3, 4))
	var left: float = bp.build_left
	_step(sim, 2.0)
	check_eq(bp.build_left, left, "a tank builds nothing")
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(4, 4)) as Squad
	sq.in_contact = true
	ObjectWorks._build(sim, [bp] as Array[SimUnit])
	check_eq(bp.build_left, left, "nor does a squad in a firefight")
	sq.in_contact = false
	ObjectWorks._build(sim, [bp] as Array[SimUnit])
	check(bp.build_left < left, "once out of it, it does")


func test_a_third_squad_adds_nothing_to_a_blueprint() -> void:
	var sim: Simulation = _sim()
	for c: Vector2i in [Vector2i(3, 3), Vector2i(4, 4), Vector2i(2, 4)]:
		sim.field_card(&"infantry", P, c)
	var bp: SimUnit = ObjectWorks.place(sim, P, &"obj_wire", Vector2i(3, 4))
	var left: float = bp.build_left
	ObjectWorks._build(sim, [bp] as Array[SimUnit])
	check(absf(left - bp.build_left - 2.0) < 0.001, "three squads work as fast as two: %.2f" % (left - bp.build_left))


func test_withdraw_skill_boosts_and_hands_back_squads() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 3), CEN) as Squad
	sim.issue(SimCommand.move(P, PackedInt32Array([sq.id]), Vector2i(10, 3)))
	sim.step()
	check(sim.armies[P].is_manual(sq.id), "taken over first")
	SkillPlay.withdraw(sim, P, CEN)
	check(not sim.armies[P].is_manual(sq.id), "back with its group")
	check(sq.boost_until > sim.tick, "and runs faster")


func test_ai_sees_squads_for_its_shells() -> void:
	var sim: Simulation = _sim()
	for c: Vector2i in [Vector2i(12, 4), Vector2i(13, 4), Vector2i(12, 5)]:
		sim.field_card(&"infantry", P, c)
	# Its own squad spots from outside the shells' reach.
	sim.field_card(&"infantry", E, Vector2i(20, 4))
	_step(sim, 1.0)
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.NORMAL, 3)
	check_eq(ai.enemy_spots().size(), 3, "three squads seen")
	var plan: Array = ai._plan_support(&"artillery", ai.seen_enemies())
	check(not plan.is_empty(), "artillery has a target")
	check((Vector2(plan[0]) - Vector2(12.5, 4.5)).length() < 2.5, "on the squads: %s" % plan[0])
	check_eq(AiSkills.cluster_spot(ai.enemy_spots(), 3).x >= 0.0, true, "a cluster for 線狀砲擊")
