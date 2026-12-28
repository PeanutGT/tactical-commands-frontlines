extends TestCase
## Vehicles as machines: hulls and turrets take time to turn, armour is
## weaker at the sides and rear, and vehicles keep apart
## (docs/unit_sim_research.md, slice 6).

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


func _tank(w: SoldierWorld, side: int, at: Vector2) -> CombatVehicle:
	var v: CombatVehicle = w.add_vehicle(side, at, &"tank")
	v.armor = 14
	v.max_hp = 20000.0
	v.hp = v.max_hp
	return v


func test_hull_turns_before_it_drives_back() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var v: CombatVehicle = w.add_vehicle(P, Vector2(400.0, 210.0), &"tank")
	w.order_vehicle_move(v, Vector2(100.0, 210.0))
	SquadsTest.run(w, 1.0)
	check(absf(v.pos.x - 400.0) < 0.5, "still turning on the spot: %s" % v.pos)
	check(v.facing.x > 0.0 and v.facing.x < 0.9, "part way round: %s" % v.facing)
	check(is_equal_approx(v.facing.length(), 1.0), "heading stays a unit vector")
	SquadsTest.run(w, 10.0)
	check(v.pos.x < 370.0 and v.facing.x < -0.99, "then drives off: %s" % v.pos)


func test_halted_vehicle_turns_its_front_to_the_gun_that_shot_it() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var v: CombatVehicle = _tank(w, P, Vector2(400.0, 200.0))
	var gun: SoldierWeapon = SoldierWeapon.from_card(UnitType.of(&"javelin").weapon)
	w.shoot_vehicle(gun, UnitMods.new(), Vector2(400.0, 50.0), 0.0, v)
	SquadsTest.run(w, 4.0)
	check(v.facing.y < -0.99, "faces north: %s" % v.facing)


func test_turret_has_to_come_round_before_the_main_gun_fires() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var v: CombatVehicle = _tank(w, P, Vector2(400.0, 200.0))
	v.weapon = SoldierWeapon.from_card(UnitType.of(&"tank").weapon)
	v.weapon.arm(30)
	var foe: CombatVehicle = _tank(w, E, Vector2(200.0, 200.0))
	foe.weapon = null
	SquadsTest.run(w, 2.0)
	check(v.in_contact, "has seen it")
	check_eq(v.weapon.ammo, 30, "turret still coming round")
	SquadsTest.run(w, 4.0)
	check(v.weapon.ammo < 30, "then it fires")
	check(v.turret.x < -0.95, "pointing at the target: %s" % v.turret)


func test_side_and_rear_shots_hurt_more() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var v: CombatVehicle = _tank(w, P, Vector2(400.0, 200.0))
	var gun: SoldierWeapon = SoldierWeapon.from_card(UnitType.of(&"tank").weapon)
	gun.hit_near = 1.0
	gun.hit_far = 1.0
	var lost: Array[float] = []
	for from: Vector2 in [Vector2(500.0, 200.0), Vector2(400.0, 100.0), Vector2(300.0, 200.0)]:
		v.facing = Vector2.RIGHT
		var hp0: float = v.hp
		w.shoot_vehicle(gun, UnitMods.new(), from, 0.0, v)
		for i: int in 10:
			w.rounds.step()
		lost.append(hp0 - v.hp)
	check(lost[0] > 0.0, "front")
	check(absf(lost[1] / lost[0] - 1.3) < 0.01, "side ×1.3: %s" % str(lost))
	check(absf(lost[2] / lost[0] - 1.7) < 0.01, "rear ×1.7: %s" % str(lost))


func test_a_light_gun_gets_through_the_rear() -> void:
	check_eq(SoldierCombat.armor_towards(14, Vector2.RIGHT, Vector2.RIGHT), 14, "front")
	check_eq(SoldierCombat.armor_towards(14, Vector2.RIGHT, Vector2.UP), 8, "side: 60 %")
	check_eq(SoldierCombat.armor_towards(14, Vector2.RIGHT, Vector2.LEFT), 6, "rear: 40 %")
	check_eq(SoldierCombat.armor_towards(-1, Vector2.RIGHT, Vector2.LEFT), -1, "the prototype's flat armour has no sides")


func test_vehicles_do_not_stand_in_each_other() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var cars: Array[CombatVehicle] = []
	for i: int in 3:
		cars.append(w.add_vehicle(P, Vector2(100.0, 170.0 + 30.0 * i)))
		w.order_vehicle_move(cars[i], Vector2(300.0, 200.0))
	SquadsTest.run(w, 60.0)
	for i: int in 3:
		check(cars[i].ground_pos().distance_to(Vector2(300.0, 200.0)) < 2.5 * cars[i].half.x, "car %d got there" % i)
		for j: int in i:
			var d: float = cars[i].ground_pos().distance_to(cars[j].ground_pos())
			check(d >= 2.0 * cars[i].half.y - 0.5, "cars %d and %d apart: %.1f m" % [j, i, d])
