extends TestCase
## How a vehicle's model sits and moves in the 3D view (VehicleRide).

const HALF: Vector2 = Vector2(15.0, 7.0)
const MPC: float = 20.0


func _field(heights: String) -> HeightField:
	var rows: Array[String] = []
	var hs: Array[String] = []
	for y: int in 6:
		rows.append(".".repeat(heights.length()))
		hs.append(heights)
	return HeightField.new(TestCase.map_from_rows(rows, hs))


func _drive(field: HeightField, from: Vector2, way: Vector2, metres: float, lock: float = 0.0) -> VehicleRide:
	var ride: VehicleRide = VehicleRide.new()
	for i: int in 61:
		ride.update(from + way * metres * i / 60.0, way, HALF, true, lock, 4.4, field, MPC, 1.0 / 30.0)
	return ride


func test_level_ground_keeps_it_level() -> void:
	var ride: VehicleRide = _drive(_field("0000000000"), Vector2(40.0, 60.0), Vector2.RIGHT, 40.0)
	check(ride.slope.length() < 0.001, "no slope: %s" % ride.slope)


func test_nose_goes_up_uphill_and_down_downhill() -> void:
	var field: HeightField = _field("0000011111")
	var up: VehicleRide = _drive(field, Vector2(70.0, 60.0), Vector2.RIGHT, 30.0)
	check(up.slope.x > 0.02, "up: %s" % up.slope)
	check(up.up().x < 0.0, "leans back: %s" % up.up())
	var down: VehicleRide = _drive(field, Vector2(130.0, 60.0), Vector2.LEFT, 30.0)
	check(down.slope.x < -0.02, "down: %s" % down.slope)


func test_leans_sideways_across_a_slope() -> void:
	var ride: VehicleRide = _drive(_field("0000011111"), Vector2(100.0, 40.0), Vector2.DOWN, 30.0)
	check(absf(ride.slope.y) > 0.02 and absf(ride.slope.x) < 0.01, "sideways only: %s" % ride.slope)


func test_tracks_run_against_each_other_when_it_turns_on_the_spot() -> void:
	var ride: VehicleRide = VehicleRide.new()
	var field: HeightField = _field("0000000000")
	var at: Vector2 = Vector2(100.0, 60.0)
	ride.update(at, Vector2.RIGHT, HALF, false, 0.0, 4.4, field, MPC, 0.03)
	ride.update(at, Vector2.RIGHT.rotated(0.05), HALF, false, 0.0, 4.4, field, MPC, 0.03)
	check(ride.left > 0.0 and ride.left < 0.5, "left forward: %s" % ride.left)
	check(ride.right > 0.5, "right backward: %s" % ride.right)


func test_front_wheels_steer_with_the_lock() -> void:
	var ride: VehicleRide = _drive(_field("0000000000"), Vector2(40.0, 60.0), Vector2.RIGHT, 40.0, 1.0)
	check(ride.steer > VehicleRide.STEER_ANGLE * 0.9, "full lock: %s" % ride.steer)
