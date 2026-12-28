class_name Scenery3D
extends Node3D
## Buildings, trees, cover objects and cliff rocks of the 3D
## view, as models (art/models/scenery.glb, made by
## tools/blender/make_scenery.py, and most buildings of buildings.glb, by
## make_buildings.py; BuildingKinds picks them; landmarks.glb holds the unique
## ones of a map, make_landmarks.py). One MultiMesh per model and chunk of the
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
const TOWN_MODELS: PackedScene = preload("res://art/models/buildings.glb")
const LANDMARK_MODELS: PackedScene = preload("res://art/models/landmarks.glb")
const OLD_TOWN_MODELS: PackedScene = preload("res://art/models/oldtown.glb")
const SITE_MODELS: PackedScene = preload("res://art/models/sites.glb")
const VALLEY_MODELS: PackedScene = preload("res://art/models/valley.glb")
const SHADER: Shader = preload("res://shaders/scenery.gdshader")

## How things behave (the shader's `event`) and when they are left out.
## CLUTTER is cover lying about in the open: painted close to the ground's own
## colour, so that it does not pass for units.
enum Family { TREE, BUILDING, RUBBLE, OBJECT, SMALL, CLUTTER }
const EVENT: Array[int] = [1, 2, 3, 0, 0, 0]
## Screen pixels per cell below which a family is not drawn, and below which
## the plain models are used and small things throw no shadow.
const MIN_PPC: Array[float] = [0.0, 0.0, 0.0, 7.0, 12.0, 12.0]
const FAR_PPC: float = 24.0
## Clutter: how far it takes on the ground's colour far away and close up, at
## which zooms (screen pixels per cell), and the zoom it is all there from.
const MUTE_FAR: float = 0.72
const MUTE_NEAR: float = 0.35
const MUTE_PPC: Vector2 = Vector2(16.0, 60.0)
const CLUTTER_FULL_PPC: float = 18.0

const TREES_NEEDLE: Array[String] = ["pine_a", "pine_b", "pine_c"]
const TREES_LEAF: Array[String] = ["broad_a", "broad_b", "broad_a", "broad_c"]
## Trees on one wood cell, at least and at most.
const TREES_MIN: int = 3
const TREES_MAX: int = 4
## Soldiers and vehicles are drawn about 4 to 6 times life size (Soldiers3D),
## so what stands around them is drawn larger than its model too.
const TREE_SCALE: float = 1.35
## Footprints of building models, and how much taller than the model a house
## of more cells than that is drawn: a house of 2 x 2 cells is a one-cell model
## at twice its size, and so on (LAID in tools/blender/make_buildings.py).
const BASE_1: Vector2 = Vector2(1.0, 1.0)
const BASE_2: Vector2 = Vector2(2.0, 1.0)
const BASE_4: Vector2 = Vector2(2.0, 2.0)
const HOUSE_RISE: float = 1.7
## Height and depth of a map's prop for each part of its length that is drawn.
const PROP_ROUND: float = 1.35
const BLOCK_RISE: float = 1.45
## Models of each CoverObject.Kind, standing and broken ("" = no model), the
## length in metres the model stands for, its family, how much larger it is
## drawn all round, and how much taller on top of that.
const OBJECTS: Array[Array] = [
	[["low_wall"], "low_wall_broken", 10.0, Family.OBJECT, 1.0, 1.8],
	[["ruin_a", "ruin_b"], "ruin_broken", 14.0, Family.OBJECT, 1.5, 1.0],
	[["hedge_long"], "hedge_broken", 15.0, Family.OBJECT, 1.0, 1.4],
	[["trench_bank"], "trench_bank", 10.0, Family.SMALL, 1.0, 1.0],
	[["sandbag"], "sandbag_broken", 4.0, Family.SMALL, 1.0, 1.6],
	[["rock_a", "rock_b"], "rock_a", 7.0, Family.CLUTTER, 1.0, 1.3],
	[["log"], "log_broken", 8.0, Family.CLUTTER, 1.0, 1.0],
	[["fence"], "fence_broken", 10.0, Family.SMALL, 1.0, 1.7],
	[["crates_a", "crates_b"], "crates_broken", 5.5, Family.CLUTTER, 1.0, 1.6],
	[["fuel"], "fuel_broken", 5.5, Family.CLUTTER, 1.0, 1.7],
	[["hay"], "hay_broken", 4.5, Family.CLUTTER, 1.25, 1.4],
	[["car_a", "car_b"], "car_wreck", 20.0, Family.CLUTTER, 2.4, 1.0],
]
## Houses turn to a road this near (cells), by how it runs along this much
## more of it; and by this much at the most (radians) for their cells, so that
## long ones do not stick out of the ground they block.
const ROAD_REACH: float = 5.0
const ROAD_PART: float = 2.5
const MAX_TURN: Array[float] = [0.0, 0.79, 0.3, 0.2, 0.45, 0.2, 0.2, 0.15]
const MAX_TURN_IN_ROW: float = 0.2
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
## Where each building, cover object and wood cell is drawn:
## [batch index, instance] pairs.
var _building_at: Array[PackedInt32Array] = []
var _object_at: Array[PackedInt32Array] = []
var _trees_at: Dictionary[int, PackedInt32Array] = {}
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
	var kinds: BuildingKinds = BuildingKinds.new(map, _plan.buildings)
	for b: int in _plan.buildings.size():
		_add_building(b, kinds.models[b])
	for p: MapConfig.Prop in map.config.props:
		_add_prop(p)
	for i: int in map.terrain.size():
		var c: Vector2i = Vector2i(i % map.width, i / map.width)
		match map.terrain[i]:
			Terrain.Type.FOREST:
				_add_trees(c)
			Terrain.Type.BRIDGE, Terrain.Type.WATER, Terrain.Type.BUILDING:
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
	_mute_clutter()
	for b: Batch in batches:
		_zoom_batch(b)


## Which way what stands in front of units leans over them (CameraRig3D.lean).
func set_lean(lean: Vector2) -> void:
	if lean.is_equal_approx(_lean):
		return
	_lean = lean
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("lean", lean)


func _mute_clutter() -> void:
	var m: ShaderMaterial = _materials[Family.CLUTTER]
	m.set_shader_parameter("mute", lerpf(MUTE_FAR, MUTE_NEAR, smoothstep(MUTE_PPC.x, MUTE_PPC.y, _ppc)))
	m.set_shader_parameter("presence", clampf(inverse_lerp(MIN_PPC[Family.CLUTTER] - 1.0, CLUTTER_FULL_PPC, _ppc), 0.0, 1.0))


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
	# All the ground a figure hides from the camera, not only where it stands.
	var over: Vector2 = _lean * Soldiers3D.FIGURE_HIGH * _map.std_cells(1.0)
	var steps: int = maxi(1, ceili(over.length() * VEIL_PER_CELL))
	for i: int in steps:
		var part: Vector2 = over * ((i + 0.5) / steps)
		for p: Vector2 in men:
			_stamp(p + part, 1)
		for p: Vector2 in cars:
			_stamp(p + part, 2)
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
			var xf: Transform3D = _object_xform(o, o.pos / _map.config.meters_per_cell, _map.std_cells(o.length_m / float(spec[2])))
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
	var s: Vector2 = Vector2(maxi(live.rect.size.x, live.rect.size.y), mini(live.rect.size.x, live.rect.size.y))
	var model: String = "w11_a" if k % 2 == 0 else "w11_b"
	var base: Vector2 = BASE_1
	if s.y >= 2.0:
		model = "w22_a"
		base = BASE_4
	elif s.x >= 2.0:
		model = "w21_a"
		base = BASE_2
	var lie: Basis = b.basis(at[1]).orthonormalized() * Basis.from_scale(Vector3(s.x / base.x, 1.0 if s == base else 1.3, s.y / base.y))
	var lies_at: Vector3 = b.place(at[1])
	lies_at.y = _level_under(live).x
	_place(model, Family.RUBBLE, Transform3D(lie, lies_at), 0.0, _clock)
	for c: Vector2i in live.cells():
		_puff(Vector3(c.x + 0.5, b.place(at[1]).y + 0.2, c.y + 0.5), 1.0)


# --- Placing things ---

func _add_building(k: int, model: String) -> void:
	var b: Scenery.Building = _plan.buildings[k]
	var r: Rect2i = b.rect
	var pick: int = Scenery.mix(r.position.x, r.position.y, 5)
	var base: Vector2 = BASE_1
	var rise: float = HOUSE_RISE if r.get_area() > 1 else 1.0
	var quarter: int = pick / 64 % 4
	if r.size.x != r.size.y:
		base = BASE_2
		rise = HOUSE_RISE if r.get_area() > 2 else BLOCK_RISE
		quarter = (pick / 64 % 2) * 2 + (1 if r.size.y > r.size.x else 0)
	elif r.size.x > 2:
		base = BASE_4
		rise = BLOCK_RISE
	# The model's own axes: its length lies along the longer side.
	var size: Vector2 = Vector2(maxi(r.size.x, r.size.y), mini(r.size.x, r.size.y)) / base
	var mid: Vector2 = Vector2(r.position) + Vector2(r.size) * 0.5
	var level: Vector2 = _level_under(b)
	# On a slope it stands on its foundation, if it has one.
	var ground: float = level.y if mesh_of(model).get_aabb().position.y < -0.1 else level.x
	var most: float = MAX_TURN[mini(r.get_area(), MAX_TURN.size() - 1)]
	if _has_neighbour(r):
		most = minf(most, MAX_TURN_IN_ROW)
	var turn: float
	if _map.config.building_turns.has(r.position):
		turn = _map.config.building_turns[r.position] * PI * 0.5
	else:
		turn = _towards_road(mid, quarter * PI * 0.5, most)
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(size.x, rise, size.y)), Vector3(mid.x, ground, mid.y))
	_building_at.append(_place(model, Family.BUILDING, xf, float(pick / 7 % 97) / 97.0))


## Scenery out of map.json that no rule knows of, standing in the water (its
## model's y = 0 is the surface), as long as it says there;
## its other sides shrink less, so that it stays as large as what drives by.
## Without a length it is as large as it was drawn; on land it lies on the ground.
func _add_prop(p: MapConfig.Prop) -> void:
	if not _has_mesh(p.model):
		push_warning("no model \"%s\" for a prop of %s" % [p.model, _map.config.id])
		return
	var along: float = p.length / mesh_of(p.model).get_aabb().size.x if p.length > 0.0 else 1.0
	var round_: float = clampf(along * PROP_ROUND, 0.5, 1.0) if p.length > 0.0 else 1.0
	var foot: float = _field.ground_at(p.at) if p.on_land else _field.cell_height(Vector2i(p.at.floor())) - GroundMasks.WATER_DROP
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, -deg_to_rad(p.rot_deg)) * Basis.from_scale(Vector3(along, round_, round_)),
		Vector3(p.at.x, foot, p.at.y))
	_place(p.model, Family.BUILDING, xf, 0.5)


## The lowest and the highest ground under `b`.
func _level_under(b: Scenery.Building) -> Vector2:
	var out: Vector2 = Vector2.ONE * _field.cell_height(b.rect.position)
	for c: Vector2i in b.cells():
		for n: int in 4:
			var h: float = _field.corner(c, n)
			out = Vector2(minf(out.x, h), maxf(out.y, h))
	return out


## Whether another house is built onto the one on cells `r`.
func _has_neighbour(r: Rect2i) -> bool:
	for y: int in range(maxi(0, r.position.y - 1), mini(_map.height, r.end.y + 1)):
		for x: int in range(maxi(0, r.position.x - 1), mini(_map.width, r.end.x + 1)):
			var beside: bool = (x >= r.position.x and x < r.end.x) != (y >= r.position.y and y < r.end.y)
			if beside and _plan.building_at[y * _map.width + x] >= 0:
				return true
	return false


## `yaw` turned to stand square to the road near `mid` (cells), by `most`
## radians at the most; as it is when there is no road near.
func _towards_road(mid: Vector2, yaw: float, most: float) -> float:
	var road: PackedVector2Array = PackedVector2Array()
	var least: float = ROAD_REACH
	var c: Vector2i = Vector2i(mid.floor())
	var reach: int = ceili(ROAD_REACH + ROAD_PART)
	for y: int in range(maxi(0, c.y - reach), mini(_map.height, c.y + reach + 1)):
		for x: int in range(maxi(0, c.x - reach), mini(_map.width, c.x + reach + 1)):
			if _map.terrain[y * _map.width + x] == Terrain.Type.ROAD:
				road.append(Vector2(x + 0.5, y + 0.5))
				least = minf(least, mid.distance_to(road[-1]))
	if least >= ROAD_REACH:
		return yaw
	# The way the nearest stretch of road runs: the long axis of its cells.
	var sum: Vector2 = Vector2.ZERO
	var part: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in road:
		if mid.distance_to(p) < least + ROAD_PART:
			part.append(p)
			sum += p
	if part.size() < 3:
		return yaw
	var middle: Vector2 = sum / part.size()
	var xx: float = 0.0
	var yy: float = 0.0
	var xy: float = 0.0
	for p: Vector2 in part:
		var d: Vector2 = p - middle
		xx += d.x * d.x
		yy += d.y * d.y
		xy += d.x * d.y
	# On the map y runs down, so a turn to the right is a negative yaw.
	var way: float = -0.5 * atan2(2.0 * xy, xx - yy)
	var off: float = wrapf(way - yaw, -PI * 0.25, PI * 0.25)
	return yaw + clampf(off, -most, most)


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
		var size: float = (0.78 + 0.4 * float(h / 53 % 100) / 100.0) * TREE_SCALE
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, float(h % 628) * 0.01).scaled(Vector3.ONE * size), Vector3(p.x, _field.ground_at(p), p.y))
		at.append_array(_place(list[h / 101 % list.size()], Family.TREE, xf, float(h / 11 % 100) / 100.0))
	_trees_at[_map.index_of(c)] = at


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
	var parts: int = maxi(1, roundi(o.length_m / model_m / _stretched(o)))
	if o.kind == CoverObject.Kind.HEDGE and o.length_m <= SHORT_HEDGE_M * o.tall:
		model = SHORT_HEDGES[floori(_number(o) * 997.0) % SHORT_HEDGES.size()]
		model_m = SHORT_HEDGE_MODEL_M
		parts = 1
	var piece: float = o.length_m / parts
	var along: Vector2 = Vector2.from_angle(deg_to_rad(o.rot_deg))
	var at: PackedInt32Array = PackedInt32Array()
	for n: int in parts:
		var mid: Vector2 = (o.pos + along * piece * (n - (parts - 1) * 0.5)) / mpc
		var xf: Transform3D = _object_xform(o, mid, _map.std_cells(piece / model_m))
		if o.kind == CoverObject.Kind.HEDGE:
			var grown: float = clampf(_wood_noise.get_noise_2dv(o.pos / _map.config.size_scale * 0.7) + _number(o) * 0.4 + 0.3, 0.0, 1.0)
			xf.basis.y *= lerpf(HEDGE_LOW, HEDGE_HIGH, grown)
			xf.basis.z *= o.depth_m / HEDGE_MODEL_DEPTH_M / o.tall
		at.append_array(_place(model, spec[3], xf, _number(o)))
	return at


## Lies along the ground at `mid` (cells), stretched by `stretch`.
func _object_xform(o: CoverObject, mid: Vector2, stretch: float) -> Transform3D:
	var along: Vector2 = Vector2.from_angle(deg_to_rad(o.rot_deg))
	var half: Vector2 = along * 0.2
	var rise: float = clampf((_field.ground_at(mid + half) - _field.ground_at(mid - half)) / 0.4, -0.7, 0.7)
	var x: Vector3 = Vector3(along.x, rise, along.y).normalized()
	var z: Vector3 = x.cross(Vector3.UP).normalized()
	var spec: Array = OBJECTS[o.kind]
	# The models are made for cells of 20 m.
	var wide: float = float(spec[4]) * _map.std_cells(o.tall)
	return Transform3D(Basis(x * stretch * float(spec[4]), z.cross(x).normalized() * wide * float(spec[5]), z * wide), Vector3(mid.x, _field.ground_at(mid), mid.y))


## How many times longer than drawn the map made `o`.
func _stretched(o: CoverObject) -> float:
	return 1.0 if CoverObject.GROWS[o.kind] == CoverObject.Grows.NOTHING else _map.config.size_scale


## Picks the look of `o` from its place as drawn, whatever the map's scale.
func _number(o: CoverObject) -> float:
	var at: Vector2 = o.pos / _map.config.size_scale
	return fposmod(at.x * 0.137 + at.y * 0.311, 1.0)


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
	for file: PackedScene in [MODELS, TOWN_MODELS, LANDMARK_MODELS, OLD_TOWN_MODELS, SITE_MODELS, VALLEY_MODELS]:
		var scene: Node = file.instantiate()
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
