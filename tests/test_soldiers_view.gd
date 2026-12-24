extends TestCase
## How the 3D view places soldiers and vehicles.


func test_boxes_are_not_drawn_inside_out() -> void:
	var view: Soldiers3D = Soldiers3D.new()
	view._field = HeightField.new(preload("res://tests/test_squads.gd").open_map())
	for way: Vector2 in [Vector2.RIGHT, Vector2.UP, Vector2(0.6, 0.8)]:
		var t: Transform3D = view._xform(Vector2(200.0, 200.0), way, 4.0)
		check(t.basis.determinant() > 0.0, "facing %s shows its outside" % way)
	view.free()


func test_every_vehicle_card_has_its_own_model() -> void:
	var seen: Dictionary[ArrayMesh, StringName] = {}
	for id: StringName in UnitType.ids():
		if not Simulation.is_section_card(id):
			continue
		check(UnitModels.has_car(id), "%s has a model" % id)
		var hull: ArrayMesh = UnitModels.car(id).hull
		check(not seen.has(hull), "%s does not share a hull" % id)
		seen[hull] = id


func test_soldiers_look_like_what_they_carry() -> void:
	var w: SoldierWorld = SoldierWorld.new(preload("res://tests/test_squads.gd").open_map(), 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(200.0, 200.0))
	check_eq(UnitModels.man_of(sq.soldiers[0]), UnitModels.Man.LEADER, "slot 0 leads")
	check_eq(UnitModels.man_of(sq.soldiers[1]), UnitModels.Man.MG, "machine gunner")
	check_eq(UnitModels.man_of(sq.soldiers[-1]), UnitModels.Man.MEDIC, "medic")
	check_eq(UnitModels.man_of(sq.soldiers[2]), UnitModels.Man.RIFLE, "rifleman")
	var team: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(300.0, 200.0), 3, false, false, &"javelin")
	SquadLoadout.apply(team)
	check_eq(UnitModels.man_of(team.soldiers[1]), UnitModels.Man.LAUNCHER, "missile team")
	w.dispose()


func test_models_stay_light_and_face_outwards() -> void:
	for kind: int in UnitModels.Man.size():
		for pose: int in UnitModels.Pose.size():
			_check_mesh(UnitModels.man(kind, pose), 400, "man %d pose %d" % [kind, pose])
	for id: StringName in UnitModels.CARS:
		var c: UnitModels.Car = UnitModels.car(id)
		_check_mesh(c.hull, 700, "%s hull" % id)
		if c.turret != null:
			_check_mesh(c.turret, 700, "%s turret" % id)


## Triangles within `most`, and wound (clockwise) the way their normal points.
func _check_mesh(mesh: ArrayMesh, most: int, what: String) -> void:
	var a: Array = mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	check(v.size() / 3 <= most, "%s: %d triangles" % [what, v.size() / 3])
	var bad: int = 0
	for i: int in range(0, v.size(), 3):
		if (v[i + 2] - v[i]).cross(v[i + 1] - v[i]).dot(n[i]) <= 0.0:
			bad += 1
	check_eq(bad, 0, "%s: triangles inside out" % what)
