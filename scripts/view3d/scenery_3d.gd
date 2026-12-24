class_name Scenery3D
extends Node3D
## Buildings, trees, cover objects, cliff rocks and bridge rails of the 3D
## view, as models (art/models/scenery.glb, made by
## tools/blender/make_scenery.py). One MultiMesh per model and chunk of the
## map, so what is off screen is not drawn. When the camera is far away the
## plain "_lod" model takes over and small things are left out.
##
## Reads the map and, in a match, Scenery (what broke): buildings sink into
## rubble, trees fall over, objects change to their broken model. Soldiers
## and vehicles behind something stay visible: set_units() draws their places
## into a small texture and the shader makes whatever covers them see-through.
##
## Nodes made here:
## - Scenery3D (Node3D)
##   - Batch nodes (MultiMeshInstance3D: material by Family, shadow by zoom)
##   - Dust (CPUParticles3D × DUST_NODES: one-shot, billboard puffs)

const MODELS: PackedScene = preload("res://art/models/scenery.glb")
const SHADER: Shader = preload("res://shaders/scenery.gdshader")

## How things behave (the shader's `event`) and when they are left out.
enum Family { TREE, BUILDING, RUBBLE, OBJECT, SMALL }
const EVENT: Array[int] = [1, 2, 3, 0, 0]
## Screen pixels per cell below which a family is not drawn, and below which
## the plain models are used and small things throw no shadow.
const MIN_PPC: Array[float] = [0.0, 0.0, 0.0, 7.0, 12.0]
const FAR_PPC: float = 24.0

const TREES_NEEDLE: Array[String] = ["pine_a", "pine_b", "pine_c"]
const TREES_LEAF: Array[String] = ["broad_a", "broad_b", "broad_a", "broad_c"]
## Trees on one wood cell, at least and at most.
const TREES_MIN: int = 3
const TREES_MAX: int = 4
## Building models by footprint; the first ones are the most common.
const BUILDINGS_1: Array[String] = ["b11_a", "b11_b", "b11_c", "b11_d", "b11_e", "b11_a", "b11_c", "b11_d"]
const BUILDINGS_2: Array[String] = ["b21_a", "b21_c", "b21_b", "b21_c", "b21_d", "b21_e", "b21_a"]
const BUILDINGS_4: Array[String] = ["b22_e", "b22_a", "b22_c", "b22_e", "b22_b", "b22_a", "b22_e", "b22_c", "b22_d"]
## Models of each CoverObject.Kind, standing and broken ("" = no model), the
## length in metres the model stands for, and its family.
const OBJECTS: Array[Array] = [
	[["low_wall"], "low_wall_broken", 10.0, Family.OBJECT],
	[["ruin_a", "ruin_b"], "ruin_broken", 8.0, Family.OBJECT],
	[["hedge_long"], "hedge_broken", 15.0, Family.OBJECT],
	[["trench_bank"], "trench_bank", 10.0, Family.SMALL],
	[["sandbag"], "sandbag_broken", 4.0, Family.SMALL],
	[["rock_a", "rock_b"], "rock_a", 4.0, Family.SMALL],
	[["log"], "log_broken", 8.0, Family.SMALL],
	[["fence"], "fence_broken", 10.0, Family.SMALL],
	[["crates_a", "crates_b"], "crates_broken", 3.0, Family.SMALL],
	[["fuel"], "fuel_broken", 3.0, Family.SMALL],
	[["hay"], "hay_broken", 3.0, Family.SMALL],
	[["car_a", "car_b"], "car_wreck", 4.5, Family.SMALL],
]
## Hedges up to this long use the short model (6 m).
const SHORT_HEDGE_M: float = 9.0
const SHORT_HEDGE_MODEL_M: float = 6.0
const SHORT_HEDGES: Array[String] = ["hedge_short", "hedge_short_b", "hedge_short_c"]
## Depth of the hedge the models stand for, and how low and high hedges grow
## (times the model's height; only looks, the cover is the same).
const HEDGE_MODEL_DEPTH_M: float = 1.5
const HEDGE_LOW: float = 0.7
const HEDGE_HIGH: float = 1.45
## Share of cliff edges with rocks at their foot.
const CLIFF_ROCKS_PCT: int = 55
## Floats of one instance in a MultiMesh buffer: transform, colour (white:
## without one the Compatibility renderer draws black) and custom data, which
## starts at CUSTOM.
const STRIDE: int = 20
const CUSTOM: int = 16
## Texels per cell of the texture units are drawn into, and how often.
const VEIL_PER_CELL: int = 2
const VEIL_SEC: float = 0.1
const DUST_NODES: int = 10

## One MultiMesh and its instances.
class Batch:
	extends RefCounted
	var node: MultiMeshInstance3D
	var mm: MultiMesh
	var near: Mesh
	var far: Mesh
	var family: Family
	var buf: PackedFloat32Array = PackedFloat32Array()
	var count: int = 0

	func add(xf: Transform3D, custom: Color) -> int:
		var b: Basis = xf.basis
		var o: Vector3 = xf.origin
		buf.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
			1.0, 1.0, 1.0, 1.0, custom.r, custom.g, custom.b, custom.a]))
		count += 1
		return count - 1

	func upload() -> void:
		mm.instance_count = count
		mm.buffer = buf

	func set_custom(i: int, k: int, value: float) -> void:
		buf[i * STRIDE + CUSTOM + k] = value
		var c: int = i * STRIDE + CUSTOM
		mm.set_instance_custom_data(i, Color(buf[c], buf[c + 1], buf[c + 2], buf[c + 3]))

	func place(i: int) -> Vector3:
		return Vector3(buf[i * STRIDE + 3], buf[i * STRIDE + 7], buf[i * STRIDE + 11])

	func basis(i: int) -> Basis:
		var c: int = i * STRIDE
		return Basis(Vector3(buf[c], buf[c + 4], buf[c + 8]), Vector3(buf[c + 1], buf[c + 5], buf[c + 9]), Vector3(buf[c + 2], buf[c + 6], buf[c + 10]))


## Model name -> mesh, shared by every map.
static var _meshes: Dictionary[String, Mesh] = {}

var batches: Array[Batch] = []

var _map: GameMap
var _field: HeightField
var _plan: Scenery
var _live: Scenery
var _by_key: Dictionary[String, Batch] = {}
var _materials: Array[ShaderMaterial] = []
var _clock: float = 0.0
var _ppc: float = 0.0
var _lean: Vector2 = Vector2.ZERO
## Where each building, cover object, wood cell and bridge cell is drawn:
## [batch index, instance] pairs.
var _building_at: Array[PackedInt32Array] = []
var _object_at: Array[PackedInt32Array] = []
var _trees_at: Dictionary[int, PackedInt32Array] = {}
var _rails_at: Dictionary[int, PackedInt32Array] = {}
var _broken_seen: int = 0
## Where the needle woods are.
var _wood_noise: FastNoiseLite = _make_wood_noise()
var _hits_seen: int = 0
## Batches given instances since the last upload.
var _grown: Dictionary[Batch, bool] = {}
var _veil: PackedByteArray = PackedByteArray()
var _veil_img: Image
var _veil_tex: ImageTexture
var _veil_wait: float = 0.0
var _dust: Array[CPUParticles3D] = []
var _dust_next: int = 0


func setup(map: GameMap, field: HeightField) -> void:
	_clear()
	_map = map
	_field = field
	_plan = Scenery.new(map)
	_make_materials()
	for b: int in _plan.buildings.size():
		_add_building(b)
	for i: int in map.terrain.size():
		var c: Vector2i = Vector2i(i % map.width, i / map.width)
		match map.terrain[i]:
			Terrain.Type.FOREST:
				_add_trees(c)
			Terrain.Type.BRIDGE:
				_add_rails(c)
			Terrain.Type.WATER, Terrain.Type.BUILDING:
				pass
			_:
				_add_cliff_rocks(c)
	for k: int in map.cover_objects.size():
		_object_at.append(_add_object(k))
	_upload()
	set_zoom(maxf(_ppc, 1.0))


## Follows `scenery`, the match's own.
func start_match(scenery: Scenery) -> void:
	_live = scenery
	_broken_seen = 0
	_hits_seen = 0


## Fog of war, as the ground has it (null = none).
func set_fog(tex: Texture2D, style: StylePack) -> void:
	for m: ShaderMaterial in _materials:
		FogLayer.set_uniforms(m, tex, style)


## Swaps between full and plain models and leaves small things out as the
## camera (screen pixels per cell) moves away.
func set_zoom(ppc: float) -> void:
	if is_equal_approx(ppc, _ppc) and not batches.is_empty() and batches[-1].node.has_meta(&"zoomed"):
		return
	_ppc = ppc
	for b: Batch in batches:
		_zoom_batch(b)


## Which way what stands in front of units leans over them (CameraRig3D.lean).
func set_lean(lean: Vector2) -> void:
	if lean.is_equal_approx(_lean):
		return
	_lean = lean
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("lean", lean)


func _zoom_batch(b: Batch) -> void:
	var is_far: bool = _ppc < FAR_PPC
	b.node.set_meta(&"zoomed", true)
	b.node.visible = _ppc >= MIN_PPC[b.family]
	var mesh: Mesh = b.far if is_far else b.near
	if b.mm.mesh != mesh:
		b.mm.mesh = mesh
	var small: bool = b.family >= Family.OBJECT
	b.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if small and is_far else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Marks where units are drawn (`men`, `cars`: cells), VEIL_SEC apart.
func set_units(men: PackedVector2Array, cars: PackedVector2Array, delta: float) -> void:
	_veil_wait -= delta
	if _veil_wait > 0.0 or _map == null:
		return
	_veil_wait = VEIL_SEC
	_veil.fill(0)
	for p: Vector2 in men:
		# A little up the screen: the middle of the figure, not his boots.
		_stamp(p + Vector2(0.0, -0.12), 1)
	for p: Vector2 in cars:
		_stamp(p + Vector2(0.0, -0.1), 2)
	_veil_img.set_data(_map.width * VEIL_PER_CELL, _map.height * VEIL_PER_CELL, false, Image.FORMAT_L8, _veil)
	_veil_tex.update(_veil_img)


func _stamp(p: Vector2, r: int) -> void:
	var w: int = _map.width * VEIL_PER_CELL
	var h: int = _map.height * VEIL_PER_CELL
	var lo: Vector2i = Vector2i((p * VEIL_PER_CELL - Vector2.ONE * (r * 0.5)).floor())
	for y: int in range(maxi(0, lo.y), mini(h, lo.y + r + 1)):
		for x: int in range(maxi(0, lo.x), mini(w, lo.x + r + 1)):
			_veil[y * w + x] = 255


func _process(delta: float) -> void:
	_clock += delta
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("clock", _clock)
	if _live != null:
		_follow()


## Shows what broke since the last look.
func _follow() -> void:
	while _broken_seen < _live.broken_log.size():
		_break_object(_live.broken_log[_broken_seen])
		_broken_seen += 1
	while _hits_seen < _live.hit_log.size():
		var c: Vector2i = _live.hit_log[_hits_seen]
		_hits_seen += 1
		var i: int = _map.index_of(c)
		if _trees_at.has(i):
			_fell(i, c)
		elif _live.building_at[i] >= 0:
			_hurt_building(_live.building_at[i])
	_upload()


func _break_object(k: int) -> void:
	var o: CoverObject = _map.cover_objects[k]
	var spec: Array = OBJECTS[o.kind]
	var at: PackedInt32Array = _object_at[k]
	for n: int in range(0, at.size(), 2):
		var b: Batch = batches[at[n]]
		b.set_custom(at[n + 1], 3, 1.0)
		if n == 0:
			var xf: Transform3D = _object_xform(o, o.pos / _map.config.meters_per_cell, o.length_m / float(spec[2]))
			_place(spec[1], spec[3], xf, _number(o), 0.0)
			_puff(xf.origin, 0.5 if o.length_m > 6.0 else 0.35)


func _fell(i: int, c: Vector2i) -> void:
	var at: PackedInt32Array = _trees_at[i]
	for n: int in range(0, at.size(), 2):
		var b: Batch = batches[at[n]]
		# Not all at once.
		b.set_custom(at[n + 1], 0, _clock + 0.12 * (n / 2))
		_place("stump", Family.SMALL, Transform3D(Basis.IDENTITY, b.place(at[n + 1])), 0.0, 0.0)
	_trees_at.erase(i)
	_puff(Vector3(c.x + 0.5, _field.ground_at(Vector2(c) + Vector2(0.5, 0.5)), c.y + 0.5), 0.5)


func _hurt_building(k: int) -> void:
	var at: PackedInt32Array = _building_at[k]
	var b: Batch = batches[at[0]]
	var live: Scenery.Building = _live.buildings[k]
	b.set_custom(at[1], 1, 1.0 - live.hp / live.max_hp)
	if not live.fallen or b.buf[at[1] * STRIDE + CUSTOM] >= 0.0:
		return
	b.set_custom(at[1], 0, _clock)
	var s: Vector2i = live.rect.size
	var model: String = "w22_a" if s.x * s.y == 4 else ("w21_a" if s.x * s.y == 2 else ("w11_a" if k % 2 == 0 else "w11_b"))
	_place(model, Family.RUBBLE, Transform3D(b.basis(at[1]), b.place(at[1])), 0.0, _clock)
	for c: Vector2i in live.cells():
		_puff(Vector3(c.x + 0.5, b.place(at[1]).y + 0.2, c.y + 0.5), 1.0)


## A bridge cell changed (it broke): its rails go with it.
func refresh(cells: Array[Vector2i]) -> void:
	for c: Vector2i in cells:
		var i: int = _map.index_of(c)
		if _rails_at.has(i) and _map.terrain[i] != Terrain.Type.BRIDGE:
			var at: PackedInt32Array = _rails_at[i]
			for n: int in range(0, at.size(), 2):
				batches[at[n]].set_custom(at[n + 1], 3, 1.0)
			_rails_at.erase(i)


# --- Placing things ---

func _add_building(k: int) -> void:
	var b: Scenery.Building = _plan.buildings[k]
	var r: Rect2i = b.rect
	var pick: int = Scenery.mix(r.position.x, r.position.y, 5)
	var list: Array[String] = BUILDINGS_1
	var quarter: int = pick / 64 % 4
	if r.size.x * r.size.y == 4:
		list = BUILDINGS_4
	elif r.size != Vector2i.ONE:
		list = BUILDINGS_2
		quarter = (pick / 64 % 2) * 2 + (1 if r.size.y > r.size.x else 0)
	var mid: Vector2 = Vector2(r.position) + Vector2(r.size) * 0.5
	var ground: float = _field.cell_height(r.position)
	for c: Vector2i in b.cells():
		for n: int in 4:
			ground = minf(ground, _field.corner(c, n))
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, quarter * PI * 0.5), Vector3(mid.x, ground, mid.y))
	_building_at.append(_place(list[pick % 61 % list.size()], Family.BUILDING, xf, float(pick / 7 % 97) / 97.0))


static func _make_wood_noise() -> FastNoiseLite:
	var n: FastNoiseLite = FastNoiseLite.new()
	n.seed = 3
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.045
	return n


func _add_trees(c: Vector2i) -> void:
	# Needle and leaf trees keep to their own patches of wood.
	var pines: bool = _wood_noise.get_noise_2d(c.x, c.y) < 0.0
	var at: PackedInt32Array = PackedInt32Array()
	var n: int = TREES_MIN + Scenery.mix(c.x, c.y, 11) % (TREES_MAX - TREES_MIN + 1)
	for t: int in n:
		var h: int = Scenery.mix(c.x, c.y, 100 + t)
		var needle: bool = h % 100 < (85 if pines else 12)
		var list: Array[String] = TREES_NEEDLE if needle else TREES_LEAF
		# One in each quarter of the cell, shaken about.
		var p: Vector2 = Vector2(c) + Vector2(0.27 + 0.46 * (t % 2), 0.27 + 0.46 * (t / 2 % 2)) \
			+ Vector2(float(h / 128 % 100) / 100.0 - 0.5, float(h / 16384 % 100) / 100.0 - 0.5) * 0.34
		var size: float = 0.78 + 0.4 * float(h / 53 % 100) / 100.0
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, float(h % 628) * 0.01).scaled(Vector3.ONE * size), Vector3(p.x, _field.ground_at(p), p.y))
		at.append_array(_place(list[h / 101 % list.size()], Family.TREE, xf, float(h / 11 % 100) / 100.0))
	_trees_at[_map.index_of(c)] = at


func _add_rails(c: Vector2i) -> void:
	var at: PackedInt32Array = PackedInt32Array()
	for k: int in 4:
		var n: Vector2i = c + TerrainMesher.EDGE_STEP[k]
		if not _map.in_bounds(n) or _map.terrain_at(n) != Terrain.Type.WATER:
			continue
		var out: Vector3 = TerrainMesher.EDGE_NORMAL[k]
		var top: float = -INF
		for j: int in 4:
			top = maxf(top, _field.corner(c, j))
		var turn: float = 0.0 if k % 2 == 0 else PI * 0.5
		at.append_array(_place("rail", Family.SMALL, Transform3D(Basis(Vector3.UP, turn),
			Vector3(c.x + 0.5, top + ViewMath3D.DECK_H, c.y + 0.5) + out * 0.46), 0.5))
	if not at.is_empty():
		_rails_at[_map.index_of(c)] = at


## Rocks on `c` at the foot of the cliffs around it.
func _add_cliff_rocks(c: Vector2i) -> void:
	for k: int in 4:
		var n: Vector2i = c + TerrainMesher.EDGE_STEP[k]
		if not _map.in_bounds(n) or _map.elevation_at(n) <= _map.elevation_at(c) or not _map.cliff_between(c, n):
			continue
		var h: int = Scenery.mix(c.x, c.y, 40 + k)
		if h % 100 >= CLIFF_ROCKS_PCT:
			continue
		var out: Vector3 = TerrainMesher.EDGE_NORMAL[k]
		var mid: Vector3 = Vector3(c.x + 0.5, 0.0, c.y + 0.5) + out * 0.5
		mid.y = _field.ground_at(Vector2(c) + Vector2(0.5, 0.5))
		# The model's rocks lean on what is behind it (-z).
		_place("cliff_a" if h / 128 % 2 == 0 else "cliff_b", Family.OBJECT, Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z)), mid), float(h / 7 % 100) / 100.0)


## Puts cover object `k` on the map; returns where it is drawn.
func _add_object(k: int) -> PackedInt32Array:
	var o: CoverObject = _map.cover_objects[k]
	var spec: Array = OBJECTS[o.kind]
	var mpc: float = _map.config.meters_per_cell
	var names: Array = spec[0]
	var model: String = names[k % names.size()]
	var model_m: float = spec[2]
	var parts: int = maxi(1, roundi(o.length_m / model_m))
	if o.kind == CoverObject.Kind.HEDGE and o.length_m <= SHORT_HEDGE_M:
		model = SHORT_HEDGES[floori(_number(o) * 997.0) % SHORT_HEDGES.size()]
		model_m = SHORT_HEDGE_MODEL_M
		parts = 1
	var piece: float = o.length_m / parts
	var along: Vector2 = Vector2.from_angle(deg_to_rad(o.rot_deg))
	var at: PackedInt32Array = PackedInt32Array()
	for n: int in parts:
		var mid: Vector2 = (o.pos + along * piece * (n - (parts - 1) * 0.5)) / mpc
		var xf: Transform3D = _object_xform(o, mid, piece / model_m)
		if o.kind == CoverObject.Kind.HEDGE:
			var grown: float = clampf(_wood_noise.get_noise_2d(o.pos.x * 0.7, o.pos.y * 0.7) + _number(o) * 0.4 + 0.3, 0.0, 1.0)
			xf.basis.y *= lerpf(HEDGE_LOW, HEDGE_HIGH, grown)
			xf.basis.z *= o.depth_m / HEDGE_MODEL_DEPTH_M
		at.append_array(_place(model, spec[3], xf, _number(o)))
	return at


## Lies along the ground at `mid` (cells), stretched by `stretch`.
func _object_xform(o: CoverObject, mid: Vector2, stretch: float) -> Transform3D:
	var along: Vector2 = Vector2.from_angle(deg_to_rad(o.rot_deg))
	var half: Vector2 = along * 0.2
	var rise: float = clampf((_field.ground_at(mid + half) - _field.ground_at(mid - half)) / 0.4, -0.7, 0.7)
	var x: Vector3 = Vector3(along.x, rise, along.y).normalized()
	var z: Vector3 = x.cross(Vector3.UP).normalized()
	return Transform3D(Basis(x * stretch, z.cross(x).normalized(), z), Vector3(mid.x, _field.ground_at(mid), mid.y))


static func _number(o: CoverObject) -> float:
	return fposmod(o.pos.x * 0.137 + o.pos.y * 0.311, 1.0)


## Adds one instance of `model`; returns [batch index, instance].
func _place(model: String, family: Family, xf: Transform3D, number: float, begun: float = -1.0) -> PackedInt32Array:
	var chunk: Vector2i = ViewMath3D.chunk_of(Vector2i(floori(xf.origin.x), floori(xf.origin.z)))
	var key: String = "%s %d %d" % [model, chunk.x, chunk.y]
	var b: Batch = _by_key.get(key)
	if b == null:
		b = _make_batch(model, family)
		b.node.name = key.replace(" ", "_")
		_by_key[key] = b
	_grown[b] = true
	return PackedInt32Array([b.node.get_meta(&"index"), b.add(xf, Color(begun, 0.0, number, 0.0))])


func _make_batch(model: String, family: Family) -> Batch:
	var b: Batch = Batch.new()
	b.family = family
	b.near = mesh_of(model)
	b.far = mesh_of(model + "_lod") if _has_mesh(model + "_lod") else b.near
	b.mm = MultiMesh.new()
	b.mm.transform_format = MultiMesh.TRANSFORM_3D
	b.mm.use_colors = true
	b.mm.use_custom_data = true
	b.mm.mesh = b.near
	b.node = MultiMeshInstance3D.new()
	b.node.multimesh = b.mm
	b.node.material_override = _materials[family]
	b.node.set_meta(&"index", batches.size())
	batches.append(b)
	add_child(b.node)
	if _ppc > 0.0:
		_zoom_batch(b)
	return b


func _upload() -> void:
	for b: Batch in _grown:
		b.upload()
		# Room for the wind, falling trees and sinking walls.
		b.node.extra_cull_margin = 1.0
	_grown.clear()


static func mesh_of(model: String) -> Mesh:
	_load_meshes()
	return _meshes[model]


static func _has_mesh(model: String) -> bool:
	_load_meshes()
	return _meshes.has(model)


static func _load_meshes() -> void:
	if not _meshes.is_empty():
		return
	var scene: Node = MODELS.instantiate()
	for n: Node in scene.find_children("*", "MeshInstance3D", true, false):
		_meshes[str(n.name)] = (n as MeshInstance3D).mesh
	scene.free()


## A material for one-off models outside the batches (field works).
func material_of(family: Family) -> ShaderMaterial:
	return _materials[family]


func _make_materials() -> void:
	var size: Vector2i = Vector2i(_map.width, _map.height) * VEIL_PER_CELL
	_veil.resize(size.x * size.y)
	_veil.fill(0)
	_veil_img = Image.create_from_data(size.x, size.y, false, Image.FORMAT_L8, _veil)
	_veil_tex = ImageTexture.create_from_image(_veil_img)
	var area: ImageTexture = null
	if _map.play_area != null:
		area = ImageTexture.create_from_image(Terrain3D.play_area_image(_map.play_area))
	_materials.clear()
	for f: int in Family.size():
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("event", EVENT[f])
		m.set_shader_parameter("map_size", Vector2(_map.width, _map.height))
		m.set_shader_parameter("veil", _veil_tex)
		m.set_shader_parameter("lean", _lean)
		if area != null:
			m.set_shader_parameter("play_area", area)
		_materials.append(m)


func _clear() -> void:
	for b: Batch in batches:
		b.node.queue_free()
	batches.clear()
	_by_key.clear()
	_grown.clear()
	_building_at.clear()
	_object_at.clear()
	_trees_at.clear()
	_rails_at.clear()
	_live = null
	_broken_seen = 0
	_hits_seen = 0


# --- Dust ---

## A cloud of dust at `at`, about `size` cells across.
func _puff(at: Vector3, size: float) -> void:
	if _ppc < MIN_PPC[Family.SMALL]:
		return
	if _dust.size() < DUST_NODES:
		_dust.append(_make_dust())
	var p: CPUParticles3D = _dust[_dust_next % _dust.size()]
	_dust_next = (_dust_next + 1) % DUST_NODES
	p.position = at
	p.scale = Vector3.ONE * size
	p.restart()


func _make_dust() -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 14
	p.lifetime = 1.6
	p.explosiveness = 0.85
	p.local_coords = true
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.3
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.6
	p.gravity = Vector3(0.05, 0.1, 0.0)
	p.damping_min = 0.3
	p.damping_max = 0.6
	p.scale_amount_min = 0.5
	p.scale_amount_max = 0.9
	var grow: Curve = Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	var fade: Gradient = Gradient.new()
	fade.set_color(0, Color(0.62, 0.56, 0.47, 0.75))
	fade.set_color(1, Color(0.62, 0.57, 0.5, 0.0))
	p.color_ramp = fade
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	var spot: GradientTexture2D = GradientTexture2D.new()
	spot.width = 64
	spot.height = 64
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(0.5, 0.0)
	var g: Gradient = Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	spot.gradient = g
	mat.albedo_texture = spot
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p
