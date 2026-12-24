extends TestCase
## How soldiers and vehicles shoot: on the move, up and down hill, each man
## with his own line of fire, at whoever is still a danger
## (docs/unit_sim_research.md, slice 2).

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


func _chance(shooter_moving: bool, up: int) -> float:
	return SoldierCombat.hit_chance(SoldierWeapon.rifle(), 100.0, 0.0, Soldier.Stance.STAND, 0.0, false, 1.0, 1.0, shooter_moving, up)


func test_firing_on_the_move_misses_more() -> void:
	check(is_equal_approx(_chance(true, 0), _chance(false, 0) * 0.5), "half as likely to hit while walking")


func test_high_ground_helps_and_low_ground_hurts() -> void:
	check(is_equal_approx(_chance(false, 1), _chance(false, 0) * 1.2), "one level up: +20 %")
	check(is_equal_approx(_chance(false, 5), _chance(false, 0) * 1.4), "counts two levels at most")
	check(is_equal_approx(_chance(false, -1), _chance(false, 0) * 0.8), "shooting uphill: -20 %")


func test_high_ground_reaches_further() -> void:
	var map: GameMap = SquadsTest.open_map()
	for y: int in 20:
		for x: int in 10:
			map.elevation[y * 40 + x] = 1
	var w: SoldierWorld = SoldierWorld.new(map, 3)
	var up: Squad = w.add_squad(P, Vector2(190.0, 200.0), 1, false, false)
	var down: Squad = w.add_squad(E, Vector2(505.0, 200.0), 1, false, false)
	SquadsTest.run(w, 2.0)
	check(up.in_contact, "315 m: within the high man's 320 m")
	check(not down.in_contact, "but not within the low man's 300 m")


## A man whose own line is blocked holds his fire though his squad is in
## contact.
func test_each_soldier_needs_his_own_line_of_fire() -> void:
	var rows: Array[String] = []
	for y: int in 20:
		rows.append(".".repeat(40))
	rows[14] = "...........####........................."
	var w: SoldierWorld = SoldierWorld.new(map_from_rows(rows), 3)
	var a: Squad = w.add_squad(P, Vector2(210.0, 210.0), 2, false, false)
	var b: Squad = w.add_squad(E, Vector2(390.0, 210.0), 1, false, false)
	b.soldiers[0].hp = 100000.0
	a.offsets[1] = Vector2(0.0, 0.0)
	var blind: Soldier = a.soldiers[1]
	for i: int in 100:
		blind.pos = Vector3(210.0, 290.0, 0.0)
		b.soldiers[0].pos = Vector3(390.0, 290.0, 0.0)
		a.contact_squads = [b] as Array[Squad]
		a.in_contact = true
		blind.cooldown = 0.0
		blind.weapon.arm(50)
		w.step()
	check_eq(blind.weapon.ammo, 50, "never fires through the buildings")


func test_soldiers_shoot_the_man_still_firing_before_the_one_lying_low() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 3)
	var a: Squad = w.add_squad(P, Vector2(210.0, 200.0), 1, false, false)
	var b: Squad = w.add_squad(E, Vector2(330.0, 200.0), 2, false, false)
	b.soldiers[0].pos = Vector3(330.0, 200.0, 0.0)
	b.soldiers[1].pos = Vector3(345.0, 215.0, 0.0)
	b.soldiers[0].suppression = 100.0
	b.soldiers[0].stance = Soldier.Stance.PRONE
	check_eq(w.pick_target(a.soldiers[0], [b] as Array[Squad]), b.soldiers[1], "the one who can still shoot back")
	b.soldiers[1].pos = Vector3(480.0, 200.0, 0.0)
	check_eq(w.pick_target(a.soldiers[0], [b] as Array[Squad]), b.soldiers[0], "unless he is much further away")
