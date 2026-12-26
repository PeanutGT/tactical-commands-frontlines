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
			_check_mesh(UnitModels.man(kind, pose), 1600, "man %d pose %d" % [kind, pose])
			_check_mesh(UnitModels.man(kind, pose, true), 600, "man %d pose %d far" % [kind, pose])
	for id: StringName in UnitModels.CARS:
		for far: bool in [false, true]:
			var c: UnitModels.Car = UnitModels.car(id, far)
			_check_mesh(c.hull, 700 if far else 3600, "%s hull" % id)
			if c.turret != null:
				_check_mesh(c.turret, 700 if far else 2400, "%s turret" % id)


func test_far_models_match_the_near_ones() -> void:
	for id: StringName in UnitModels.CARS:
		var near: UnitModels.Car = UnitModels.car(id)
		var far: UnitModels.Car = UnitModels.car(id, true)
		check((near.turret == null) == (far.turret == null), "%s has the same parts" % id)
		check(near.mount.is_equal_approx(far.mount), "%s turret sits in the same place" % id)
		var a: Vector3 = near.hull.get_aabb().size
		var b: Vector3 = far.hull.get_aabb().size
		check(Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) < 0.12, "%s keeps its size: %s, %s" % [id, a, b])


func test_walk_cycle_and_side_colour_survive_the_export() -> void:
	var arrays: Array = UnitModels.man(UnitModels.Man.RIFLE, UnitModels.Pose.STAND).surface_get_arrays(0)
	var lo: Vector2 = Vector2(INF, INF)
	var hi: Vector2 = Vector2(-INF, -INF)
	for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array:
		lo = lo.min(uv)
		hi = hi.max(uv)
	check(lo.distance_to(Vector2(-1.0, -1.0)) < 0.01, "camouflage and one leg: %s" % lo)
	check(hi.distance_to(Vector2(1.0, 1.0)) < 0.01, "side's colour and the other leg: %s" % hi)


## Triangles within `most`, and wound (clockwise) the way their normal points.
func _check_mesh(mesh: ArrayMesh, most: int, what: String) -> void:
	var a: Array = mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var at: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	check(at.size() / 3 <= most, "%s: %d triangles" % [what, at.size() / 3])
	var bad: int = 0
	for i: int in range(0, at.size(), 3):
		var out: Vector3 = (v[at[i + 2]] - v[at[i]]).cross(v[at[i + 1]] - v[at[i]])
		# Slivers turn over when the import rounds their corners.
		if out.length() > 1e-4 and out.normalized().dot(n[at[i]]) <= 0.0:
			bad += 1
	check_eq(bad, 0, "%s: triangles inside out" % what)


func test_only_what_the_camera_shows_is_drawn() -> void:
	var map: GameMap = preload("res://tests/test_squads.gd").open_map()
	var w: SoldierWorld = SoldierWorld.new(map, 1)
	w.add_squad(GameMap.Side.PLAYER, Vector2(100.0, 100.0))
	w.add_squad(GameMap.Side.PLAYER, Vector2(300.0, 200.0))
	var view: Soldiers3D = Soldiers3D.new()
	view.setup(w, HeightField.new(map))
	var all: int = view.drawn()
	var mpc: float = map.config.meters_per_cell
	view.seen = Rect2(0.0, 0.0, 200.0 / mpc, 300.0 / mpc)
	view.refresh()
	check_eq(view.drawn() * 2, all, "one squad of two is on the screen")
	view.seen = Rect2()
	view.refresh()
	check_eq(view.drawn(), all, "no limit: everyone")
	view.free()
	w.dispose()


func test_groups_sorted_out_at_once_match_one_by_one() -> void:
	var w: SoldierWorld = SoldierWorld.new(preload("res://tests/test_squads.gd").open_map(), 1)
	var a: Army = Army.create(GameMap.Side.PLAYER, Army.default_lineup(GeneralCatalog.shared()), 200, GeneralCatalog.shared())
	for i: int in 5:
		a.assign(w.add_squad(GameMap.Side.PLAYER, Vector2(100.0 + 40.0 * i, 100.0)), i % 3 - 1, 0, w.group_units())
	w.add_squad(GameMap.Side.ENEMY, Vector2(400.0, 400.0))
	var groups: Array[Array] = a.by_group(w.group_units())
	check_eq(groups.size(), a.group_count(), "an entry a general")
	for g: int in a.group_count():
		check(groups[g] == a.members(g, w.group_units()), "group %d" % g)
	check_eq(groups[0].size(), 2, "two squads under the first")
	w.dispose()
