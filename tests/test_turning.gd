extends TestCase
## Men, turrets and machine guns turn at a limited speed and fire only once
## they point at their target.

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


## A lone rifleman facing east with an enemy 100 m behind him.
func _back_turned() -> SoldierWorld:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	w.add_squad(P, Vector2(400.0, 200.0), 1, false, false)
	var foe: Squad = w.add_squad(E, Vector2(300.0, 200.0), 1, false, false)
	foe.soldiers[0].hp = 100000.0
	foe.soldiers[0].cooldown = 100.0
	return w


func test_a_man_turns_round_before_he_fires() -> void:
	var w: SoldierWorld = _back_turned()
	var s: Soldier = w.squads[0].soldiers[0]
	var seen_at: int = -1
	var last: Vector2 = s.facing
	for i: int in 100:
		w.step()
		check(s.facing.dot(last) >= SoldierRules.MAN_TURN.x - 0.0001, "at most one tick's turn: %s to %s" % [last, s.facing])
		last = s.facing
		if seen_at < 0 and s.aim != Vector2.ZERO:
			seen_at = i
		if w.shots_fired > 0:
			check(s.facing.dot(Vector2.LEFT) >= SoldierRules.HAND_AIM_DOT, "looks at him: %s" % s.facing)
			check(i - seen_at >= 14, "half a turn takes most of a second, %d ticks" % (i - seen_at))
			return
	check(false, "never fired")


func test_a_man_looks_where_he_walks() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var sq: Squad = w.add_squad(P, Vector2(400.0, 200.0), 1, false, false)
	w.order_move(sq, Vector2(100.0, 200.0))
	SquadsTest.run(w, 5.0)
	check(sq.soldiers[0].facing.x < -0.95, "west: %s" % sq.soldiers[0].facing)


func test_a_machine_gun_swings_round_before_it_fires() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var v: CombatVehicle = w.add_section(P, Vector2(400.0, 200.0), &"tank")[0]
	v.weapon.ammo = 0
	var foe: Squad = w.add_squad(E, Vector2(300.0, 200.0), 1, false, false)
	foe.soldiers[0].hp = 100000.0
	var rounds: int = v.mg.ammo
	for i: int in 100:
		w.step()
		if v.mg.ammo < rounds:
			var way: Vector2 = (foe.soldiers[0].ground_pos() - v.ground_pos()).normalized()
			check(v.mg_way.dot(way) >= SoldierRules.HAND_AIM_DOT, "points at him: %s" % v.mg_way)
			check(i >= 20, "had to come round, %d ticks" % i)
			return
	check(false, "never fired")


func test_drawn_turn_goes_the_short_way() -> void:
	var last: Dictionary[int, Vector2] = {7: Vector2.from_angle(3.0)}
	var way: Vector2 = Soldiers3D._swing(last, 7, Vector2.from_angle(-3.0), 0.5)
	check(way.dot(Vector2.LEFT) > 0.999, "half way, through west: %s" % way)
	check_eq(Soldiers3D._swing(last, 7, Vector2.UP, 1.0), Vector2.UP, "exact without gliding")
