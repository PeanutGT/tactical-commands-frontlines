extends TestCase
## SpatialHash: bucketed neighbour queries in metres.


func _hash(points: PackedVector2Array) -> SpatialHash:
	var h: SpatialHash = SpatialHash.new(Vector2(1000.0, 500.0), 25.0)
	h.build(points)
	return h


func test_empty_hash_finds_nothing() -> void:
	var h: SpatialHash = _hash(PackedVector2Array())
	var out: PackedInt32Array = PackedInt32Array()
	h.query(Vector2(100.0, 100.0), 50.0, out)
	check_eq(out.size(), 0, "no points")


func test_query_returns_only_points_within_radius() -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(100.0, 100.0), Vector2(130.0, 100.0), Vector2(160.0, 100.0), Vector2(900.0, 400.0)])
	var h: SpatialHash = _hash(pts)
	var out: PackedInt32Array = PackedInt32Array()
	h.query(Vector2(100.0, 100.0), 40.0, out)
	out.sort()
	check_eq(out, PackedInt32Array([0, 1]), "within 40 m of (100,100)")


func test_radius_boundary_is_inclusive() -> void:
	var h: SpatialHash = _hash(PackedVector2Array([Vector2(0.0, 0.0), Vector2(50.0, 0.0)]))
	var out: PackedInt32Array = PackedInt32Array()
	h.query(Vector2(0.0, 0.0), 50.0, out)
	check_eq(out.size(), 2, "point exactly 50 m away counts")


func test_points_outside_the_world_are_clamped_not_lost() -> void:
	var h: SpatialHash = _hash(PackedVector2Array([Vector2(-5.0, -5.0), Vector2(1005.0, 505.0)]))
	var out: PackedInt32Array = PackedInt32Array()
	h.query(Vector2(0.0, 0.0), 10.0, out)
	check_eq(out, PackedInt32Array([0]), "edge point found")
	out.clear()
	h.query(Vector2(1000.0, 500.0), 10.0, out)
	check_eq(out, PackedInt32Array([1]), "far edge point found")


func test_skipped_points_are_left_out() -> void:
	var h: SpatialHash = SpatialHash.new(Vector2(1000.0, 500.0), 25.0)
	var skip: PackedByteArray = PackedByteArray([0, 1])
	h.build(PackedVector2Array([Vector2(10.0, 10.0), Vector2(12.0, 10.0)]), skip)
	var out: PackedInt32Array = PackedInt32Array()
	h.query(Vector2(10.0, 10.0), 10.0, out)
	check_eq(out, PackedInt32Array([0]), "skipped point 1 left out")


func test_rebuild_forgets_old_points() -> void:
	var h: SpatialHash = _hash(PackedVector2Array([Vector2(10.0, 10.0)]))
	h.build(PackedVector2Array([Vector2(800.0, 300.0)]))
	var out: PackedInt32Array = PackedInt32Array()
	h.query(Vector2(10.0, 10.0), 30.0, out)
	check_eq(out.size(), 0, "old point gone")
