extends TestCase
## Wounded soldiers: 30 s for a medic to save them, else they die.

const SquadsTest = preload("res://tests/test_squads.gd")


func test_lethal_damage_wounds_or_kills() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(200.0, 200.0), 9, true, true)
	var wounded: int = 0
	for s: Soldier in sq.soldiers:
		w.damage(s, 1000.0)
		check(s.state != Soldier.State.OK, "down")
		wounded += 1 if s.state == Soldier.State.WOUNDED else 0
	check(wounded > 0 and wounded < 9, "some wounded, some killed outright (%d wounded)" % wounded)


func test_wounded_without_medic_dies_after_30_seconds() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(200.0, 200.0), 5, false, false)
	var s: Soldier = sq.soldiers[2]
	w.wound(s)
	var start: Vector3 = s.pos
	SquadsTest.run(w, SoldierRules.BLEED_OUT_SEC - 0.5)
	check_eq(s.state, Soldier.State.WOUNDED, "still alive at 29.5 s")
	check_eq(s.pos, start, "wounded do not move")
	SquadsTest.run(w, 1.0)
	check_eq(s.state, Soldier.State.DEAD, "dead after 30 s")


func test_medic_saves_wounded_in_time() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(200.0, 200.0), 9, true, true)
	var s: Soldier = sq.soldiers[1]
	w.wound(s)
	SquadsTest.run(w, 15.0)
	check_eq(s.state, Soldier.State.OK, "saved")
	check_eq(s.hp, SoldierRules.REVIVED_HP, "back with some hp")


func test_medic_too_far_away_cannot_make_it() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(100.0, 200.0), 9, true, true)
	var s: Soldier = sq.soldiers[1]
	s.pos = Vector3(780.0, 200.0, 0.0)
	w.wound(s)
	SquadsTest.run(w, SoldierRules.BLEED_OUT_SEC + 1.0)
	check_eq(s.state, Soldier.State.DEAD, "680 m is too far to run in 30 s")


func test_dead_medic_saves_no_one() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(200.0, 200.0), 9, true, true)
	for s: Soldier in sq.soldiers:
		if s.role == Soldier.Role.MEDIC:
			w.kill(s)
	var hurt: Soldier = sq.soldiers[0]
	w.wound(hurt)
	SquadsTest.run(w, SoldierRules.BLEED_OUT_SEC + 1.0)
	check_eq(hurt.state, Soldier.State.DEAD, "no medic, no rescue")
	check_eq(sq.alive_count(), 7, "nine minus medic minus leader")
