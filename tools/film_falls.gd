extends SceneTree
## Men thrown down by shots and blasts (Ragdoll), side by side, to look at.
## A film with --write-movie (not headless), or a picture:
##   godot --path . --resolution 1600x900 --fixed-fps 30 --write-movie <out>.avi --script res://tools/film_falls.gd -- [--rounds=3] [--luck=1] [--kinds]
##   ... -- --shot=<out>.png [--at=2.0]     (that many seconds after the hit)
## With --kinds each of them is another kind of soldier.

const WAIT_SEC: float = 0.6
const ROUND_SEC: float = 3.4
const PER_ROW: int = 4
const GAP: Vector2 = Vector2(4.2, 5.0)
## Name, clip he was in, what hit him (his space; y: how near a blast), his speed.
const CASES: Array[Array] = [
	["正面中彈", &"stand_aim", Vector3(0, 0, -1), 0.0], ["側面中彈", &"stand_aim", Vector3(1, 0, 0), 0.0],
	["跑步中彈", &"stand_run", Vector3(0, 0, -0.5), 1.6], ["跪姿中彈", &"crouch_aim", Vector3(0, 0, -1), 0.0],
	["背後中彈", &"stand_run", Vector3(0, 0, 1), 1.6], ["近處爆炸", &"stand_aim", Vector3(0.3, 1, -1), 0.0],
	["遠一點的爆炸", &"stand_aim", Vector3(1, 0.3, 0.2), 0.0], ["臥姿遇到爆炸", &"prone_aim", Vector3(0.5, 0.8, -1), 0.0]]

var _kinds: bool = false
var _rounds: int = 3
var _luck: int = 1
var _shot: String = ""
var _shot_at: float = 2.0
var _t: float = 0.0
var _frame: int = 0
var _round: int = -1
var _mms: Array[MultiMesh] = []
var _men: Array[Ragdoll] = []


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var v: String = arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--kinds": _kinds = true
			"--rounds": _rounds = int(v)
			"--luck": _luck = int(v)
			"--shot": _shot = v
			"--at": _shot_at = float(v)
	root.msaa_3d = Viewport.MSAA_4X
	root.add_child(UnitPreview.make_environment(Color(0.42, 0.48, 0.32)))
	root.add_child(UnitPreview.make_sun())
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(80.0, 80.0)
	var earth: StandardMaterial3D = StandardMaterial3D.new()
	earth.albedo_color = Color(0.36, 0.42, 0.24)
	plane.material = earth
	ground.mesh = plane
	root.add_child(ground)
	for i: int in CASES.size():
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = ManModels.mesh(_kind(i))
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, 0.6), _spot(i)))
		mm.set_instance_color(0, Color.WHITE)
		mm.custom_aabb = AABB(Vector3(-50, -5, -50), Vector3(100, 20, 100))
		node.multimesh = mm
		node.material_override = ManModels.material()
		root.add_child(node)
		_mms.append(mm)
		var label: Label3D = Label3D.new()
		label.text = CASES[i][0]
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 64
		label.outline_size = 16
		label.pixel_size = 0.0045
		label.position = _spot(i) + Vector3(0.0, 0.35, 2.0)
		root.add_child(label)
	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = PER_ROW * GAP.x - 1.0
	cam.rotation_degrees.x = -40.0
	cam.position = cam.basis.z * 40.0 + Vector3(0.0, 0.0, 0.6)
	root.add_child(cam)
	cam.make_current()


func _kind(i: int) -> UnitModels.Man:
	return ([4, 2, 4, 5, 3, 4, 1, 2][i] if _kinds else 0) as UnitModels.Man


func _clip(i: int) -> ManModels.Clip:
	var name: String = CASES[i][1]
	return ManMotion.clip_of(ManMotion.STANCES.find(name.get_slice("_", 0)), StringName(name.get_slice("_", 1)), _kind(i))


func _spot(i: int) -> Vector3:
	return Vector3((i % PER_ROW - (PER_ROW - 1) * 0.5) * GAP.x, 0.0, (i / PER_ROW - 0.5) * GAP.y)


func _process(delta: float) -> bool:
	_frame += 1
	_t += delta if _shot == "" else 1.0 / 30.0
	var now: int = int(_t / ROUND_SEC)
	var t: float = fmod(_t, ROUND_SEC)
	if now != _round:
		_round = now
		_men.clear()
	if _men.is_empty() and t >= WAIT_SEC:
		for i: int in CASES.size():
			var c: ManModels.Clip = _clip(i)
			_men.append(Ragdoll.start(c.row(t), Vector2.ZERO, Vector3(0, 0, CASES[i][3]), CASES[i][2], _luck + _round * 10 + i))
	for i: int in CASES.size():
		if not _men.is_empty():
			_men[i].step(delta if _shot == "" else 1.0 / 30.0)
		var row: int = _clip(i).row(t) if _men.is_empty() else -1 - _men[i].row
		_mms[i].set_instance_custom_data(0, ManModels.custom_of(1 if i % 2 == 1 else 0, row))
	ManModels.flush()
	if _shot != "" and _t >= WAIT_SEC + _shot_at:
		if _frame % 2 == 0:
			RenderingServer.force_draw()
		root.get_texture().get_image().save_png(_shot)
		return true
	return _round >= _rounds
