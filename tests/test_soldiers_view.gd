extends TestCase
## How the 3D view places soldiers and vehicles.


func test_boxes_are_not_drawn_inside_out() -> void:
	var view: Soldiers3D = Soldiers3D.new()
	view._field = HeightField.new(preload("res://tests/test_squads.gd").open_map())
	for way: Vector2 in [Vector2.RIGHT, Vector2.UP, Vector2(0.6, 0.8)]:
		var t: Transform3D = view._xform(Vector2(200.0, 200.0), way, Vector3(3.0, 2.0, 6.5))
		check(t.basis.determinant() > 0.0, "facing %s shows its outside" % way)
	view.free()
