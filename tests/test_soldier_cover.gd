extends TestCase
## Cover against fire from one side, places picked by where the threat is,
## and vehicles as cover (docs/unit_sim_research.md, slice 3).

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const WALL: float = 0.45


## A 10 m wall running north-south at (100, 100) on open ground.
func _walled(kind: int = CoverObject.Kind.LOW_WALL, depth: float = -1.0) -> GameMap:
	var map: GameMap = SquadsTest.open_map()
	map.cover_objects = [CoverObject.make(kind, Vector2(100.0, 100.0), 10.0, 90.0, depth)] as Array[CoverObject]
	return map


func test_a_wall_only_shields_from_the_other_side() -> void:
	var c: CoverField = CoverField.new(_walled())
	var behind: Vector2 = Vector2(98.5, 100.0)
	check(is_equal_approx(c.cover_from(behind, Vector2(300.0, 100.0)), WALL), "fire crossing the wall")
	check_eq(c.cover_from(behind, Vector2(-100.0, 100.0)), 0.0, "fire from behind him")
	check_eq(c.cover_from(behind, Vector2(98.0, 400.0)), 0.0, "fire from the flank")
	check_eq(c.cover_from(Vector2(90.0, 100.0), Vector2(300.0, 100.0)), 0.0, "10 m back is too far behind")
	check_eq(c.cover_from(Vector2(98.5, 110.0), Vector2(300.0, 110.0)), 0.0, "past its end")


func test_a_trench_shields_all_round() -> void:
	var c: CoverField = CoverField.new(_walled(CoverObject.Kind.TRENCH))
	for from: Vector2 in [Vector2(300.0, 100.0), Vector2(-100.0, 100.0), Vector2(100.0, 400.0)]:
		check(is_equal_approx(c.cover_from(Vector2(100.0, 101.0), from), 0.6), "from %s" % from)


func test_a_building_shields_only_its_side() -> void:
	var c: CoverField = CoverField.new(map_from_rows([".....", "..#..", "....."]))
	var west: Vector2 = Vector2(35.0, 30.0)
	check(is_equal_approx(c.cover_from(west, Vector2(90.0, 5.0)), SoldierRules.COVER_BESIDE_BUILDING), "round the corner")
	check_eq(c.cover_from(west, Vector2(5.0, 30.0)), 0.0, "open to the west")


func test_best_place_is_on_the_far_side_of_the_wall() -> void:
	var c: CoverField = CoverField.new(_walled())
	var p: Vector2 = c.best_against(Vector2(108.0, 100.0), 20.0, Vector2(300.0, 100.0))
	check(p.x < 100.0, "threat to the east, so west of it: %s" % p)
	var q: Vector2 = c.best_against(Vector2(92.0, 100.0), 20.0, Vector2(-200.0, 100.0))
	check(q.x > 100.0, "threat to the west, so east of it: %s" % q)


func test_places_already_taken_are_left_alone() -> void:
	var c: CoverField = CoverField.new(_walled())
	var taken: PackedVector2Array = PackedVector2Array()
	for i: int in 5:
		var p: Vector2 = c.best_against(Vector2(90.0, 100.0), 30.0, Vector2(300.0, 100.0), taken)
		for t: Vector2 in taken:
			check(t.distance_to(p) >= SoldierRules.COVER_ELBOW_M, "elbow room")
		check(is_equal_approx(c.cover_from(p, Vector2(300.0, 100.0)), WALL), "place %d is covered" % i)
		taken.append(p)
	check_eq(c.best_against(Vector2(90.0, 100.0), 30.0, Vector2(300.0, 100.0), taken), Vector2(90.0, 100.0), "the wall is full")


func test_squad_changes_side_of_the_wall_when_flanked() -> void:
	var w: SoldierWorld = SoldierWorld.new(_walled(), 5)
	var a: Squad = w.add_squad(P, Vector2(95.0, 100.0), 2, false, false)
	var b: Squad = w.add_squad(E, Vector2(300.0, 100.0), 1, false, false)
	for s: Soldier in a.soldiers + b.soldiers:
		s.hp = 100000.0
	SquadsTest.run(w, 15.0)
	check(a.soldiers[0].pos.x < 100.0, "west of the wall against fire from the east")
	for s: Soldier in b.soldiers:
		s.pos = Vector3(5.0, 100.0, 0.0)
	b.anchor = Vector2(5.0, 100.0)
	b.target = b.anchor
	SquadsTest.run(w, 20.0)
	check(a.soldiers[0].pos.x > 100.0, "crosses over when it comes from the west: %s" % a.soldiers[0].pos)


func test_wrecks_and_friendly_vehicles_give_cover() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 5)
	var v: CombatVehicle = w.add_vehicle(P, Vector2(200.0, 200.0))
	var behind: Vector2 = Vector2(183.0, 200.0)
	var east: Vector2 = Vector2(400.0, 200.0)
	check(is_equal_approx(w.cover_against(behind, east, P), SoldierRules.COVER_VEHICLE), "behind a friendly vehicle")
	check_eq(w.cover_against(behind, Vector2(0.0, 200.0), P), 0.0, "not from the other side")
	check_eq(w.cover_against(behind, east, E), 0.0, "an enemy one shields no one")
	w.damage_vehicle(v, 100000.0)
	check(is_equal_approx(w.cover_against(behind, east, E), SoldierRules.COVER_VEHICLE), "a wreck shields anyone")


func test_soldiers_gather_behind_a_wreck_in_the_open() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 5)
	w.damage_vehicle(w.add_vehicle(P, Vector2(215.0, 200.0)), 100000.0)
	var a: Squad = w.add_squad(P, Vector2(200.0, 200.0), 2, false, false)
	var b: Squad = w.add_squad(E, Vector2(420.0, 200.0), 1, false, false)
	for s: Soldier in a.soldiers + b.soldiers:
		s.hp = 100000.0
	SquadsTest.run(w, 15.0)
	for s: Soldier in a.soldiers:
		check(w.cover_against(s.ground_pos(), a.threat, P) > 0.0, "soldier %d behind the wreck: %s" % [s.slot, s.pos])


func test_cover_takes_the_edge_off_suppression() -> void:
	var w: SoldierWorld = SoldierWorld.new(_walled(), 5)
	var open: Soldier = w.add_squad(P, Vector2(60.0, 100.0), 1, false, false).soldiers[0]
	var covered: Soldier = w.add_squad(P, Vector2(98.5, 100.0), 1, false, false).soldiers[0]
	var gun: SoldierWeapon = SoldierWeapon.rifle()
	gun.damage = 0.0
	for s: Soldier in [open, covered]:
		gun.hit_near = 1.0
		gun.hit_far = 1.0
		w.shoot_soldier(gun, UnitMods.new(), Vector2(300.0, 100.0), 0.0, E, s)
	for i: int in 12:
		w.rounds.step()
		w.tick += 1
	check(is_equal_approx(open.suppression, 8.0), "in the open: %.2f" % open.suppression)
	check(is_equal_approx(covered.suppression, 8.0 * (1.0 - 0.6 * WALL)), "behind the wall: %.2f" % covered.suppression)
