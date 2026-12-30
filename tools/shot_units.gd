extends SceneTree
## Pictures of every soldier and vehicle model as the match draws them, from
## the game's camera angle and from low down (not headless):
##   godot --path . --resolution 1600x1000 --script res://tools/shot_units.gd -- --out=<folder> [--far] [--close] [--only=tank,apc]

var _out: String = "user://units"
var _far: bool = false
var _close: bool = false
var _only: PackedStringArray = PackedStringArray()
var _frame: int = 0
var _cam: Camera3D = Camera3D.new()
var _paint: ShaderMaterial = ShaderMaterial.new()


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=").split(",")
		elif arg == "--close":
			_close = true
		elif arg == "--far":
			_far = true
	DirAccess.make_dir_recursive_absolute(_out)
	_paint.shader = preload("res://shaders/unit_model.gdshader")
	_car_paint = Soldiers3D.vehicle_material()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.56, 0.38)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.85, 0.95)
	env.ambient_light_energy = 0.7
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	root.add_child(sun)
	var ground: PlaneMesh = PlaneMesh.new()
	ground.size = Vector2(300.0, 300.0)
	var grass: StandardMaterial3D = StandardMaterial3D.new()
	grass.albedo_color = Color(0.36, 0.42, 0.25)
	ground.material = grass
	var floor_node: MeshInstance3D = MeshInstance3D.new()
	floor_node.mesh = ground
	root.add_child(floor_node)
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.far = 400.0
	root.add_child(_cam)
	_cam.make_current()
	_cars()
	_men()


var _car_paint: ShaderMaterial


## Vehicles four to a row, in turn blue and red.
func _cars() -> void:
	var i: int = 0
	for id: StringName in UnitModels.CARS:
		if not _only.is_empty() and not _only.has(id):
			continue
		var c: UnitModels.Car = UnitModels.close_car(id) if _close else UnitModels.car(id, _far)
		var at: Transform3D = Transform3D(Basis(Vector3.UP, 0.5 if i % 2 else 0.9), Vector3((i % 5) * 9.5 - 19.0, 0.0, (i / 5) * 10.0 - 10.0))
		_put(c.hull, at, i % 2, true)
		if c.turret != null:
			_put(c.turret, at * Transform3D(Basis(Vector3.UP, 0.3), c.mount), i % 2, true)
		i += 1


## Soldiers on a stage of their own, a column a kind and a row a pose.
func _men() -> void:
	for kind: int in UnitModels.Man.size():
		for pose: int in UnitModels.Pose.size():
			_put(UnitModels.man(kind, pose, _far), Transform3D(Basis(Vector3.UP, 0.6), Vector3(100.0 + kind * 2.0 - 6.0, 0.0, pose * 2.6 - 2.6)), kind % 2)


func _put(mesh: Mesh, at: Transform3D, side: int, car: bool = false) -> void:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, at)
	mm.set_instance_color(0, Color.WHITE)
	mm.set_instance_custom_data(0, Color(0.1, 0.1, 0.5, side) if car else Color(Soldiers3D.SIDE_COLORS[side], 0.0))
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = _car_paint if car else _paint
	root.add_child(node)


func _look(at: Vector3, pitch: float, size: float) -> void:
	_cam.size = size
	_cam.rotation_degrees = Vector3(-pitch, 0.0, 0.0)
	_cam.position = at + _cam.basis.z * 100.0


func _process(_delta: float) -> bool:
	_frame += 1
	var cars_at: Vector3 = Vector3(0.0, 0.0, 0.0) if _only.is_empty() else Vector3(-14.0, 0.0, -10.0)
	var wide: float = 32.0 if _only.is_empty() else 13.0
	match _frame:
		1:
			_look(cars_at, 75.0, wide)
		20:
			_save("cars_top")
			_look(cars_at, 32.0, wide)
		30:
			_save("cars_low")
			_look(Vector3(100.0, 0.0, 0.0), 75.0, 9.0)
		40:
			_save("men_top")
			_look(Vector3(100.0, 0.6, 0.0), 32.0, 9.0)
		50:
			_save("men_low")
			return true
	return false


func _save(file: String) -> void:
	root.get_texture().get_image().save_png(_out.path_join(file + ".png"))
