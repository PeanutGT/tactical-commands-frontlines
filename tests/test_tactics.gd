extends TestCase
## What squads and vehicles do on their own in a fight (Tactics), on the
## research grounds (CombatLab) and on small ones.

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
## Turn off to see the tests of Tactics fail.
const ON: bool = true


func _world(map: GameMap) -> SoldierWorld:
	var w: SoldierWorld = SoldierWorld.new(map, 1)
	w.tactics = [ON, ON]
	return w


## Open ground with a 3x3 cell house south-west of (300, 200).
func _house_map() -> GameMap:
	var rows: Array[String] = []
	for y: int in 20:
		rows.append(".".repeat(40) if y < 9 or y > 11 else ".".repeat(10) + "###" + ".".repeat(27))
	return map_from_rows(rows)


func _real_tank(w: SoldierWorld, side: int, at: Vector2, facing: Vector2) -> CombatVehicle:
	var v: CombatVehicle = w.add_vehicle(side, at, &"tank")
	v.facing = facing
	v.turret = facing
	return v


func test_every_ground_can_be_set_up_and_orders_reach_the_groups() -> void:
	for g: CombatLab.Ground in CombatLab.grounds():
		var sim: Simulation = CombatLab.make(g, 1)
		var w: SoldierWorld = sim.squad_world()
		sim.step()
		check(not w.squads.is_empty(), "%s has squads" % g.id)
		for o: Array in g.orders:
			check_eq(w.armies[o[0]].orders[o[1]].kind, o[2], "%s order of side %d" % [g.id, o[0]])
		sim.dispose()


func test_halted_squad_takes_cover_before_anyone_shoots() -> void:
	var map: GameMap = SquadsTest.open_map()
	map.cover_objects = [CoverObject.make(CoverObject.Kind.LOW_WALL, Vector2(210.0, 200.0), 30.0, 90.0)] as Array[CoverObject]
	var w: SoldierWorld = _world(map)
	var sq: Squad = w.add_squad(P, Vector2(200.0, 200.0), 6, false, false)
	sq.facing = Vector2.RIGHT
	SquadsTest.run(w, 20.0)
	var covered: int = 0
	for s: Soldier in sq.soldiers:
		covered += 1 if w.cover_against(s.ground_pos(), Vector2(400.0, 200.0), P) >= 0.25 else 0
	check(covered >= 5, "%d of 6 behind the wall" % covered)


func test_rifles_do_not_shoot_at_a_tank() -> void:
	var w: SoldierWorld = _world(SquadsTest.open_map())
	w.add_squad(P, Vector2(200.0, 200.0), 6, false, false)
	var v: CombatVehicle = _real_tank(w, E, Vector2(300.0, 200.0), Vector2.LEFT)
	v.weapon = null
	v.mg = null
	SquadsTest.run(w, 10.0)
	check_eq(w.shots_fired, 0, "no rounds wasted")


func test_squad_without_anti_tank_weapons_gets_out_of_a_tanks_sight() -> void:
	var w: SoldierWorld = _world(_house_map())
	var sq: Squad = w.add_squad(P, Vector2(230.0, 165.0), 6, false, false)
	var v: CombatVehicle = _real_tank(w, E, Vector2(430.0, 170.0), Vector2.LEFT)
	v.weapon = null
	v.mg = null
	SquadsTest.run(w, 45.0)
	var hidden: int = 0
	for s: Soldier in sq.soldiers:
		hidden += 0 if w.line_of_sight(v.ground_pos(), s.ground_pos()) else 1
	check(hidden >= 5, "%d of 6 out of its sight" % hidden)


func test_pinned_man_in_the_open_crawls_to_cover() -> void:
	var map: GameMap = SquadsTest.open_map()
	map.cover_objects = [CoverObject.make(CoverObject.Kind.LOW_WALL, Vector2(210.0, 200.0), 30.0, 90.0)] as Array[CoverObject]
	var w: SoldierWorld = _world(map)
	var sq: Squad = w.add_squad(P, Vector2(195.0, 200.0), 1, false, false)
	var foe: Squad = w.add_squad(E, Vector2(330.0, 200.0), 4, false, false)
	for s: Soldier in foe.soldiers:
		s.weapon.vs_soldiers = false
	var man: Soldier = sq.soldiers[0]
	for i: int in 40 * SoldierRules.TICK_RATE:
		man.suppression = 90.0
		man.morale = SoldierRules.MORALE_START
		w.step()
	check(man.cover >= 0.25, "reached cover, now at %s" % man.pos)


func test_hit_vehicle_backs_out_of_sight_with_its_front_to_the_shooter() -> void:
	var w: SoldierWorld = _world(_house_map())
	var v: CombatVehicle = _real_tank(w, P, Vector2(250.0, 165.0), Vector2.RIGHT)
	var from: Vector2 = Vector2(500.0, 175.0)
	var gun: SoldierWeapon = SoldierWeapon.from_card(UnitType.of(&"javelin").weapon)
	gun.hit_near = 0.0
	gun.hit_far = 0.0
	for i: int in 40:
		if i % 4 == 0:
			w.shoot_vehicle(gun, UnitMods.new(), from, 0.0, v)
		SquadsTest.run(w, 1.0)
		if v.reversing and v.moving:
			check(v.facing.x > 0.3, "front to the shooter: %s" % v.facing)
	check(not w.line_of_sight(from, v.ground_pos()), "hidden at %s" % v.ground_pos())


func test_vehicle_the_player_moves_himself_drives_on() -> void:
	var w: SoldierWorld = _world(_house_map())
	var v: CombatVehicle = _real_tank(w, P, Vector2(250.0, 100.0), Vector2.RIGHT)
	w.order_vehicle_move(v, Vector2(600.0, 100.0))
	var gun: SoldierWeapon = SoldierWeapon.from_card(UnitType.of(&"javelin").weapon)
	gun.hit_near = 0.0
	gun.hit_far = 0.0
	for i: int in 60:
		w.shoot_vehicle(gun, UnitMods.new(), Vector2(700.0, 175.0), 0.0, v)
		SquadsTest.run(w, 1.0)
	check(v.ground_pos().distance_to(Vector2(600.0, 100.0)) < 30.0, "got there: %s" % v.ground_pos())


func test_attacking_squads_take_turns_and_tanks_stop_to_shoot() -> void:
	var sim: Simulation = CombatLab.make(CombatLab.ground(&"assault"), 1)
	var w: SoldierWorld = sim.squad_world()
	w.tactics = [ON, ON]
	var turns: int = 0
	var fighting_ticks: int = 0
	var halts: int = 0
	for i: int in 110 * Simulation.TICK_RATE:
		sim.step()
		var waiting: int = 0
		var fighting: int = 0
		for sq: Squad in w.squads:
			if sq.side == P and sq.moving and w.is_alert(sq):
				fighting += 1
				waiting += 1 if sq.overwatch else 0
		fighting_ticks += 1 if fighting >= 2 else 0
		turns += 1 if waiting > 0 and waiting < fighting else 0
		for v: CombatVehicle in w.vehicles:
			halts += 1 if v.overwatch else 0
	check(fighting_ticks > 0 and turns > fighting_ticks / 2, "%d of %d ticks one half covered the other" % [turns, fighting_ticks])
	check(halts > 0, "tanks stopped to shoot")
	sim.dispose()


func test_new_tactics_beat_the_old_from_either_side() -> void:
	for side: int in 2:
		var left: Array[float] = [0.0, 0.0]
		for seed_value: int in [1, 2, 3]:
			var sim: Simulation = CombatLab.make(CombatLab.ground(&"field"), seed_value)
			var w: SoldierWorld = sim.squad_world()
			w.tactics = [side == P, side == E]
			for i: int in 140 * Simulation.TICK_RATE:
				sim.step()
			# A tank counts as much as four men.
			for s: Soldier in w.soldiers:
				left[s.side] += 1.0 if s.is_ok() else 0.0
			for v: CombatVehicle in w.vehicles:
				left[v.side] += 4.0 * v.strength()
			sim.dispose()
		check(left[side] > left[1 - side], "side %d with them: %s left" % [side, left])


## A wall at (210, 200) facing east, a squad of six behind it, an enemy at
## (400, 200) it knows of but nobody shoots.
func _behind_a_wall() -> Array:
	var map: GameMap = SquadsTest.open_map()
	map.cover_objects = [CoverObject.make(CoverObject.Kind.LOW_WALL, Vector2(210.0, 200.0), 30.0, 90.0)] as Array[CoverObject]
	var w: SoldierWorld = _world(map)
	var sq: Squad = w.add_squad(P, Vector2(200.0, 200.0), 6, false, false)
	sq.facing = Vector2.RIGHT
	SquadsTest.run(w, 20.0)
	return [w, sq]


func test_shaken_men_behind_cover_do_not_run_into_the_open() -> void:
	var made: Array = _behind_a_wall()
	var w: SoldierWorld = made[0]
	var sq: Squad = made[1]
	for i: int in 10 * SoldierRules.TICK_RATE:
		w._alert(sq, Vector2(400.0, 200.0))
		for s: Soldier in sq.soldiers:
			s.morale = 5.0
		w.step()
	var behind: int = 0
	for s: Soldier in sq.soldiers:
		behind += 1 if w.cover_against(s.ground_pos(), Vector2(400.0, 200.0), P) >= 0.25 else 0
	check(behind >= 5, "%d of 6 still behind the wall" % behind)


func test_defending_group_lines_up_behind_the_cover_there_is() -> void:
	var map: GameMap = SquadsTest.open_map()
	map.cover_objects = [CoverObject.make(CoverObject.Kind.LOW_WALL, Vector2(345.0, 200.0), 30.0, 90.0)] as Array[CoverObject]
	var w: SoldierWorld = _world(map)
	var sq: Squad = w.add_squad(P, Vector2(300.0, 200.0), 6, false, false)
	var order: GroupOrder = GroupOrder.make(GroupOrder.Kind.DEFEND, Vector2i(30, 20), 0)
	order.forward = Vector2.RIGHT
	var spots: Dictionary[int, Vector2] = {sq.id: Vector2(300.0, 200.0)}
	Tactics.dig_in_spots(w, order, [sq] as Array[GroupUnit], spots, {})
	check(w.cover_against(spots[sq.id], Vector2(450.0, 200.0), P) >= 0.25, "its place is behind the wall: %s" % spots[sq.id])
	var first: Vector2 = spots[sq.id]
	spots[sq.id] = Vector2(300.0, 200.0)
	Tactics.dig_in_spots(w, order, [sq] as Array[GroupUnit], spots, {})
	check_eq(spots[sq.id], first, "and stays the same")


## The side made first used to shoot, and look for cover, first every tick.
func test_who_acts_first_changes_from_tick_to_tick() -> void:
	var a: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var b: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 2)
	var last_first: int = 0
	var differ: int = 0
	for t: int in 1000:
		a.tick = t
		b.tick = t
		last_first += 1 if a._last_first() else 0
		differ += 1 if a._last_first() != b._last_first() else 0
	check(last_first > 400 and last_first < 600, "%d of 1000 ticks" % last_first)
	check(differ > 400 and differ < 600, "by the seed too: %d of 1000" % differ)
