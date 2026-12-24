extends TestCase
## Headquarters in the 3D view (Hq3D): every model is there, a post fills
## exactly the cells the HQ blocks, belongs to the right side, and shows its
## health in stages.


func _view(map: GameMap) -> Hq3D:
	var v: Hq3D = Hq3D.new()
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = Scenery3D.SHADER
	v.setup(map, HeightField.new(map), StylePack.dev(), paint)
	return v


func test_every_model_exists() -> void:
	for l: String in Hq3D.LAYOUTS:
		for part: String in ["_base", "_base_hurt", "_yard", "_yard_hurt", "_mast", "_mast_down", "_mark_0", "_mark_1", "_ruin"]:
			check(Hq3D.mesh_of(l + part) != null, "model %s%s" % [l, part])


func test_wall_stands_on_the_edge_of_the_blocked_cells() -> void:
	for dir: String in ["hegu", "hewan", "hecheng", "hecheng192", "gaotai"]:
		var map: GameMap = MapLoader.load_map("res://maps/" + dir)
		var v: Hq3D = _view(map)
		check_eq(v.posts.size(), 2, "posts on %s" % dir)
		for i: int in v.posts.size():
			var p: Hq3D.Post = v.posts[i]
			var b: Rect2i = map.hqs[i].bounds()
			check_eq(p.side, map.hqs[i].owner, "owner on %s" % dir)
			check_eq(map.hqs[i].cells.size(), b.get_area(), "HQ of %s is a full block" % dir)
			for stage: int in Hq3D.Stage.size():
				v.show_stage(p, stage)
				for part: MeshInstance3D in [p.base, p.yard, p.mast]:
					if not part.visible:
						continue
					var box: AABB = p.root.transform * part.mesh.get_aabb()
					var drawn: Rect2 = Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
					check(Rect2(b).grow(0.03).encloses(drawn), "%s stage %d: %s stays in %s, is %s" % [dir, stage, part.name, b, drawn])
					if part == p.base:
						check(drawn.grow(0.06).encloses(Rect2(b)), "%s stage %d: the wall fills %s, is %s" % [dir, stage, b, drawn])
		v.free()


func test_stages_follow_health() -> void:
	check_eq(Hq3D.stage_of(1.0), Hq3D.Stage.WHOLE, "full health")
	check_eq(Hq3D.stage_of(0.6), Hq3D.Stage.YARD_HIT, "60%")
	check_eq(Hq3D.stage_of(0.2), Hq3D.Stage.BUNKER_HIT, "20%")
	check_eq(Hq3D.stage_of(0.0), Hq3D.Stage.RUIN, "none")


func test_a_ruin_flies_no_flag_and_a_whole_post_does_not_burn() -> void:
	var v: Hq3D = _view(MapLoader.load_map("res://maps/hegu"))
	var p: Hq3D.Post = v.posts[0]
	check(p.pole.visible and not p.smoke.emitting, "whole: flag up, no smoke")
	v.show_stage(p, Hq3D.Stage.RUIN)
	check(not p.pole.visible and not p.mark.visible and p.smoke.emitting, "ruin: no flag, no roof panel, smoke")
	v.show_stage(p, Hq3D.Stage.WHOLE)
	check(p.pole.visible and p.yard.visible and not p.fire.emitting, "whole again")
	v.free()


func test_sides_look_different() -> void:
	var v: Hq3D = _view(MapLoader.load_map("res://maps/hegu"))
	var a: ShaderMaterial = v.posts[0].material
	var b: ShaderMaterial = v.posts[1].material
	for key: String in ["side_color", "camo", "blotch"]:
		check(a.get_shader_parameter(key) != b.get_shader_parameter(key), key)
	check(v.posts[0].mark.mesh != v.posts[1].mark.mesh, "sign on the roof")
	v.free()
