class_name Hq3D
extends Node3D
## Headquarters in the 3D view: a squat concrete bunker on the HQ cells with
## a sandbag wall, an aerial and a flag in the side's colour. The flag comes
## down and the bunker blackens when the HQ is destroyed. Reads only the map
## and the HQ units' health.

const CONCRETE: Color = Color(0.56, 0.55, 0.5)
const ROOF: Color = Color(0.4, 0.4, 0.37)
const SANDBAG: Color = Color(0.6, 0.53, 0.37)
const BURNT: Color = Color(0.13, 0.12, 0.11)
const POLE: Color = Color(0.2, 0.2, 0.2)
## Bunker size as a share of the HQ's cells, and its height, in cells.
const BODY_SHARE: float = 0.62
const BODY_H: float = 0.7
const POLE_H: float = 2.4
const FLAG: Vector2 = Vector2(0.9, 0.55)

var _sim: Simulation
## Side -> [body material, flag node].
var _parts: Dictionary[int, Array] = {}


func setup(map: GameMap, field: HeightField, style: StylePack) -> void:
	for c: Node in get_children():
		c.queue_free()
	_parts.clear()
	for hq: CellGroup in map.hqs:
		var b: Rect2i = hq.bounds()
		var centre: Vector2 = Vector2(b.position) + Vector2(b.size) * 0.5
		var size: Vector2 = Vector2(b.size) * BODY_SHARE
		var y: float = field.ground_at(centre)
		var root: Node3D = Node3D.new()
		root.position = Vector3(centre.x, y, centre.y)
		add_child(root)
		var body_mat: StandardMaterial3D = _mat(CONCRETE)
		_box(root, Vector3(size.x, BODY_H, size.y), Vector3(0, BODY_H * 0.5, 0), body_mat)
		_box(root, Vector3(size.x + 0.3, 0.14, size.y + 0.3), Vector3(0, BODY_H + 0.07, 0), _mat(ROOF))
		# Firing slit on each face.
		var slit: StandardMaterial3D = _mat(Color(0.05, 0.05, 0.05))
		_box(root, Vector3(size.x * 0.6, 0.1, 0.04), Vector3(0, BODY_H * 0.6, size.y * 0.5 + 0.01), slit)
		_box(root, Vector3(size.x * 0.6, 0.1, 0.04), Vector3(0, BODY_H * 0.6, -size.y * 0.5 - 0.01), slit)
		# Sandbag wall around it, open on one side.
		var bags: StandardMaterial3D = _mat(SANDBAG)
		var ring: Vector2 = size * 0.5 + Vector2(0.55, 0.55)
		_box(root, Vector3(ring.x * 2.0, 0.28, 0.25), Vector3(0, 0.14, -ring.y), bags)
		_box(root, Vector3(0.25, 0.28, ring.y * 2.0), Vector3(-ring.x, 0.14, 0), bags)
		_box(root, Vector3(0.25, 0.28, ring.y * 2.0), Vector3(ring.x, 0.14, 0), bags)
		_box(root, Vector3(ring.x * 0.7, 0.28, 0.25), Vector3(-ring.x * 0.65, 0.14, ring.y), bags)
		# Aerial and flag pole on the roof.
		var pole_mat: StandardMaterial3D = _mat(POLE)
		_box(root, Vector3(0.05, POLE_H * 0.6, 0.05), Vector3(size.x * 0.35, BODY_H + POLE_H * 0.3, -size.y * 0.3), pole_mat)
		var pole_at: Vector3 = Vector3(-size.x * 0.3, BODY_H, size.y * 0.25)
		_box(root, Vector3(0.07, POLE_H, 0.07), pole_at + Vector3(0, POLE_H * 0.5, 0), pole_mat)
		var flag_mat: StandardMaterial3D = _mat(style.hq_colors[hq.owner])
		flag_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var mast: Node3D = Node3D.new()
		mast.position = pole_at
		root.add_child(mast)
		var flag: MeshInstance3D = _box(mast, Vector3(FLAG.x, FLAG.y, 0.03), Vector3(FLAG.x * 0.5, POLE_H - FLAG.y * 0.5, 0), flag_mat)
		_parts[hq.owner] = [body_mat, flag]


func start_match(sim: Simulation) -> void:
	_sim = sim


## Turns the flags broadside to a camera turned `yaw`.
func face(yaw: float) -> void:
	for p: Array in _parts.values():
		((p[1] as MeshInstance3D).get_parent() as Node3D).rotation.y = yaw


func _process(_delta: float) -> void:
	if _sim == null:
		return
	for side: int in _parts:
		var h: SimUnit = _sim.hq[side] if side < _sim.hq.size() else null
		var share: float = clampf(h.hp / h.max_hp(), 0.0, 1.0) if h != null else 0.0
		var p: Array = _parts[side]
		(p[0] as StandardMaterial3D).albedo_color = BURNT.lerp(CONCRETE, clampf(share * 1.5, 0.0, 1.0))
		(p[1] as MeshInstance3D).visible = share > 0.0


static func _mat(c: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	return m


static func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi
