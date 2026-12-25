extends TestCase
## Headquarters in the 3D view (Hq3D): every facility has its models, stands
## on exactly the cells it blocks, belongs to the right side, and is wrecked
## as the HQ's health falls.

const MAPS: Array[String] = ["hegu", "hewan", "hecheng", "hecheng192", "gaotai"]


func _view(map: GameMap) -> Hq3D:
	var v: Hq3D = Hq3D.new()
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = Scenery3D.SHADER
	v.setup(map, HeightField.new(map), StylePack.dev(), paint)
	return v


func test_every_model_exists() -> void:
	check_eq(Hq3D.NAMES.size(), HqSite.Kind.size(), "a model for each kind")
	for n: String in Hq3D.NAMES:
		for state: String in ["", "_hurt"] + (["_ruin", "_mark_0", "_mark_1"] if n.begins_with("bunker") else []):
			check(Hq3D.mesh_of(n + state) != null, "model %s%s" % [n, state])


func test_models_stay_on_the_blocked_cells() -> void:
	for dir: String in MAPS:
		var map: GameMap = MapLoader.load_map("res://maps/" + dir)
		var v: Hq3D = _view(map)
		check_eq(v.posts.size(), 2, "posts on %s" % dir)
		for p: Hq3D.Post in v.posts:
			for share: float in [1.0, 0.2, 0.0]:
				v.show_health(p, share, p.site.center)
				for i: int in p.parts.size():
					var part: MeshInstance3D = p.parts[i]
					var box: AABB = p.root.transform * part.transform * part.mesh.get_aabb()
					var drawn: Rect2 = Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
					var cells: Rect2 = Rect2(p.site.facilities[i].cells)
					# On cells of 30 m one of 1.33 cells blocks one.
					var over: float = 0.08 if i == 0 or map.std_cells(1.0) == 1.0 else 0.22
					check(cells.grow(over).encloses(drawn), "%s at %.1f: %s stays in %s, is %s" % [dir, share, part.name, cells, drawn])
		v.free()


func test_facilities_go_one_by_one_nearest_the_attack_first() -> void:
	check_eq([Hq3D.wrecks_at(1.0, 12), Hq3D.wrecks_at(0.15, 12), Hq3D.wrecks_at(0.0, 12)], [0, 12, 12], "none, all, all")
	check_eq([Hq3D.stage_of(1.0), Hq3D.stage_of(0.3), Hq3D.stage_of(0.0)], [Hq3D.Stage.WHOLE, Hq3D.Stage.HOLED, Hq3D.Stage.RUIN], "the bunker")
	var v: Hq3D = _view(MapLoader.load_map("res://maps/hegu"))
	var p: Hq3D.Post = v.posts[0]
	check(p.pole.visible and not p.smoke[1].emitting, "whole: flag up, no smoke")
	var from: Vector2 = p.site.center + Vector2(40.0, 0.0)
	v.show_health(p, 0.9, from)
	check_eq(p.wrecked.size(), 1, "one wreck")
	var nearest: float = INF
	for i: int in range(1, p.parts.size()):
		nearest = minf(nearest, Vector2(p.site.facilities[i].cells.get_center()).distance_to(from))
	check_eq(Vector2(p.site.facilities[p.wrecked[0]].cells.get_center()).distance_to(from), nearest, "the nearest one")
	check(p.smoke[1].emitting and not p.smoke[2].emitting and not p.smoke[0].emitting, "it burns, the bunker does not")
	v.show_health(p, 0.0, from)
	check_eq(p.wrecked.size(), p.parts.size() - 1, "all wrecked")
	check(not p.pole.visible and not p.mark.visible and p.smoke[0].emitting, "ruin: no flag, no roof panel, smoke")
	v.show_health(p, 1.0, from)
	check(p.pole.visible and p.wrecked.is_empty() and not p.fire[1].emitting and p.parts[1].mesh == Hq3D.mesh_of("staff"), "whole again")
	v.free()


func test_sides_look_different() -> void:
	var v: Hq3D = _view(MapLoader.load_map("res://maps/hegu"))
	var a: ShaderMaterial = v.posts[0].material
	var b: ShaderMaterial = v.posts[1].material
	for key: String in ["side_color", "camo", "blotch"]:
		check(a.get_shader_parameter(key) != b.get_shader_parameter(key), key)
	check(v.posts[0].mark.mesh != v.posts[1].mark.mesh, "sign on the roof")
	v.free()


## Real height in metres x Soldiers3D.CAR_SCALE, as the vehicles beside it.
func test_models_have_real_heights() -> void:
	var cell: float = Soldiers3D.CAR_SCALE / 20.0
	# The mast's own aerial stands on top of its 15 m; the dish rides on its
	# trailer; whip aerials and nets are not counted, so only plain ones here.
	for row: Array in [["signals", 14.9, 16.5], ["dish", 2.2, 3.2], ["nest", 0.8, 1.4], ["wall", 1.37, 1.8], ["power", 1.5, 2.7]]:
		var m: float = Hq3D.mesh_of(row[0]).get_aabb().end.y / cell
		check(m >= row[1] and m <= row[2], "%s is %.2f m high" % [row[0], m])
