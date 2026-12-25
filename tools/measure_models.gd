extends SceneTree
## Sizes of every model as the game draws it on a map, in metres of the map
## and at the vehicles' enlargement (Soldiers3D.CAR_SCALE), so that the last
## column can be held against the real thing:
##   godot --headless --path . --script res://tools/measure_models.gd -- [--map=hegu]
## A line is: name, how many, drawn length x width x height, the same / 4.4
## (soldiers / 6). For the scenery it is the middle one by height of all drawn.

const LEVEL: float = Soldiers3D.CAR_SCALE

func _initialize() -> void:
	var id: String = "hegu"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			id = arg.trim_prefix("--map=")
	var map: GameMap = MapLoader.load_map("res://maps/%s" % id)
	var mpc: float = map.config.meters_per_cell
	print("%s: %.0f m to a cell" % [id, mpc])
	print("-- soldiers, vehicles")
	var units: Node = (load("res://art/models/units.glb") as PackedScene).instantiate()
	for n: Node in units.find_children("*", "MeshInstance3D", true, false):
		var s: String = str(n.name)
		if s.ends_with("_far") or (s.begins_with("man_") and not s.contains("rifle")):
			continue
		var k: float = Soldiers3D.MAN_SCALE if s.begins_with("man_") else Soldiers3D.CAR_SCALE
		var b: Vector3 = (n as MeshInstance3D).mesh.get_aabb().size
		_line(s, 1, Vector3(b.z, b.y, b.x) * k, k)
	units.free()
	var field: HeightField = HeightField.new(map)
	var scenery: Scenery3D = Scenery3D.new()
	root.add_child(scenery)
	scenery.setup(map, field)
	print("-- scenery")
	var by: Dictionary[String, Array] = {}
	for b: Scenery3D.Batch in scenery.batches:
		var model: String = str(b.node.name).rsplit("_", true, 2)[0]
		for i: int in b.count:
			var box: Vector3 = b.near.get_aabb().size
			var basis: Basis = b.basis(i)
			if not by.has(model):
				by[model] = []
			by[model].append(Vector3(box.x * basis.x.length(), box.y * basis.y.length(), box.z * basis.z.length()) * mpc)
	var names: Array = by.keys()
	names.sort()
	for model: String in names:
		var all: Array = by[model]
		all.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y < b.y)
		_line(model, all.size(), all[all.size() / 2], LEVEL)
	print("-- works (Works3D)")
	var k: float = map.std_cells(1.0)
	for model: String in ["mg_nest", "obs_post", "wire"]:
		_line(model, 1, Scenery3D.mesh_of(model).get_aabb().size * mpc * Vector3(1.0 if model == "wire" else k, k, k), LEVEL)
	print("-- objects (Objects3D)")
	for object: StringName in Objects3D.MODEL_OF:
		_line(str(object), 1, Objects3D.mesh_of(object).get_aabb().size * mpc * k, LEVEL)
	print("-- headquarters (Hq3D)")
	for model: String in Hq3D.NAMES:
		_line(model, 1, Hq3D.mesh_of(model).get_aabb().size * mpc * (1.0 if model.begins_with("bunker") else k), LEVEL)
	quit()


func _line(title: String, count: int, size: Vector3, k: float) -> void:
	print("%-20s %6d  drawn %5.1f x %5.1f x %5.1f h   real %5.2f x %5.2f x %5.2f h" % [title, count, size.x, size.z, size.y, size.x / k, size.z / k, size.y / k])
