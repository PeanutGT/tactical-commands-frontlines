extends TestCase
## Soldier fire, line of sight, suppression and cover.

const SquadsTest = preload("res://tests/test_squads.gd")


func _total_hp(sq: Squad) -> float:
	var t: float = 0.0
	for s: Soldier in sq.soldiers:
		t += maxf(0.0, s.hp) if s.state == Soldier.State.OK else 0.0
	return t


func test_hit_chance_falls_with_range_suppression_stance_cover_and_movement() -> void:
	var rifle: SoldierWeapon = SoldierWeapon.rifle()
	var base: float = SoldierCombat.hit_chance(rifle, 0.0, 0.0, Soldier.Stance.STAND, 0.0, false)
	check_eq(base, SoldierRules.RIFLE_HIT_NEAR, "point blank, standing, open")
	check_eq(SoldierCombat.hit_chance(rifle, rifle.range_m, 0.0, Soldier.Stance.STAND, 0.0, false), SoldierRules.RIFLE_HIT_FAR, "at max range")
	check_eq(SoldierCombat.hit_chance(rifle, rifle.range_m + 1.0, 0.0, Soldier.Stance.STAND, 0.0, false), 0.0, "out of range")
	check(SoldierCombat.hit_chance(rifle, 0.0, 100.0, Soldier.Stance.STAND, 0.0, false) < base, "suppressed shooter")
	check(SoldierCombat.hit_chance(rifle, 0.0, 0.0, Soldier.Stance.PRONE, 0.0, false) < base, "prone target")
	check(SoldierCombat.hit_chance(rifle, 0.0, 0.0, Soldier.Stance.STAND, 0.5, false) < base, "covered target")
	check(SoldierCombat.hit_chance(rifle, 0.0, 0.0, Soldier.Stance.STAND, 0.0, true) < base, "moving target")


func test_rifles_barely_scratch_vehicles() -> void:
	check_eq(SoldierCombat.damage(SoldierWeapon.rifle(), true), SoldierRules.RIFLE_DAMAGE * SoldierRules.VEHICLE_ARMOR, "rifle vs vehicle")
	check_eq(SoldierCombat.damage(SoldierWeapon.rifle(), false), SoldierRules.RIFLE_DAMAGE, "rifle vs soldier")


func test_squads_in_range_and_sight_exchange_fire() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 7)
	var a: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(250.0, 200.0), 9, true, true)
	var b: Squad = w.add_squad(GameMap.Side.ENEMY, Vector2(400.0, 200.0), 9, true, true)
	SquadsTest.run(w, 10.0)
	check(a.in_contact and b.in_contact, "both see each other")
	SquadsTest.run(w, 30.0)
	check(w.shots_fired > 0, "shots fired")
	check(_total_hp(a) < 9 * SoldierRules.SOLDIER_HP, "player squad hurt")
	check(_total_hp(b) < 9 * SoldierRules.SOLDIER_HP, "enemy squad hurt")


func test_squads_out_of_range_hold_fire() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 7)
	w.add_squad(GameMap.Side.PLAYER, Vector2(50.0, 200.0), 9, true, true)
	w.add_squad(GameMap.Side.ENEMY, Vector2(750.0, 200.0), 9, true, true)
	SquadsTest.run(w, 20.0)
	check_eq(w.shots_fired, 0, "700 m apart, no shots")


func test_buildings_in_between_block_sight() -> void:
	var rows: Array[String] = []
	for y: int in 20:
		rows.append("...............#........................")
	var w: SoldierWorld = SoldierWorld.new(map_from_rows(rows), 7)
	var a: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(200.0, 200.0), 9, true, true)
	w.add_squad(GameMap.Side.ENEMY, Vector2(420.0, 200.0), 9, true, true)
	SquadsTest.run(w, 20.0)
	check(not a.in_contact, "no contact through a wall")
	check_eq(w.shots_fired, 0, "no shots through a wall")


func test_suppressed_soldier_goes_prone_and_gets_up_when_it_wears_off() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(200.0, 200.0), 3, false, false)
	var s: Soldier = sq.soldiers[1]
	w.suppress(s, 90.0)
	w.step()
	check_eq(s.stance, Soldier.Stance.PRONE, "pinned soldier hits the dirt")
	SquadsTest.run(w, 10.0)
	check(s.suppression < SoldierRules.PRONE_AT, "suppression wore off: %.0f" % s.suppression)
	check_eq(s.stance, Soldier.Stance.STAND, "back up")


func test_fire_suppresses_the_target_squad() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 11)
	w.add_squad(GameMap.Side.PLAYER, Vector2(250.0, 200.0), 9, true, true)
	var b: Squad = w.add_squad(GameMap.Side.ENEMY, Vector2(450.0, 200.0), 9, true, true)
	var most: float = 0.0
	for i: int in 20 * SoldierRules.TICK_RATE:
		w.step()
		for s: Soldier in b.soldiers:
			most = maxf(most, s.suppression)
	check(most >= SoldierRules.PRONE_AT, "someone in the target squad was pinned (peak %.0f)" % most)


func test_squad_under_fire_takes_nearby_cover() -> void:
	var in_cover: int = 0
	var up: int = 0
	# Over three fights: who falls on the way there is luck.
	for seed_value: int in [4, 5, 6]:
		var map: GameMap = SquadsTest.open_map()
		# A trench line 2 cells (40 m) south of where the squad stops.
		for x: int in range(8, 16):
			map.works[map.index_of(Vector2i(x, 12))] = Works.Type.TRENCH
		var w: SoldierWorld = SoldierWorld.new(map, seed_value)
		var a: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(240.0, 210.0), 9, true, true)
		w.add_squad(GameMap.Side.ENEMY, Vector2(480.0, 210.0), 9, true, true)
		SquadsTest.run(w, 25.0)
		for s: Soldier in a.soldiers:
			if s.state == Soldier.State.OK:
				up += 1
				in_cover += 1 if s.cover >= SoldierRules.COVER_TRENCH else 0
	check(up >= 12 and in_cover * 3 >= up * 2, "most of those up are in the trench (%d of %d)" % [in_cover, up])


func test_cover_field_values_from_terrain_and_works() -> void:
	var map: GameMap = map_from_rows(["f..#..", "......"])
	map.works[map.index_of(Vector2i(5, 1))] = Works.Type.TRENCH
	var c: CoverField = CoverField.new(map)
	check_eq(c.cover_at_cell(Vector2i(1, 1)), 0.0, "open ground")
	check(is_equal_approx(c.cover_at_cell(Vector2i(0, 0)), SoldierRules.COVER_FOREST), "forest")
	check(is_equal_approx(c.cover_at_cell(Vector2i(4, 0)), SoldierRules.COVER_BESIDE_BUILDING), "next to a building")
	check(is_equal_approx(c.cover_at_cell(Vector2i(5, 1)), SoldierRules.COVER_TRENCH), "trench")
	var p: Vector2 = c.best_against(Vector2(70.0, 30.0), 60.0, Vector2(-300.0, 30.0))
	check_eq(map.cell_of_m(p), Vector2i(5, 1), "best cover within 60 m is the trench")
	check_eq(c.best_against(Vector2(10.0, 30.0), 10.0, Vector2(-300.0, 30.0)), Vector2(10.0, 30.0), "no cover in reach: stay")
