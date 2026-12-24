extends TestCase
## Guns that lob their shells: they fire over obstacles at what the side
## sees, standing still, and a miss still lands somewhere
## (docs/unit_sim_research.md, slice 7).

const SightTest = preload("res://tests/test_soldier_sight.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


## A wall of buildings at column 14; the gun at column 10, an enemy squad at
## 20, and (when `spotter`) a player squad at 17 that sees it.
func _match(spotter: bool) -> Simulation:
	var rows: Array[String] = SightTest._open_rows()
	for y: int in rows.size():
		rows[y] = rows[y].substr(0, 14) + "#" + rows[y].substr(15)
	var sim: Simulation = SightTest._sim(rows)
	sim.field_card(&"spg", P, Vector2i(10, 4))
	var foe: Squad = sim.field_card(&"infantry", E, Vector2i(20, 4)) as Squad
	for s: Soldier in foe.soldiers:
		s.hp = 1000000.0
		_mute(s.weapon)
	if spotter:
		var eyes: Squad = sim.field_card(&"infantry", P, Vector2i(17, 4)) as Squad
		for s: Soldier in eyes.soldiers:
			s.hp = 1000000.0
			_mute(s.weapon)
	return sim


## No shots from this one, so that shots_fired counts the howitzer's alone
## (its ammunition will not do: the supply lines refill it).
func _mute(w: SoldierWeapon) -> void:
	w.vs_soldiers = false
	w.vs_vehicles = false


func test_howitzer_fires_over_buildings_at_what_others_see() -> void:
	var sim: Simulation = _match(true)
	SightTest._step(sim, 12.0)
	check(sim.soldier_world.shots_fired > 0, "shells over the houses")


func test_howitzer_is_silent_without_eyes_on_the_target() -> void:
	var sim: Simulation = _match(false)
	SightTest._step(sim, 12.0)
	check_eq(sim.soldier_world.shots_fired, 0, "nobody sees the squad")


func test_howitzer_does_not_fire_on_the_move() -> void:
	var sim: Simulation = _match(true)
	var w: SoldierWorld = sim.soldier_world
	for v: CombatVehicle in w.vehicles:
		w.order_vehicle_move(v, Vector2(30.0, v.pos.y))
	SightTest._step(sim, 6.0)  # turns round and sets off
	var before: int = w.shots_fired
	var ticks: int = 0
	while ticks < 60 * Simulation.TICK_RATE and w.vehicles.all(func(v: CombatVehicle) -> bool: return v.moving):
		sim.step()
		ticks += 1
	check(ticks > 2 * Simulation.TICK_RATE, "drove for %d ticks" % ticks)
	check_eq(w.shots_fired, before, "a gun on the move holds its fire")
	SightTest._step(sim, 12.0)
	check(w.shots_fired > before, "it opens up once halted")


func test_howitzer_leaves_targets_too_close() -> void:
	var gun: SoldierWeapon = SoldierWeapon.from_card(UnitType.of(&"spg").weapon)
	check(gun.indirect, "lobs")
	check_eq(gun.min_range_m, SoldierRules.INDIRECT_MIN_M, "not right next to itself")
	check(not SoldierWeapon.from_card(UnitType.of(&"tank").weapon).indirect, "a tank gun does not")


func test_a_missed_shell_lands_near_the_target() -> void:
	var w: SoldierWorld = SoldierWorld.new(preload("res://tests/test_squads.gd").open_map(), 3)
	var foe: Squad = w.add_squad(E, Vector2(400.0, 200.0), 9, false, false)
	w.step()
	var gun: SoldierWeapon = SoldierWeapon.from_card(UnitType.of(&"spg").weapon)
	gun.hit_near = 0.0
	gun.hit_far = 0.0
	for i: int in 6:
		w.shoot_soldier(gun, UnitMods.new(), Vector2(100.0, 200.0), 0.0, P, foe.soldiers[0])
	for i: int in 100:
		w.rounds.step()
	check_eq(w.rounds.bursts, 6, "all came down")
	var hurt: int = 0
	for s: Soldier in foe.soldiers:
		hurt += 1 if s.hp < SoldierRules.SOLDIER_HP else 0
	check(hurt > 0, "but the blasts reach the squad: %d hurt" % hurt)
