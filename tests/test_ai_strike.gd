extends TestCase
## Breaking a locked front (AiStrike): when it starts, who goes, that they go
## in together, and what follows a success and a failure.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const SETUP: GDScript = preload("res://tests/test_ai_generals.gd")


## E holds the right point, P the other two; four groups of E, a tank each.
func _front() -> Array:
	var t: TestCase = SETUP.new()
	var sim: Simulation = t.call(&"_sim")
	for i: int in 3:
		var side: int = E if i == 2 else P
		sim.poi_owner[i] = side
		sim.points.owner[i] = side
	sim.map.config.weight_cap = 20
	var centres: Dictionary[int, Vector2] = {}
	var all: Array[int] = []
	for g: int in 4:
		var u: SimUnit = sim.spawn(UnitType.of(&"tank"), E, Vector2i(43 + g * 2, 5))
		sim.armies[E].assign(u, g, sim.tick, sim.group_units())
		# Said to be far from anywhere they could gather.
		centres[g] = Vector2(43 + g * 2, 60)
		all.append(g)
	return [sim, AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 4), all, centres]


func _targets(sim: Simulation) -> Array[Vector2i]:
	return [Vector2i(sim.map.pois[1].center.floor()), Vector2i(sim.map.pois[0].center.floor())]


func _wait(sim: Simulation, sec: float) -> void:
	sim.tick += roundi(sec * Simulation.TICK_RATE)


func _gathering() -> Array:
	var f: Array = _front()
	f[1].strike.orders(f[2], f[3], _targets(f[0]))
	_wait(f[0], AiStrike.LOCK_SEC)
	f.append(f[1].strike.orders(f[2], f[3], _targets(f[0])))
	return f


func test_no_strike_while_the_front_moves() -> void:
	var f: Array = _front()
	var ai: AiPlayer = f[1]
	check(ai.strike.orders(f[2], f[3], _targets(f[0])).is_empty(), "not at the start")
	_wait(f[0], AiStrike.LOCK_SEC - 1.0)
	check(ai.strike.orders(f[2], f[3], _targets(f[0])).is_empty(), "not yet")
	f[0].poi_owner[0] = E
	f[0].poi_owner[1] = E
	_wait(f[0], 2.0)
	check(ai.strike.orders(f[2], f[3], _targets(f[0])).is_empty(), "two points won: the wait starts again")


func test_no_strike_with_a_small_army() -> void:
	var f: Array = _front()
	f[0].map.config.weight_cap = 200
	f[1].strike.orders(f[2], f[3], _targets(f[0]))
	_wait(f[0], AiStrike.LOCK_SEC)
	check(f[1].strike.orders(f[2], f[3], _targets(f[0])).is_empty(), "it waits until it is strong")


func test_a_locked_front_makes_groups_of_every_kind_gather() -> void:
	var f: Array = _gathering()
	var out: Dictionary[int, Array] = f[4]
	check_eq(out.size(), 2, "about half of four groups")
	var cells: Dictionary[Vector2i, bool] = {}
	for g: int in out:
		cells[out[g][1]] = true
	check_eq(cells.size(), 1, "all to one place")
	var at: Vector2 = Vector2(cells.keys()[0])
	var middle: Vector2 = Vector2(_targets(f[0])[0])
	check(at.distance_to(middle) >= 15.0, "short of the target: %s" % at)


func test_they_go_in_together_once_most_are_there() -> void:
	var f: Array = _gathering()
	var s: AiStrike = f[1].strike
	check_eq(s.phase, AiStrike.Phase.GATHER, "nobody is there yet")
	for g: int in f[2]:
		f[3][g] = Vector2(s.gather_at)
	var out: Dictionary[int, Array] = s.orders(f[2], f[3], _targets(f[0]))
	check_eq(s.phase, AiStrike.Phase.STRIKE, "off they go")
	for g: int in out:
		check_eq(out[g][1], _targets(f[0])[0], "group %d at the target" % g)


func test_a_place_taken_leads_on_to_the_next() -> void:
	var f: Array = _gathering()
	var s: AiStrike = f[1].strike
	for g: int in f[2]:
		f[3][g] = Vector2(s.gather_at)
	s.orders(f[2], f[3], _targets(f[0]))
	var left: Array[Vector2i] = [_targets(f[0])[1]]
	var out: Dictionary[int, Array] = s.orders(f[2], f[3], left)
	check_eq(out[s.groups[0]][1], left[0], "straight on")
	check_eq(s.phase, AiStrike.Phase.STRIKE, "without gathering again")


func test_a_strike_that_gets_no_nearer_ends_and_the_next_goes_elsewhere() -> void:
	var f: Array = _gathering()
	var s: AiStrike = f[1].strike
	for g: int in f[2]:
		f[3][g] = Vector2(s.gather_at)
	s.orders(f[2], f[3], _targets(f[0]))
	_wait(f[0], AiStrike.STUCK_SEC + 1.0)
	check(s.orders(f[2], f[3], _targets(f[0])).is_empty(), "called off")
	check(s.orders(f[2], f[3], _targets(f[0])).is_empty(), "and a rest")
	_wait(f[0], AiStrike.REST_SEC)
	s.orders(f[2], f[3], _targets(f[0]))
	check_eq(s.target, _targets(f[0])[1], "the other point this time")


func test_one_group_stays_to_hold_the_place_taken() -> void:
	var f: Array = _gathering()
	var s: AiStrike = f[1].strike
	s.groups = [0, 1, 2] as Array[int]
	for g: int in f[2]:
		f[3][g] = Vector2(s.gather_at)
	s.orders(f[2], f[3], _targets(f[0]))
	f[3][1] = Vector2(s.target)
	var taken: Vector2i = s.target
	var left: Array[Vector2i] = [_targets(f[0])[1]]
	var out: Dictionary[int, Array] = s.orders(f[2], f[3], left)
	check_eq(out[1], [GroupOrder.Kind.DEFEND, taken, true], "the nearest holds it")
	check(not s.groups.has(1) and out[0][1] == left[0], "the others go on")
	check(not s.orders(f[2], f[3], _targets(f[0])).get(1, [0, left[0]])[1] == taken, "lost again: it is free")


func test_the_next_strike_after_a_failure_is_bigger() -> void:
	var f: Array = _gathering()
	var s: AiStrike = f[1].strike
	var first: int = s.groups.size()
	s._end(true)
	_wait(f[0], AiStrike.REST_SEC)
	s.orders(f[2], f[3], _targets(f[0]))
	check_eq([first, s.groups.size()], [2, 3], "one stays at home")
