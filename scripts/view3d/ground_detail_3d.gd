class_name GroundDetail3D
extends Node3D
## Small growth and stones that finish the ground close up: reeds in the
## shallows and in marsh, standing grain on CROPS cells, tufts of grass where
## no field is worked, stones on the banks and at the foot of cliffs. Only the
## grain and the marsh stand for a rule, that of their cell; the rest is sparse
## decoration. Left out when the camera is far away.
##
## Nodes made here:
## - GroundDetail3D (Node3D)
##   - one MultiMeshInstance3D per kind and chunk (no shadow, ground_detail.gdshader)

const SHADER: Shader = preload("res://shaders/ground_detail.gdshader")

enum Kind { REED, TUFT, STONE, GRAIN }
## Screen pixels per cell below which a kind is not drawn.
const MIN_PPC: Array[float] = [13.0, 20.0, 20.0, 20.0]
## Reeds grow where the bed lies this far below the bank, in cells.
const REED_DEPTH: Vector2 = Vector2(0.05, 0.17)
const REED_TRIES: int = 14
## Reeds in a marsh cell, and clumps of grain along each side of a crop cell.
const MARSH_REEDS: int = 5
const GRAIN_SIDE: int = 4
## Share of a bank that has reeds: patches of this noise above the level.
const REED_LEVEL: float = -0.08
const TUFT_PCT: int = 55
const STONE_PCT: int = 22

static var _meshes: Array[Mesh] = []

var mat: ShaderMaterial = ShaderMaterial.new()

var _layers: Array[Array] = [[], [], [], []]
var _bufs: Dictionary[Vector3i, PackedFloat32Array] = {}
var _patches: FastNoiseLite = FastNoiseLite.new()


func _init() -> void:
	mat.shader = SHADER
	_patches.seed = 11
	_patches.frequency = 0.09


func build(field: HeightField, map: GameMap) -> void:
	for c: Node in get_children():
		c.queue_free()
	_layers = [[], [], [], []]
	_bufs.clear()
	mat.set_shader_parameter("map_size", Vector2(map.width, map.height))
	var crops: CropFields = CropFields.new(TerrainLayer.ground_types(map), map.width, map.height)
	for i: int in map.terrain.size():
		var c: Vector2i = Vector2i(i % map.width, i / map.width)
		var t: int = map.terrain[i]
		if map.works[i] != Works.Type.NONE or t == Terrain.Type.ROAD or t == Terrain.Type.BRIDGE or t == Terrain.Type.BUILDING:
			continue
		if field.masks.wet[i] == 1:
			_grow_bank(field, c, t)
		elif t == Terrain.Type.PLAIN and not field.masks.is_paved(i):
			_grow_meadow(field, map, c)
		elif t == Terrain.Type.CROPS:
			_grow_grain(field, crops, c)
		elif t == Terrain.Type.MARSH:
			_grow_marsh(field, c)
	if _meshes.is_empty():
		_meshes = [_blades(9, 0.34, 0.05, 0.12, Color(0.20, 0.24, 0.10), Color(0.52, 0.50, 0.27)),
			_blades(6, 0.13, 0.04, 0.09, Color(0.22, 0.27, 0.12), Color(0.46, 0.48, 0.26)), _stone(),
			_blades(10, 0.15, 0.05, 0.17, Color(0.50, 0.40, 0.20), Color(0.60, 0.49, 0.26))]
	for key: Vector3i in _bufs:
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _meshes[key.z]
		mm.instance_count = _bufs[key].size() / 16
		mm.buffer = _bufs[key]
		var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mi.name = "%s_%d_%d" % [str(Kind.keys()[key.z]).to_pascal_case(), key.x, key.y]
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_layers[key.z].append(mi)
	_bufs.clear()


## Follows the camera's zoom (screen pixels per cell).
func set_zoom(ppc: float) -> void:
	for k: int in _layers.size():
		if _layers[k].is_empty() or _layers[k][0].visible == (ppc >= MIN_PPC[k]):
			continue
		for mi: MultiMeshInstance3D in _layers[k]:
			mi.visible = ppc >= MIN_PPC[k]


func count_of(kind: Kind) -> int:
	var n: int = 0
	for mi: MultiMeshInstance3D in _layers[kind]:
		n += mi.multimesh.instance_count
	return n


func _grow_bank(field: HeightField, c: Vector2i, t: int) -> void:
	if t == Terrain.Type.FORD or field.masks.ford[c.y * field.width + c.x] > 0.0:
		return
	for n: int in REED_TRIES:
		var h: int = Scenery.mix(c.x, c.y, 300 + n)
		var p: Vector2 = Vector2(c) + Vector2(h % 101 / 101.0, h / 101 % 103 / 103.0)
		var y: float = field.ground_at(p)
		var deep: float = field.cell_height(c) - y
		if deep < REED_DEPTH.x or deep > REED_DEPTH.y:
			continue
		if _patches.get_noise_2dv(p) > REED_LEVEL:
			_put(Kind.REED, p, y, 0.75 + 0.5 * (h / 7 % 100) / 100.0, h)
		elif h / 13 % 100 < STONE_PCT * 2:
			_put(Kind.STONE, p, y, 0.6 + 0.9 * (h / 7 % 100) / 100.0, h)


func _grow_grain(field: HeightField, crops: CropFields, c: Vector2i) -> void:
	for n: int in GRAIN_SIDE * GRAIN_SIDE:
		var h: int = Scenery.mix(c.x, c.y, 500 + n)
		var off: Vector2 = Vector2(n % GRAIN_SIDE, n / GRAIN_SIDE) + Vector2(h % 101 / 101.0, h / 101 % 103 / 103.0)
		var p: Vector2 = Vector2(c) + off / GRAIN_SIDE
		if crops.depth(crops.field_at[c.y * field.width + c.x], p) < 0.0:
			continue
		_put(Kind.GRAIN, p, field.ground_at(p), 0.85 + 0.3 * (h / 7 % 100) / 100.0, h)


func _grow_marsh(field: HeightField, c: Vector2i) -> void:
	for n: int in MARSH_REEDS:
		var h: int = Scenery.mix(c.x, c.y, 600 + n)
		var p: Vector2 = Vector2(c) + Vector2(h % 101 / 101.0, h / 101 % 103 / 103.0)
		_put(Kind.REED, p, field.ground_at(p), 0.55 + 0.5 * (h / 7 % 100) / 100.0, h)


func _grow_meadow(field: HeightField, map: GameMap, c: Vector2i) -> void:
	var h: int = Scenery.mix(c.x, c.y, 400)
	var busy: bool = false
	var cliff: bool = false
	for d: Vector2i in TerrainMesher.EDGE_STEP:
		var n: Vector2i = c + d * 2
		busy = busy or (map.in_bounds(n) and map.terrain_at(n) != Terrain.Type.PLAIN)
		cliff = cliff or (map.in_bounds(c + d) and map.elevation_at(c + d) > map.elevation_at(c))
	var p: Vector2 = Vector2(c) + Vector2(h % 101 / 101.0, h / 101 % 103 / 103.0)
	if cliff and h / 17 % 100 < STONE_PCT * 3:
		_put(Kind.STONE, p, field.ground_at(p), 0.7 + 1.1 * (h / 7 % 100) / 100.0, h)
	elif busy and h / 13 % 100 < TUFT_PCT:
		_put(Kind.TUFT, p, field.ground_at(p), 0.7 + 0.7 * (h / 7 % 100) / 100.0, h)


func _put(kind: Kind, p: Vector2, y: float, size: float, h: int) -> void:
	var k: Vector2i = ViewMath3D.chunk_of(Vector2i(p.floor()))
	var key: Vector3i = Vector3i(k.x, k.y, kind)
	if not _bufs.has(key):
		_bufs[key] = PackedFloat32Array()
	var a: float = h % 628 * 0.01
	var c: float = cos(a) * size
	var s: float = sin(a) * size
	var tone: float = 0.8 + 0.4 * (h / 29 % 100) / 100.0
	_bufs[key].append_array(PackedFloat32Array([c, 0.0, s, p.x, 0.0, size, 0.0, y, -s, 0.0, c, p.y, tone * 1.04, tone, tone * 0.95, 1.0]))


## A clump of `count` blades `tall` high, spread over `radius`.
static func _blades(count: int, tall: float, wide: float, radius: float, root: Color, tip: Color) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n: int in count:
		var a: float = n * 2.4
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
		var foot: Vector3 = out * radius * sqrt((n + 0.5) / count)
		var side: Vector3 = Vector3(-out.z, 0.0, out.x) * wide * 0.5
		var top: Vector3 = foot + out * tall * 0.35 + Vector3.UP * tall * (0.75 + 0.25 * (n % 3) * 0.5)
		for v: Array in [[foot - side, root, 0.0], [top, tip, 1.0], [foot + side, root, 0.0]]:
			st.set_normal(Vector3.UP)
			st.set_color(v[1])
			st.set_uv(Vector2(1.0, v[2]))
			st.add_vertex(v[0])
	return st.commit()


## A boulder: a squashed, lopsided ball of few faces.
static func _stone() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var ring: Array[Vector3] = []
	var cap: Array[Vector3] = []
	for n: int in 6:
		var a: float = n * TAU / 6.0
		var r: float = 0.075 + 0.02 * sin(n * 2.7)
		ring.append(Vector3(cos(a) * r, -0.01, sin(a) * r * 0.8))
		cap.append(Vector3(cos(a + 0.2) * r * 0.62, 0.055 + 0.012 * cos(n * 1.9), sin(a + 0.2) * r * 0.5))
	for n: int in 6:
		var m: int = (n + 1) % 6
		for v: Vector3 in [ring[n], cap[n], cap[m], ring[n], cap[m], ring[m], cap[n], Vector3(0.0, 0.068, 0.0), cap[m]]:
			st.set_color(Color(0.42, 0.40, 0.35))
			st.set_uv(Vector2.ZERO)
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()
