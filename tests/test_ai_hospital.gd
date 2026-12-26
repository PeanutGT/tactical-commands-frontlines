extends TestCase
## The AI's hurt squads go to its field hospital and come back (AiHospital).

const E: int = GameMap.Side.ENEMY
const ROWS: Array[String] = [
	"pp..............................................hh",
	"pp..............................................hh",
	"hh..............................................ee",
	"hh..............................................ee",
	"................................................ee",
	"................................................ee",
	"..................................................",
]


## A squad of E under its general at x 24, a hospital at x 34, 200 m behind it.
func _setup(health: float) -> Array:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 60
	var sim: Simulation = Simulation.new(map, 3)
	check_eq(sim.setup_army(E, [&"cen_wujiu", &"helan_ce", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"], PackedInt32Array([30, 5, 5, 5, 5])), Army.Setup.OK, "line-up")
	var sq: Squad = sim.field_card(&"infantry", E, Vector2i(24, 3), 0) as Squad
	for s: Soldier in sq.soldiers:
		s.hp = SoldierRules.SOLDIER_HP * health
	ObjectWorks.finish(sim, ObjectWorks.place(sim, E, &"obj_hospital", Vector2i(34, 3)))
	return [sim, AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 4), sq]


func _run(h: Array, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		h[0].step()
		if h[0].tick % Simulation.TICK_RATE == 0:
			h[1].hospital.update({} as Dictionary[int, bool])


func test_a_hurt_squad_is_treated_and_goes_back_to_its_general() -> void:
	var h: Array = _setup(0.4)
	_run(h, 6.0)
	check(h[1].hospital.sent.has(h[2].id), "on its way")
	_run(h, 100.0)
	check(AiHospital.health(h[2]) >= AiHospital.WELL, "well again: %.2f" % AiHospital.health(h[2]))
	check(h[1].hospital.sent.is_empty() and h[0].armies[E].under_general(h[2].id), "back under its general")


func test_a_fit_squad_stays_where_it_is() -> void:
	var h: Array = _setup(0.8)
	_run(h, 10.0)
	check(h[1].hospital.sent.is_empty(), "nobody sent")


func test_nobody_goes_once_the_hospital_is_gone() -> void:
	var h: Array = _setup(0.4)
	_run(h, 6.0)
	ObjectWorks.built(h[0], E, &"obj_hospital")[0].hp = 0.0
	_run(h, 5.0)
	check(h[1].hospital.sent.is_empty() and h[0].armies[E].under_general(h[2].id), "released")
