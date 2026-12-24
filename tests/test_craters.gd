extends TestCase
## Craters3D: where shells leave holes.


func _craters() -> Craters3D:
	var map: GameMap = map_from_rows(["..........", "....~~....", ".........."])
	var c: Craters3D = Craters3D.new()
	c.setup(map, HeightField.new(map))
	return c


func test_holes_stay_on_land() -> void:
	var c: Craters3D = _craters()
	c.add(Vector2(1.5, 1.5), 1.0)
	check_eq(c.count(), 1, "a hole in the field")
	c.add(Vector2(4.5, 1.5), 1.0)
	check_eq(c.count(), 1, "none in the river")
	c.add(Vector2(-3.0, 1.0), 1.0)
	check_eq(c.count(), 1, "none off the map")
	c.free()


func test_holes_on_top_of_each_other_are_one() -> void:
	var c: Craters3D = _craters()
	c.add(Vector2(1.5, 1.5), 1.0)
	c.add(Vector2(1.6, 1.5), 0.5)
	check_eq(c.count(), 1, "the smaller one is lost in it")
	c.add(Vector2(3.0, 1.5), 0.5)
	check_eq(c.count(), 2, "another beside it")
	c.free()


func test_the_oldest_make_room() -> void:
	var c: Craters3D = _craters()
	for i: int in Craters3D.MOST + 50:
		c.add(Vector2(0.2 + 0.02 * i, 0.5), 0.01)
	check_eq(c.count(), Craters3D.MOST, "never more than %d" % Craters3D.MOST)
	c.free()
