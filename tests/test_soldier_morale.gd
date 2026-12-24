extends TestCase
## What losses do to a squad: morale, the leader's place, the machine gun
## picked up, and shaken men falling back on their own
## (docs/unit_sim_research.md, slice 5).

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


func _world(size: int = 9, medic: bool = false, mg: bool = true) -> SoldierWorld:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 5)
	w.add_squad(P, Vector2(300.0, 200.0), size, medic, mg)
	return w


func test_a_wounded_man_shakes_the_others_half_as_much_as_a_dead_one() -> void:
	var w: SoldierWorld = _world()
	var men: Array[Soldier] = w.squads[0].soldiers
	w.wound(men[4])
	check_eq(men[2].morale, 94.0, "wounded: -6")
	w.kill(men[4])
	check_eq(men[2].morale, 88.0, "dies of it: -12 in all")
	w.kill(men[5])
	check_eq(men[2].morale, 76.0, "killed outright: -12")


func test_being_pinned_wears_morale_down() -> void:
	var w: SoldierWorld = _world()
	var s: Soldier = w.squads[0].soldiers[3]
	for i: int in 5 * SoldierRules.TICK_RATE:
		s.suppression = 100.0
		w.step()
	check(absf(s.morale - 90.0) < 0.5, "2 a second for 5 s: %.1f" % s.morale)
	check_eq(w.squads[0].soldiers[4].morale, 100.0, "the others are fine")


func test_next_man_takes_over_from_a_fallen_leader() -> void:
	var w: SoldierWorld = _world()
	var sq: Squad = w.squads[0]
	check_eq(sq.leader, sq.soldiers[0], "slot 0 leads")
	w.kill(sq.soldiers[0])
	check(sq.leader == null, "nobody in charge at first")
	check_eq(sq.soldiers[3].morale, 78.0, "losing the leader costs 10 more")
	SquadsTest.run(w, SoldierRules.LEADER_GAP_SEC + 1.0)
	check(sq.leader != null and sq.leader != sq.soldiers[0], "someone took over")
	check(sq.leader.role == Soldier.Role.RIFLE, "a rifleman, not the gunner")


func test_leaderless_squad_does_not_bound() -> void:
	var w: SoldierWorld = _world()
	var foe: Squad = w.add_squad(E, Vector2(450.0, 200.0), 1, false, false)
	foe.soldiers[0].hp = 1000000.0
	foe.soldiers[0].weapon.damage = 0.0
	w.order_move(w.squads[0], Vector2(420.0, 200.0))
	SquadsTest.run(w, 2.0)
	check(w.squads[0].bounding, "goes forward by halves (set-up)")
	w.kill(w.squads[0].soldiers[0])
	w.step()
	check(not w.squads[0].bounding, "not without a leader")


func test_machine_gun_is_picked_up() -> void:
	var w: SoldierWorld = _world()
	var men: Array[Soldier] = w.squads[0].soldiers
	var gun: SoldierWeapon = men[1].weapon
	gun.arm(300)
	gun.ammo = 120
	w.kill(men[1])
	SquadsTest.run(w, 15.0)
	var with_gun: Array[Soldier] = []
	for s: Soldier in men:
		if s.is_ok() and s.weapon == gun:
			with_gun.append(s)
	check_eq(with_gun.size(), 1, "one man carries it on")
	if not with_gun.is_empty():
		check_eq(with_gun[0].role, Soldier.Role.MG, "as the gunner")
		check_eq(gun.ammo, 120, "with the rounds left in it")
	check_eq(men[1].weapon.name, &"rifle", "leaving his rifle")


func test_empty_or_far_gun_is_left() -> void:
	var w: SoldierWorld = _world()
	var men: Array[Soldier] = w.squads[0].soldiers
	men[1].weapon.arm(300)
	men[1].weapon.ammo = 0
	w.kill(men[1])
	SquadsTest.run(w, 15.0)
	check_eq(men[1].weapon.name, &"mg", "no use without rounds")


func test_shaken_man_falls_back_then_rejoins() -> void:
	var w: SoldierWorld = _world(3, false, false)
	var foe: Squad = w.add_squad(E, Vector2(500.0, 200.0), 1, false, false)
	for s: Soldier in w.soldiers:
		s.hp = 1000000.0
	foe.soldiers[0].weapon.suppress = 0.0
	SquadsTest.run(w, 2.0)
	var s: Soldier = w.squads[0].soldiers[1]
	var x0: float = s.pos.x
	s.morale = 10.0
	var ammo: int = 1000
	s.weapon.arm(ammo)
	SquadsTest.run(w, 8.0)
	check(s.pos.x < x0 - 10.0, "away from the enemy: %.0f to %.0f" % [x0, s.pos.x])
	check_eq(s.weapon.ammo, ammo, "and does not shoot")
	SquadsTest.run(w, 40.0)
	check(s.morale >= SoldierRules.MORALE_RALLY, "calms down: %.0f" % s.morale)
	check(s.weapon.ammo < ammo, "and fights again")
	check(absf(s.pos.x - x0) < 15.0, "back with the squad: %.0f" % s.pos.x)
