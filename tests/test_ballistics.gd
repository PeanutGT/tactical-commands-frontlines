extends TestCase
## Rounds that really fly (RoundFlight, Gunnery): they take time, hit what is
## in their way, glance off or go through armour, and burst into fragments.

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const Kind = CoverObject.Kind


func _world(objects: Array = []) -> SoldierWorld:
	var map: GameMap = SquadsTest.open_map()
	var list: Array[CoverObject] = []
	list.assign(objects)
	map.cover_objects = list
	return SoldierWorld.new(map, 5)


func _man(w: SoldierWorld, at: Vector2, side: int = E) -> Soldier:
	var s: Soldier = w.add_squad(side, at, 1, false, false).soldiers[0]
	s.pos = Vector3(at.x, at.y, 0.0)
	s.hp = 1000000.0
	return s


func _car(w: SoldierWorld, at: Vector2, side: int, facing: Vector2, armor: int = 14) -> CombatVehicle:
	var v: CombatVehicle = w.add_vehicle(side, at, &"tank")
	v.half = Traffic.half_size(&"tank")
	v.armor = armor
	v.max_hp = 1000000.0
	v.hp = v.max_hp
	v.facing = facing
	return v


func _gun(card: StringName, sure: bool = true) -> SoldierWeapon:
	var g: SoldierWeapon = SoldierWeapon.from_card(UnitType.of(card).weapon)
	g.flight = SquadLoadout.FLIGHT.get(card, g.flight)
	if sure:
		g.hit_near = 1.0
		g.hit_far = 1.0
	return g


## Rounds only: nobody walks or thinks. Returns the ticks until all is down.
func _let_fly(w: SoldierWorld, most: int = 400) -> int:
	for i: int in most:
		if w.rounds.flying.is_empty() and w.rounds._due.is_empty():
			return i
		w.rounds.step()
		w.tick += 1
	return most


func _share_hit(w: SoldierWorld, from: Vector2, t: Soldier, shots: int = 3000) -> float:
	var before: int = w.hits
	var gun: SoldierWeapon = SoldierWeapon.rifle()
	for i: int in shots:
		w.shoot_soldier(gun, UnitMods.new(), from, 0.0, 1 - t.side, t)
	_let_fly(w)
	return float(w.hits - before) / shots


func test_spread_gives_the_weapons_own_hit_chance() -> void:
	for p: float in [0.12, 0.3, 0.5, 0.8]:
		check(absf(Gunnery.on_target(Gunnery.spread(p, false), Gunnery.MAN) - p) < 0.005, "man %.2f" % p)
		check(absf(Gunnery.on_target(Gunnery.spread(p, true), Gunnery.CAR) - p) < 0.005, "vehicle %.2f" % p)
	var w: SoldierWorld = _world()
	var got: float = _share_hit(w, Vector2(100.0, 200.0), _man(w, Vector2(400.0, 200.0)))
	check(absf(got - SoldierRules.RIFLE_HIT_FAR) < 0.025, "rifle at 300 m: %.3f" % got)


func test_posture_and_cover_come_from_what_shows() -> void:
	var w: SoldierWorld = _world([CoverObject.make(Kind.LOW_WALL, Vector2(398.0, 200.0), 10.0, 90.0)])
	var from: Vector2 = Vector2(250.0, 200.0)
	var open: Soldier = _man(w, Vector2(398.0, 260.0))
	var covered: Soldier = _man(w, Vector2(399.5, 200.0))
	var across: Vector2 = Vector2(250.0, 260.0)
	var standing: float = _share_hit(w, across, open)
	open.stance = Soldier.Stance.PRONE
	var prone: float = _share_hit(w, across, open)
	var behind: float = _share_hit(w, from, covered)
	var flanked: float = _share_hit(w, Vector2(550.0, 200.0), covered)
	covered.stance = Soldier.Stance.PRONE
	var ducked: float = _share_hit(w, from, covered)
	check(prone < standing * 0.6, "prone %.3f of standing %.3f" % [prone, standing])
	check(behind < standing * 0.6, "behind a wall %.3f" % behind)
	check(ducked < behind * 0.4 and ducked > 0.0, "ducked %.3f" % ducked)
	check(absf(flanked - standing) < 0.05, "from the open side %.3f" % flanked)
	var told: float = Gunnery.hit_chance(SoldierWeapon.rifle(), 149.5, Soldier.Stance.STAND, true)
	check(absf(told - behind) < 0.03, "the AI's table says %.3f" % told)


func test_near_misses_suppress_but_do_not_pin_men_in_cover() -> void:
	var w: SoldierWorld = _world([CoverObject.make(Kind.LOW_WALL, Vector2(300.0, 200.0), 10.0, 90.0)])
	var covered: Soldier = _man(w, Vector2(298.5, 200.0))
	var open: Soldier = _man(w, Vector2(298.5, 280.0))
	for i: int in 40:
		w.shoot_soldier(SoldierWeapon.rifle(), UnitMods.new(), Vector2(450.0, 200.0), 0.0, P, covered)
		w.shoot_soldier(SoldierWeapon.rifle(), UnitMods.new(), Vector2(450.0, 280.0), 0.0, P, open)
	_let_fly(w)
	check(open.suppression >= SoldierRules.PINNED_AT, "in the open: %.0f" % open.suppression)
	check_eq(covered.suppression, RoundFlight.DUCKED_MAX, "behind the wall")
	for i: int in 10:
		w.shoot_soldier(SoldierWeapon.rifle(), UnitMods.new(), Vector2(150.0, 200.0), 0.0, P, covered)
	_let_fly(w)
	check(covered.suppression >= SoldierRules.PINNED_AT, "flanked: %.0f" % covered.suppression)


func test_rounds_take_time_to_arrive() -> void:
	var w: SoldierWorld = _world()
	var t: Soldier = _man(w, Vector2(400.0, 200.0))
	var rifle: SoldierWeapon = SoldierWeapon.rifle()
	rifle.hit_far = 1.0
	rifle.hit_near = 1.0
	w.shoot_soldier(rifle, UnitMods.new(), Vector2(110.0, 200.0), 0.0, P, t)
	check_eq(t.hp, 1000000.0, "still on its way")
	check(_let_fly(w) in range(7, 11), "0.4 s for 290 m")
	check(t.hp < 1000000.0, "then it hits")
	var v: CombatVehicle = _car(w, Vector2(500.0, 200.0), E, Vector2.LEFT)
	w.shoot_vehicle(_gun(&"tank"), UnitMods.new(), Vector2(100.0, 200.0), 0.0, v)
	check(_let_fly(w) in range(8, 11), "a tank round, 0.43 s for 385 m")
	check(v.hp < v.max_hp, "hits")
	var before: float = v.hp
	w.shoot_vehicle(_gun(&"javelin"), UnitMods.new(), Vector2(100.0, 200.0), 0.0, v)
	check(_let_fly(w) > 50, "a missile takes seconds")
	check(v.hp < before, "and hits")


func test_a_missile_follows_its_target_and_comes_down_on_the_roof() -> void:
	var w: SoldierWorld = _world()
	var v: CombatVehicle = _car(w, Vector2(500.0, 200.0), E, Vector2.LEFT, 60)
	var gun: SoldierWeapon = _gun(&"javelin")
	w.shoot_vehicle(gun, UnitMods.new(), Vector2(100.0, 200.0), 0.0, v)
	var top: float = 0.0
	for i: int in 100:
		w.rounds.step()
		v.pos.y += 0.4
		for r: Round in w.rounds.flying:
			top = maxf(top, r.pos.z)
	check(top > 30.0, "climbs: %.0f m" % top)
	check(is_equal_approx(v.max_hp - v.hp, gun.damage * Gunnery.ROOF_DAMAGE), "through the roof though the front is 60 thick: %.0f" % (v.max_hp - v.hp))


func test_a_house_stops_a_tank_round() -> void:
	var rows: Array[String] = []
	for y: int in 20:
		rows.append("...............#........................")
	var w: SoldierWorld = SoldierWorld.new(map_from_rows(rows), 5)
	var v: CombatVehicle = _car(w, Vector2(500.0, 200.0), E, Vector2.LEFT)
	w.shoot_vehicle(_gun(&"tank"), UnitMods.new(), Vector2(100.0, 200.0), 0.0, v)
	_let_fly(w)
	check_eq(v.hp, v.max_hp, "nothing gets through")
	var e: ShotEvent = w.rounds.events[-1]
	check(e.kind == ShotEvent.Kind.DUST and absf(e.at.x - 300.0) < 11.0, "it struck the wall: %s" % e.at)


func test_another_vehicle_in_the_way_takes_the_round() -> void:
	var w: SoldierWorld = _world()
	var v: CombatVehicle = _car(w, Vector2(500.0, 200.0), E, Vector2.LEFT)
	var before: CombatVehicle = _car(w, Vector2(350.0, 200.0), E, Vector2.LEFT)
	w.shoot_vehicle(_gun(&"tank"), UnitMods.new(), Vector2(100.0, 200.0), 0.0, v)
	_let_fly(w)
	check(before.hp < before.max_hp and v.hp == v.max_hp, "the nearer one")


func test_steep_armour_makes_a_shell_glance_off() -> void:
	var w: SoldierWorld = _world()
	var v: CombatVehicle = _car(w, Vector2(400.0, 200.0), E, Vector2(-0.97, 0.243).normalized(), 60)
	var gun: SoldierWeapon = _gun(&"tank")
	gun.pierce = 8
	# Its long side seen at a shallow angle: aim at the flank, not the bow.
	w.rounds.fire_at_vehicle(gun, UnitMods.new(), Vector2(150.0, 200.0), 2.0, P, v, 1.0, 1.0)
	w.rounds.flying[0].vel = Vector3(900.0, 0.0, 0.0)
	w.rounds.flying[0].pos.y = v.pos.y - 8.5
	_let_fly(w)
	check_eq(w.rounds.glanced, 1, "glanced off")
	check_eq(v.hp, v.max_hp, "no harm done")


func test_the_table_agrees_with_what_a_hit_does() -> void:
	var w: SoldierWorld = _world()
	for card: StringName in [&"tank", &"javelin", &"ifv"]:
		for facing: Vector2 in [Vector2.LEFT, Vector2.UP, Vector2.RIGHT]:
			var v: CombatVehicle = _car(w, Vector2(400.0, 200.0), E, facing)
			var from: Vector2 = Vector2(150.0, 200.0)
			var told: float = Gunnery.vehicle_harm(_gun(card), from, v)
			w.shoot_vehicle(_gun(card), UnitMods.new(), from, 0.0, v)
			_let_fly(w)
			check(absf((v.max_hp - v.hp) / told - 1.0) < 0.05, "%s at %s: %.1f, told %.1f" % [card, facing, v.max_hp - v.hp, told])
			w.remove_vehicle(v)


func test_fragments_thin_out_and_walls_and_the_ground_stop_them() -> void:
	var w: SoldierWorld = _world([CoverObject.make(Kind.LOW_WALL, Vector2(300.0, 215.0), 10.0, 0.0)])
	var near: Soldier = _man(w, Vector2(290.0, 200.0))
	var far: Soldier = _man(w, Vector2(330.0, 200.0))
	var flat: Soldier = _man(w, Vector2(300.0, 190.0))
	flat.stance = Soldier.Stance.PRONE
	var walled: Soldier = _man(w, Vector2(300.0, 216.5))
	w._build_hash()
	var gun: SoldierWeapon = _gun(&"spg")
	for i: int in 400:
		var r: Round = w.rounds._round(gun, UnitMods.new(), Vector2(300.0, 200.0), 0.5, P, 1.0)
		w.rounds.burst(r)
	var lost: Callable = func(s: Soldier) -> float: return (1000000.0 - s.hp) / 400.0
	check(lost.call(near) > lost.call(far) * 2.0 and lost.call(far) > 0.0, "10 m: %.0f, 30 m: %.0f" % [lost.call(near), lost.call(far)])
	check(lost.call(flat) < lost.call(near) * 0.8, "lying down: %.0f" % lost.call(flat))
	check(lost.call(walled) < lost.call(near) * 0.6, "behind the wall: %.0f" % lost.call(walled))


func test_friends_are_not_in_the_way() -> void:
	var w: SoldierWorld = _world()
	var friend: Soldier = _man(w, Vector2(200.0, 200.0), P)
	var t: Soldier = _man(w, Vector2(300.0, 200.0))
	w._build_hash()
	_share_hit(w, Vector2(100.0, 200.0), t, 200)
	check_eq(friend.hp, 1000000.0, "untouched")
	check_eq(friend.suppression, 0.0, "and calm")


func test_the_same_seed_gives_the_same_fight() -> void:
	var hashes: Array[int] = []
	for i: int in 2:
		var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 9)
		w.add_squad(P, Vector2(250.0, 200.0), 9, true, true)
		w.add_squad(E, Vector2(420.0, 200.0), 9, true, true)
		_car(w, Vector2(200.0, 260.0), P, Vector2.RIGHT).weapon = _gun(&"tank", false)
		SquadsTest.run(w, 20.0)
		hashes.append(w.state_hash())
	check_eq(hashes[0], hashes[1], "repeatable")


# --- Support cards and card units ------------------------------------------------

func _support_sim() -> Simulation:
	var rows: Array[String] = []
	for y: int in 20:
		rows.append(".".repeat(40))
	var sim: Simulation = Simulation.new(map_from_rows(rows), 5)
	sim.squad_world()
	return sim


func test_a_support_missile_follows_a_driving_tank_and_spares_nobody_near() -> void:
	var sim: Simulation = _support_sim()
	var w: SoldierWorld = sim.squad_world()
	var mine: CombatVehicle = w.add_vehicle(P, Vector2(400, 200), &"tank")
	var foe: CombatVehicle = w.add_vehicle(E, Vector2(435, 200), &"tank")
	mine.armor = 14
	foe.armor = 14
	sim.cross_fire.missile(P, foe.ground_pos(), foe, 250.0, 24, 40.0, 30.0)
	foe.pos += Vector3(30, 0, 0)
	for i: int in 30:
		w.tick += 1
		w.rounds.step()
	check(foe.dead or foe.hp < foe.max_hp * 0.5, "hit where it had got to: %.0f of %.0f" % [foe.hp, foe.max_hp])
	check_eq(w.rounds.bursts, 1, "one bang")
	check(w.rounds.flying.is_empty(), "nothing left in the air")
	sim.cross_fire.missile(P, mine.ground_pos() + Vector2(25, 0), null, 250.0, 24, 40.0, 30.0)
	var hp: float = mine.hp
	for i: int in 30:
		w.tick += 1
		w.rounds.step()
	check(mine.hp < hp, "a support shell beside a friend hurts it too")


func test_a_shell_reaches_a_card_unit_only_when_it_gets_there() -> void:
	var sim: Simulation = _support_sim()
	var w: SoldierWorld = sim.squad_world()
	var got: Array = []
	w.rounds.on_card = func(side: int, strike: Array) -> void: got.append([side, strike])
	var gun: SoldierWeapon = SoldierWeapon.from_card(UnitType.of(&"tank").weapon)
	w.rounds.fire_at_card(gun, UnitMods.new(), Vector2(100, 100), 2.0, P, Vector2(400, 100), [7], 25.0, 1.0)
	check(got.is_empty(), "not at once")
	for i: int in 20:
		w.tick += 1
		w.rounds.step()
	check_eq(got.size(), 1, "it arrives")
	# A wreck across the line takes the next one.
	var wreck: CombatVehicle = w.add_vehicle(E, Vector2(250, 100), &"tank")
	wreck.dead = true
	w.rounds.fire_at_card(gun, UnitMods.new(), Vector2(100, 100), 1.0, P, Vector2(400, 100), [7], 25.0, 1.0)
	for i: int in 20:
		w.tick += 1
		w.rounds.step()
	check_eq(got.size(), 1, "the wreck stopped the second")
	w.rounds.fire_at_card(gun, UnitMods.new(), Vector2(100, 160), 2.0, P, Vector2(400, 160), [], 25.0, 1.0)
	for i: int in 20:
		w.tick += 1
		w.rounds.step()
	check_eq(got.size(), 1, "a miss does nothing")
