extends TestCase
## The AI's infantry on the points it defends (AiPosts): into houses that
## cover the point, a trench where there are none, back to the general after.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
## The point is centred (30.5, 5.5); the house (x 24-25) stands 120 m ahead.
const ROWS: Array[String] = [
	"pp..............................................hh",
	"pp..............................................hh",
	"hh..............................................ee",
	"hh..............................................ee",
	"........................##...yyy................ee",
	"........................##...yyy................ee",
	".............................yyy................ee",
	"................................................ee",
	"................................................ee",
	"..................................................",
]
const POINT: Vector2i = Vector2i(30, 5)


## E holds the point with a group of `n` infantry squads on it, on the
## defence; returns [simulation, AI, group, squads].
func _held(n: int, house: bool) -> Array:
	var rows: Array[String] = ROWS.duplicate()
	if not house:
		for y: int in rows.size():
			rows[y] = rows[y].replace("#", ".")
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 60
	var sim: Simulation = Simulation.new(map, 3)
	check_eq(sim.setup_army(E, [&"cen_wujiu", &"helan_ce", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"], PackedInt32Array([30, 5, 5, 5, 5])), Army.Setup.OK, "line-up")
	sim.poi_owner[0] = E
	sim.points.owner[0] = E
	var squads: Array[Squad] = []
	for i: int in n:
		squads.append(sim.field_card(&"infantry", E, POINT + Vector2i(1, i * 2 - 2), 0) as Squad)
	sim.issue(SimCommand.group_order(E, 0, GroupOrder.Kind.DEFEND, POINT))
	return [sim, AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 4), squads]


## Runs the match with only the posts of the AI at work.
func _run(h: Array, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		h[0].step()
		if h[0].tick % Simulation.TICK_RATE == 0:
			h[1].posts.update({} as Dictionary[int, bool])


func _housed(h: Array) -> int:
	return h[2].filter(func(q: Squad) -> bool: return q.housed != null).size()


func test_one_of_two_squads_takes_the_house_that_covers_the_point() -> void:
	var h: Array = _held(2, true)
	_run(h, 90.0)
	check_eq(_housed(h), 1, "one in the house, one at the point")


func test_it_comes_back_when_its_group_goes_elsewhere() -> void:
	var h: Array = _held(2, true)
	_run(h, 90.0)
	h[0].issue(SimCommand.group_order(E, 0, GroupOrder.Kind.ATTACK, Vector2i(10, 5)))
	_run(h, 5.0)
	check_eq(_housed(h), 0, "out again")
	for q: Squad in h[2]:
		check(h[0].armies[E].under_general(q.id), "under its general")


func test_without_a_house_it_digs_a_trench_ahead_of_the_point() -> void:
	var h: Array = _held(2, false)
	_run(h, 150.0)
	var sim: Simulation = h[0]
	var dug: int = 0
	for y: int in sim.map.height:
		for x: int in range(24, 30):
			dug += 1 if sim.map.works_at(Vector2i(x, y)) == Works.Type.TRENCH else 0
	check(dug >= 5, "%d cells of trench towards the enemy" % dug)
	check(h[1].posts.sent.is_empty(), "and goes back to its general")
	check(h[2].all(func(q: Squad) -> bool: return sim.armies[E].under_general(q.id)), "all under their general")


func test_nobody_leaves_a_point_that_is_not_its_own() -> void:
	var h: Array = _held(2, true)
	h[0].poi_owner[0] = P
	h[0].points.owner[0] = P
	h[1].posts.update({} as Dictionary[int, bool])
	check(h[1].posts.sent.is_empty(), "nobody sent")
