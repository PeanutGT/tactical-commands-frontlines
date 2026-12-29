extends SceneTree
## Every animation of the foot soldiers side by side (ManModels), to look at.
## A picture, or a film with --write-movie (not headless):
##   godot --path . --resolution 1600x900 --fixed-fps 30 --write-movie <out>.avi --script res://tools/film_men.gd -- [--seconds=8] [--clips=stand_fire,crouch_aim] [--far] [--kind=launcher] [--pitch=30] [--wide=9] [--turn=0.7]
##   ... -- --lineup=stand_ready,stand_fire     (all kinds beside each other, a row for each)
##   ... -- --compare     (the model without a skeleton beside the new one, turning)
##   ... -- --shot=<out>.png [--at=0.3]     (all clips that many seconds in)

const PER_ROW: int = 6
const GAP: Vector2 = Vector2(2.5, 4.6)

const NAMES: Dictionary[StringName, String] = {
	&"stand_run": "跑步", &"crouch_run": "彎腰跑", &"prone_run": "匍匐前進", &"stand_fire": "站姿射擊", &"crouch_fire": "跪姿射擊",
	&"prone_fire": "臥姿射擊", &"stand_reload": "換彈匣", &"go_prone": "臥倒", &"dig": "挖掘", &"stand_hit": "中彈", &"crouch_hit": "跪姿中彈",
	&"stand_advance": "舉槍前進", &"stand_advance_fire": "邊走邊射擊", &"crouch_advance": "彎腰舉槍前進", &"crouch_advance_fire": "彎腰邊走邊射",
	&"die_back": "向後倒下", &"die_front": "向前倒下", &"wounded": "負傷", &"stand_ready": "待命", &"stand_aim": "瞄準",
}

var _seconds: float = 8.0
var _only: PackedStringArray = PackedStringArray()
var _far: bool = false
var _kind: UnitModels.Man = UnitModels.Man.RIFLE

var _pitch: float = 30.0
var _wide: float = 0.0
var _turn: float = 0.7
const KINDS: Array[String] = ["步槍兵", "班長", "機槍手", "醫護兵", "火箭筒手", "狙擊手"]

var _lineup: PackedStringArray = PackedStringArray()
var _shot: String = ""
var _compare: bool = false
var _turning: Array[MultiMesh] = []
var _at: float = 0.0
var _t: float = 0.0
var _frame: int = 0
var _shown: Array[ManModels.Clip] = []
var _mms: Array[MultiMesh] = []


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var v: String = arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--seconds": _seconds = float(v)
			"--clips": _only = v.split(",")
			"--far": _far = true
			"--kind": _kind = UnitModels.Man.keys().find(v.to_upper()) as UnitModels.Man
			"--compare": _compare = true
			"--pitch": _pitch = float(v)
			"--wide": _wide = float(v)
			"--turn": _turn = float(v)
			"--lineup": _lineup = v.split(",")
			"--shot": _shot = v
			"--at": _at = float(v)
	root.msaa_3d = Viewport.MSAA_4X
	var env: WorldEnvironment = UnitPreview.make_environment(Color(0.42, 0.48, 0.32))
	root.add_child(env)
	root.add_child(UnitPreview.make_sun())
	var t0: int = Time.get_ticks_usec()
	var all: Array[ManModels.Clip] = ManModels.clips()
	print("models and animations ready in %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	for what: String in _lineup:
		for k: int in KINDS.size():
			_shown.append(ManMotion.clip_of(ManMotion.STANCES.find(what.get_slice("_", 0)), StringName(what.substr(what.find("_") + 1)), k as UnitModels.Man))
	for c: ManModels.Clip in all:
		if not _compare and _lineup.is_empty() and (_only.is_empty() or _only.has(c.name)):
			_shown.append(c)
			print("%-14s rows %d..%d, %.2f s%s" % [c.name, c.first, c.first + c.frames - 1, c.seconds, ", loops" if c.loops else ""])
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(80.0, 80.0)
	var grass: StandardMaterial3D = StandardMaterial3D.new()
	grass.albedo_color = Color(0.36, 0.42, 0.25)
	plane.material = grass
	ground.mesh = plane
	root.add_child(ground)
	if _compare:
		_put_pair()
	var rows: int = ceili(float(_shown.size()) / PER_ROW)
	var cols: int = mini(PER_ROW, _shown.size())
	for i: int in _shown.size():
		_put(i, Vector3((i % PER_ROW - (cols - 1) * 0.5) * GAP.x, 0.0, (i / PER_ROW - (rows - 1) * 0.5) * GAP.y))
	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = _wide if _wide > 0.0 else (5.2 if _compare else cols * GAP.x + 0.6)
	cam.rotation_degrees.x = -_pitch
	cam.position = Vector3(0.0, 0.7, 0.0) + cam.basis.z * 50.0
	root.add_child(cam)
	cam.make_current()
	_pose()


func _put_pair() -> void:
	var old: MultiMesh = _stand(UnitModels.man(_kind, UnitModels.Pose.STAND, _far), Vector3(-1.1, 0.0, 0.0), null)
	old.set_instance_custom_data(0, Color(Soldiers3D.SIDE_COLORS[0], 0.0))
	_turning = [old, _stand(ManModels.mesh(_kind, _far), Vector3(1.1, 0.0, 0.0), ManModels.material())]


func _put(i: int, at: Vector3) -> void:
	_mms.append(_stand(ManModels.mesh(_kind if _lineup.is_empty() else (i % KINDS.size()) as UnitModels.Man, _far), at, ManModels.material()))
	var label: Label3D = Label3D.new()
	label.text = NAMES.get(_shown[i].name, _shown[i].name) if _lineup.is_empty() else KINDS[i % KINDS.size()]
	label.font_size = 64
	label.pixel_size = 0.004
	label.position = at + Vector3(0.0, 0.02, 1.3)
	label.rotation_degrees.x = -_pitch
	label.no_depth_test = true
	root.add_child(label)


func _stand(mesh: ArrayMesh, at: Vector3, paint: Material) -> MultiMesh:
	if paint == null:
		paint = ShaderMaterial.new()
		(paint as ShaderMaterial).shader = preload("res://shaders/unit_model.gdshader")
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, _turn), at))
	mm.set_instance_color(0, Color.WHITE)
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = paint
	node.custom_aabb = AABB(Vector3(-50, -5, -50), Vector3(100, 10, 100))
	root.add_child(node)
	return mm


## One-shot clips play again after a moment.
func _pose() -> void:
	for i: int in _turning.size():
		_turning[i].set_instance_transform(0, Transform3D(Basis(Vector3.UP, _turn + _t * 1.1), _turning[i].get_instance_transform(0).origin))
	if _compare:
		_turning[1].set_instance_custom_data(0, ManModels.custom_of(0, ManModels.clip(&"stand_ready").row(_t)))
	for i: int in _shown.size():
		var c: ManModels.Clip = _shown[i]
		var t: float = _t if c.loops or _shot != "" else fmod(_t, c.seconds + 0.6)
		_mms[i].set_instance_custom_data(0, ManModels.custom_of((i / PER_ROW) % 2, c.row(t)))


func _process(delta: float) -> bool:
	_frame += 1
	_t = _at if _shot != "" else _t + delta
	_pose()
	if _shot != "":
		if _frame == 12:
			root.get_texture().get_image().save_png(_shot)
		return _frame > 12
	return _t > _seconds
