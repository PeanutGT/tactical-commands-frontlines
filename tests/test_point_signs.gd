extends TestCase
## What the view shows about points of interest (PointState), and that the
## edge on the ground is the real capture area (PointAreas3D).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROWS: Array[String] = [
	"p..................",
	"p......yyy.........",
	"p......yyy........e",
	"p......yyy........e",
	"p.................e",
]
const CENTRE: Vector2i = Vector2i(8, 2)


func _dummy() -> UnitType:
	var t: UnitType = UnitType.new(&"dummy", "dummy", UnitType.Kind.INFANTRY, 0.0)
	t.max_hp = 10000.0
	return t


func test_state_follows_a_capture() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(ROWS), 9)
	var s: PointState = PointState.of(sim, 0)
	check_eq(s.owner, PointState.NOBODY, "nobody holds it at first")
	check_eq(s.taker, PointState.NOBODY, "nobody takes it at first")
	sim.spawn(_dummy(), P, CENTRE)
	for i: int in Simulation.TICK_RATE * 3:
		sim.step()
	s = PointState.of(sim, 0)
	check_eq(s.taker, P, "being taken")
	check(absf(s.share - 0.6) < 0.001, "3 of 5 s done: %f" % s.share)
	check_eq(s.seconds_left(), 2, "2 s left")
	check(not s.contested, "alone on it")
	sim.spawn(_dummy(), E, CENTRE + Vector2i(1, 1))
	sim.step()
	s = PointState.of(sim, 0)
	check(s.contested, "both sides on it")
	check(absf(s.share - 0.6) < 0.001, "the count shown is paused")


func test_edge_lies_on_the_ground_round_the_capture_radius() -> void:
	var map: GameMap = map_from_rows(ROWS)
	var field: HeightField = HeightField.new(map)
	var points: CapturePoints = CapturePoints.new(map)
	var areas: PointAreas3D = PointAreas3D.new()
	areas.setup(map, field, points.radius_cells)
	check_eq(areas.get_child_count(), 1, "one band per point")
	var mi: MeshInstance3D = areas.get_child(0)
	check_eq((mi.material_override as ShaderMaterial).get_shader_parameter("radius"), points.radius_cells, "real capture radius")
	var box: AABB = mi.mesh.get_aabb()
	check(absf(box.size.x * 0.5 - points.radius_cells - PointAreas3D.OUT) < 0.01, "band reaches past the radius")
	check(box.position.y > 0.0, "above the ground")
	areas.free()
