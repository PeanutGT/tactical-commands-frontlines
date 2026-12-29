extends SceneTree
## One picture of the headquarters' models beside a soldier, vehicles and a
## house as the match draws them, each with the size of the real thing (not
## headless):
##   godot --path . --resolution 1920x1080 --script res://tools/shot_scale.gd -- --out=<file.png>
## With --landmarks: the unique buildings of 合議城 instead.
## The posts are 5 real metres apart at the scale of the vehicles.

## Cells to a real metre: Soldiers3D.CAR_SCALE / 20 m to a cell.
const K: float = Soldiers3D.CAR_SCALE / 20.0
const GAP: float = 0.75
## [name, model, its width in the picture (cells), real size]
const ROWS: Array[Array] = [
	[["士兵", "man", 1.1, "高 1.8 m（放大 6 倍）"], ["偵察車", "car:scout_car", 1.3, ""], ["裝甲運兵車", "car:apc", 1.7, ""], ["主力戰車", "car:tank", 1.7, ""],
		["指揮座車", "motor", 1.8, "4.6 × 2.2 × 1.8 m"], ["展開式指揮車", "command", 2.9, "9.9 × 4.1 m"], ["參謀帳篷", "staff", 2.8, "9.8 × 6.1 × 3.2 m"]],
	[["民房", "house", 2.0, ""], ["機槍掩體", "nest", 1.0, "直徑 3.8 m"], ["防爆牆", "wall", 0.9, "高 1.37 m"], ["發電機", "power", 1.3, "2.2 × 0.9 × 1.5 m"],
		["衛星天線", "dish", 0.95, "碟面 2.4 m"], ["補給堆", "stores", 1.8, "油桶高 0.9 m"], ["天線塔與通訊車廂", "signals", 1.9, "塔高 15 m"], ["掩體", "bunker", 2.0, "9 × 13 × 4 m"]],
]

const LANDMARKS: Array[Array] = [
	[["士兵", "man", 0.6, ""], ["主力戰車", "car:tank", 1.7, ""], ["民房", "house", 2.0, ""], ["大鐘樓", "mark:belfry_c", 3.0, "高 43 m"],
		["齒輪廠", "mark:gearhall_c", 3.0, ""], ["動力間", "mark:gearpower_c", 3.0, "煙囪高 28 m"]],
	[["主力戰車", "car:tank", 1.7, ""], ["主堡", "mark:keep_c", 3.0, "直徑 18 m"], ["城牆", "mark:rampart_b", 3.0, "高 5.6 m"], ["水閘塔", "mark:lock_a", 2.0, "高 15 m"],
		["車站", "mark:terminus_c", 3.0, "車廂寬 3 m"], ["觀星臺", "mark:observatory_c", 3.0, ""]],
]

var _rows: Array[Array] = ROWS
var _out: String = "user://scale.png"
var _frame: int = 0
var _font: SystemFont = SystemFont.new()
var _paint: ShaderMaterial = ShaderMaterial.new()
var _army: ShaderMaterial = ShaderMaterial.new()
var _cars: ShaderMaterial = Soldiers3D.vehicle_material()


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg == "--landmarks":
			_rows = LANDMARKS
	_font.font_names = PackedStringArray(["Microsoft JhengHei", "Noto Sans CJK TC", "PingFang TC"])
	_font.font_weight = 600
	_paint.shader = Scenery3D.SHADER
	_paint.set_shader_parameter("lean", Vector2.ZERO)
	_paint.set_shader_parameter("map_size", Vector2(100.0, 100.0))
	_army.shader = preload("res://shaders/unit_model.gdshader")
	_stage()
	for r: int in _rows.size():
		_row(_rows[r], r)
	_caption()


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 20:
		return false
	root.get_texture().get_image().save_png(_out)
	print("saved ", _out)
	return true


func _stage() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.86, 0.88, 0.84)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.85, 0.95)
	env.ambient_light_energy = 0.7
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 11.6 if _rows == ROWS else 15.5
	cam.rotation_degrees = Vector3(-28.0, 0.0, 0.0)
	cam.position = cam.basis.z * 40.0 + Vector3(0.0, 0.0 if _rows == ROWS else 2.0, 2.4)
	cam.far = 100.0
	root.add_child(cam)
	cam.make_current()


func _row(row: Array, r: int) -> void:
	var length: float = -GAP
	for item: Array in row:
		length += float(item[2]) + GAP
	var x: float = -length * 0.5
	var z: float = -3.4 + 11.6 * r
	var ground: BoxMesh = BoxMesh.new()
	ground.size = Vector3(21.0, 0.1, 5.4)
	_plain(ground, Vector3(0.0, -0.05, z), Color(0.5, 0.56, 0.38))
	for k: int in 18:
		var post: BoxMesh = BoxMesh.new()
		post.size = Vector3(0.04, 1.0 * K, 0.04)
		_plain(post, Vector3((k - 8.5) * 5.0 * K, 0.5 * K, z + 2.3), Color.WHITE if k % 2 else Color(0.8, 0.2, 0.15))
	for item: Array in row:
		var w: float = item[2]
		var at: Vector3 = Vector3(x + w * 0.5, 0.0, z)
		_model(item[1], at)
		_label(item[0], at + Vector3(0.0, 0.0, 3.15), 30)
		if item[3] != "":
			_label(item[3], at + Vector3(0.0, 0.0, 3.8), 23)
		x += w + GAP


func _model(what: String, at: Vector3) -> void:
	if what == "man":
		_unit(UnitModels.man(UnitModels.Man.values()[0], UnitModels.Pose.STAND), at, Soldiers3D.MAN_SCALE / 20.0)
		return
	if what.begins_with("car:"):
		var car: UnitModels.Car = UnitModels.car(StringName(what.trim_prefix("car:")))
		_unit(car.hull, at, K, true)
		if car.turret != null:
			_unit(car.turret, at + Vector3(car.mount.z, car.mount.y, -car.mount.x) * K, K, true)
		return
	var mi: MeshInstance3D = MeshInstance3D.new()
	if what.begins_with("mark:"):
		var name: String = what.trim_prefix("mark:")
		var marks: Node = Scenery3D.LANDMARK_MODELS.instantiate()
		mi.mesh = (marks.find_child(name, true, false) as MeshInstance3D).mesh
		marks.free()
		# As Scenery3D stretches them to their plots of 2x2, 3x2 and 3x3 cells.
		mi.scale = {"a": Vector3(2.0, Scenery3D.HOUSE_RISE, 2.0), "b": Vector3(1.5, Scenery3D.HOUSE_RISE, 2.0), "c": Vector3(1.5, Scenery3D.BLOCK_RISE, 1.5)}[name.right(1)]
		mi.material_override = _paint
	elif what == "house":
		var all: Node = (load("res://art/models/scenery.glb") as PackedScene).instantiate()
		mi.mesh = (all.find_child("b11_a", true, false) as MeshInstance3D).mesh
		all.free()
		mi.scale = Vector3.ONE * 2.0
		mi.material_override = _paint
	else:
		mi.mesh = Hq3D.mesh_of(what)
		mi.material_override = Hq3D.painted(_paint, 0, Color(0.3, 0.7, 1.0))
	mi.position = at
	root.add_child(mi)


## The unit shader takes its side from the instance, so even one is a batch.
func _unit(mesh: Mesh, at: Vector3, k: float, car: bool = false) -> void:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * k), at))
	mm.set_instance_color(0, Color.WHITE)
	mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 0.0) if car else Color(Soldiers3D.SIDE_COLORS[0], 0.0))
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = _cars if car else _army
	root.add_child(node)


func _label(text: String, at: Vector3, size: int) -> void:
	var l: Label3D = Label3D.new()
	l.text = text
	l.font = _font
	l.font_size = size
	l.pixel_size = 0.0105
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = Color(0.1, 0.12, 0.1)
	l.outline_size = 0
	l.position = at
	root.add_child(l)


func _plain(mesh: Mesh, at: Vector3, c: Color) -> void:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	root.add_child(mi)


func _caption() -> void:
	_label("標竿每根高 1 m、相隔 5 m（除士兵外，全部放大 4.4 倍）", Vector3(0.0, 0.0, 13.6), 28)
