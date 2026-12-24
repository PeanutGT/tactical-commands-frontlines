extends TestCase
## Fire and movement: a squad ordered on under contact goes forward by
## halves, one shooting while the other moves (docs/unit_sim_research.md,
## slice 4).

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


## A player squad at (150, 200) told to go to `to`, an enemy rifleman at
## (400, 200); nobody dies or is suppressed for long.
func _world(to: Vector2, posture: Squad.Posture = Squad.Posture.AUTO) -> SoldierWorld:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 5)
	var a: Squad = w.add_squad(P, Vector2(150.0, 200.0), 8, false, false)
	w.add_squad(E, Vector2(400.0, 200.0), 1, false, false)
	for s: Soldier in w.soldiers:
		s.hp = 1000000.0
		s.weapon.suppress = 0.0
	a.posture = posture
	w.order_move(a, to)
	return w


func _still(sq: Squad, team: int) -> int:
	var n: int = 0
	for s: Soldier in sq.soldiers:
		if s.slot % 2 == team and not s.moving:
			n += 1
	return n


func test_one_half_holds_while_the_other_moves_and_they_swap() -> void:
	var w: SoldierWorld = _world(Vector2(360.0, 200.0))
	var a: Squad = w.squads[0]
	var seen: Array[int] = [0, 0]
	for i: int in 60 * SoldierRules.TICK_RATE:
		w.step()
		if a.bounding:
			var holding: int = 1 - a.bound_team
			if _still(a, holding) == 4 and _still(a, a.bound_team) <= 1:
				seen[holding] += 1
	check(seen[0] > 40, "team 0 held while team 1 moved: %d ticks" % seen[0])
	check(seen[1] > 40, "team 1 held while team 0 moved: %d ticks" % seen[1])


func test_bounding_squad_still_gets_there() -> void:
	var w: SoldierWorld = _world(Vector2(300.0, 200.0))
	SquadsTest.run(w, 300.0)
	var a: Squad = w.squads[0]
	check(not a.moving and not a.bounding, "arrived")
	check(a.anchor.distance_to(Vector2(300.0, 200.0)) < 1.0, "at the target: %s" % a.anchor)


func test_no_bounds_with_a_posture_set_or_going_away() -> void:
	for c: Array in [[Vector2(360.0, 200.0), Squad.Posture.CROUCH], [Vector2(20.0, 200.0), Squad.Posture.AUTO]]:
		var w: SoldierWorld = _world(c[0], c[1])
		for i: int in 20 * SoldierRules.TICK_RATE:
			w.step()
			check(not w.squads[0].bounding, "no bounds: %s" % str(c))
			if w.squads[0].bounding:
				break


func test_a_few_men_move_together() -> void:
	var w: SoldierWorld = _world(Vector2(360.0, 200.0))
	for k: int in range(3, 8):
		w.kill(w.squads[0].soldiers[k])
	SquadsTest.run(w, 5.0)
	check(w.squads[0].in_contact and not w.squads[0].bounding, "three men are too few to split")
