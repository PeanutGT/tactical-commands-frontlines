extends "res://tools/shot_scale.gd"
## Every kind of model beside a soldier and a tank, each as large as a match on
## a map of 30 m cells draws it (tools/measure_models.gd has the sizes), and
## those that are off again at the size they should have (not headless):
##   godot --path . --resolution 1920x1080 --script res://tools/shot_lineup.gd -- --out=<file.png>
## One unit is 20 m of the map. The posts are 5 real metres apart, 1 m high.

## [name, model, note, drawn size in map metres (length, height, width) or
## one factor on the model as made]
const LINES: Array[Array] = [
	[["士兵", "man", "1.9 m", 1.0], ["主力戰車", "car:tank", "6.8 × 3.7 m", 1.0], ["補給卡車", "car:supply_truck", "6.0 × 2.6 m", 1.0],
		["野戰營地", "obj:obj_camp", "帳篷 3.4 × 2.4 m", 1.0], ["反坦克炮", "obj:obj_at_gun", "炮長 5.9 m", 1.0], ["野戰醫院", "obj:obj_hospital", "帳篷 5.6 × 4.2 m", 1.0], ["通訊站", "obj:obj_comm", "天線 8 m", 1.0]],
	[["士兵", "man", "", 1.0], ["總部座車 現在", "hq:motor", "6.9 m", 1.5], ["建議", "hq:motor", "4.6 m", 1.0], ["機槍陣地 現在", "sc:mg_nest", "寬 5.2 m", 1.5], ["建議", "sc:mg_nest", "寬 3.5 m", 1.0],
		["觀測哨 現在", "sc:obs_post", "高 7.7 m", 1.5], ["建議", "sc:obs_post", "高 5.1 m", 1.0], ["民用車 現在", "sc:car_a", "3.5 m", Vector3(15.2, 5.6, 6.7)], ["建議", "sc:car_a", "4.5 m", Vector3(19.8, 7.3, 8.7)],
		["鐵絲網 現在", "sc:wire", "高 1.9 m", 1.5], ["建議", "sc:wire", "高 1.2 m", Vector3(30.3, 5.5, 4.2)]],
	[["士兵", "man", "", 1.0], ["民房", "sc:b11_a", "高 9 m", Vector3(49.8, 40.0, 44.0)], ["闊葉樹", "sc:broad_a", "高 7.5 m", Vector3(28.2, 33.2, 27.0)], ["針葉樹", "sc:pine_a", "高 9.5 m", Vector3(20.6, 42.0, 19.2)],
		["樹籬", "sc:hedge_long", "高 2.4 m", Vector3(24.4, 10.5, 5.1)], ["矮牆", "sc:low_wall", "高 1.2 m", Vector3(13.4, 5.3, 1.6)], ["圍籬", "sc:fence", "高 1.3 m", Vector3(13.5, 5.8, 0.6)],
		["沙包", "sc:sandbag", "高 1.0 m", Vector3(7.5, 4.4, 2.9)], ["木箱", "sc:crates_a", "高 1.2 m", Vector3(4.9, 5.1, 4.7)], ["油桶", "sc:fuel", "高 0.9 m", Vector3(5.6, 4.1, 4.7)], ["乾草捆", "sc:hay", "高 1.3 m", Vector3(4.5, 5.8, 8.7)], ["岩石", "sc:rock_a", "高 1.6 m", Vector3(11.2, 6.8, 7.0)]],
]
const WIDE: float = 26.0
const ROW_Z: float = 10.4


func _row(_row_of: Array, r: int) -> void:
	if r > 0:
		return
	for n: int in LINES.size():
		_line(LINES[n], ROW_Z * (n - 1))
	var cam: Camera3D = root.find_children("*", "Camera3D", true, false)[0]
	cam.size = 16.4
	cam.position = cam.basis.z * 40.0 + Vector3(0.0, 0.0, 1.0)


func _line(items: Array, z: float) -> void:
	var ground: BoxMesh = BoxMesh.new()
	ground.size = Vector3(WIDE + 2.0, 0.1, 4.6)
	_plain(ground, Vector3(0.0, -0.05, z), Color(0.5, 0.56, 0.38))
	for k: int in 24:
		var post: BoxMesh = BoxMesh.new()
		post.size = Vector3(0.05, K, 0.05)
		_plain(post, Vector3((k - 11.5) * 5.0 * K, 0.5 * K, z + 2.1), Color.WHITE if k % 2 else Color(0.8, 0.2, 0.15))
	var meshes: Array[MeshInstance3D] = []
	var widths: PackedFloat32Array = PackedFloat32Array()
	var sum: float = 0.0
	for item: Array in items:
		var mi: MeshInstance3D = _made(item[1], item[3])
		var w: float = {"man": 0.6, "car:tank": 1.8, "car:supply_truck": 1.5}.get(item[1], 0.0)
		if mi != null:
			w = mi.mesh.get_aabb().size.x * mi.scale.x
		w = maxf(w, 1.25)
		meshes.append(mi)
		widths.append(w)
		sum += w
	var gap: float = (WIDE - sum) / (items.size() - 1)
	var x: float = -WIDE * 0.5
	for n: int in items.size():
		var at: Vector3 = Vector3(x + widths[n] * 0.5, 0.0, z)
		if meshes[n] == null:
			_model(items[n][1], at)
		else:
			meshes[n].position = at
			root.add_child(meshes[n])
		_label(items[n][0], at + Vector3(0.0, 0.0, 3.0), 36)
		_label(items[n][2], at + Vector3(0.0, 0.0, 4.0), 29)
		x += widths[n] + gap


## Null for soldiers and vehicles, which are batches.
func _made(what: String, size: Variant) -> MeshInstance3D:
	var part: PackedStringArray = what.split(":")
	if part[0] == "man" or part[0] == "car":
		return null
	var mi: MeshInstance3D = MeshInstance3D.new()
	match part[0]:
		"obj": mi.mesh = Objects3D.mesh_of(StringName(part[1]))
		"hq": mi.mesh = Hq3D.mesh_of(part[1])
		_: mi.mesh = Scenery3D.mesh_of(part[1])
	mi.material_override = _paint if part[0] == "sc" else Hq3D.painted(_paint, 0, Color(0.3, 0.7, 1.0))
	if part[0] == "obj":
		mi.rotation.y = PI  # fronts are -z
	mi.scale = Vector3.ONE * float(size) if size is float else (size as Vector3) / 20.0 / mi.mesh.get_aabb().size
	return mi


func _caption() -> void:
	_label("標竿每根高 1 m、相隔 5 m；數字是換算回真實的尺寸（士兵放大 6 倍，其他以車輛的 4.4 倍換算）", Vector3(0.0, 0.0, 16.2), 32)
