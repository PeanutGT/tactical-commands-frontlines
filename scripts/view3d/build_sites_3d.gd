class_name BuildSites3D
extends Node3D
## Blueprints of field objects in the 3D view: a staked-out plot with
## material on it, on which the object's own model goes up piece by piece as
## the infantry builds it, with dust while somebody is at work. Reads the
## simulation only; the finished object is Objects3D's or Works3D's.
##
## Nodes made here, one of each per site:
##   - Node3D (the plot, turned as the finished object will be)
##     - MeshInstance3D (the plot: stakes, cord, planks)
##     - MeshInstance3D (the object; shader event 4 shows `built` of it)
##     - CPUParticles3D (dust)

## The shader's `event` for a model going up.
const EVENT: int = 4
## Half the plot's side and the height of its stakes, in cells of 20 m.
const PLOT: float = 0.62
const STAKE: float = 0.2
const WOOD: Color = Color(0.78, 0.62, 0.42)
const CORD: Color = Color(0.93, 0.9, 0.8)
const EARTH: Color = Color(0.5, 0.4, 0.29)
## Parts of the scenery shader (UV.x): plain paint, the side's colour.
const PLAIN: float = 0.0
const SIDE: float = 4.0
## Drawn progress follows the simulation this fast (shares a second).
const CATCH_UP: float = 1.5

class Site:
	extends RefCounted
	var root: Node3D
	var model: MeshInstance3D
	var dust: CPUParticles3D
	## Its own: how much of the model is there is one of its parameters.
	var paint: ShaderMaterial
	var built: float = 0.0

static var _pieces: Dictionary[StringName, ArrayMesh] = {}
static var _plot: ArrayMesh

var _field: HeightField
var _plain: Array[ShaderMaterial] = []
var _rising: Array[ShaderMaterial] = []
## Unit id of the blueprint -> its site.
var _sites: Dictionary[int, Site] = {}


func setup(field: HeightField, style: StylePack, paint: ShaderMaterial) -> void:
	_field = field
	clear()
	_plain.clear()
	_rising.clear()
	for side: int in 2:
		var p: ShaderMaterial = Hq3D.painted(paint, side, style.hq_colors[side])
		# The men at work round it are not hidden by it, and it is what to look at.
		p.set_shader_parameter("veil_strength", 0.0)
		_plain.append(p)
		var m: ShaderMaterial = Hq3D.painted(paint, side, style.hq_colors[side])
		m.set_shader_parameter("event", EVENT)
		m.set_shader_parameter("veil_strength", 0.0)
		_rising.append(m)


func clear() -> void:
	for id: int in _sites:
		_sites[id].root.queue_free()
	_sites.clear()


func materials() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = _plain + _rising
	for id: int in _sites:
		out.append(_sites[id].paint)
	return out


func count() -> int:
	return _sites.size()


## Shows the blueprints of `sim` that `shows` (Callable (SimUnit) -> bool)
## lets the player see, as far as they are built.
func refresh(sim: Simulation, shows: Callable, delta: float) -> void:
	var now: Dictionary[int, bool] = {}
	var worked: Array = sim.build_queue.at_work.values()
	for u: SimUnit in sim.units:
		if not u.type.is_object() or not u.is_blueprint() or not u.is_alive() or not shows.call(u):
			continue
		now[u.id] = true
		var done: float = ObjectWorks.done_share(u)
		if not _sites.has(u.id):
			_sites[u.id] = _place(sim, u)
			_sites[u.id].built = done
		var s: Site = _sites[u.id]
		s.built = move_toward(s.built, done, CATCH_UP * delta)
		s.paint.set_shader_parameter("built", s.built)
		s.dust.emitting = worked.has(u.id)
	for id: int in _sites.keys():
		if not now.has(id):
			_sites[id].root.queue_free()
			_sites.erase(id)


func _place(sim: Simulation, u: SimUnit) -> Site:
	var s: Site = Site.new()
	var at: Vector2 = Vector2(u.cell()) + Vector2(0.5, 0.5)
	var k: float = sim.std_cells(1.0)
	var to: Vector2 = sim.home_centre(1 - u.side) - at
	s.root = Node3D.new()
	s.root.position = Vector3(at.x, Objects3D.stand_height(_field, at, k), at.y)
	s.root.rotation.y = atan2(-to.x, -to.y)
	s.root.scale = Vector3.ONE * k
	add_child(s.root)
	_part(s.root, _plot_mesh(), _plain[u.side])
	s.paint = _rising[u.side].duplicate()
	s.model = _part(s.root, pieces_of(u.type.object_id), s.paint)
	s.dust = _make_dust()
	s.root.add_child(s.dust)
	return s


static func _part(root: Node3D, mesh: Mesh, material: ShaderMaterial) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	root.add_child(mi)
	return mi


## The finished model of object `id`.
static func model_of(id: StringName) -> Mesh:
	if Objects3D.MODEL_OF.has(id):
		return Objects3D.mesh_of(id)
	return Scenery3D.mesh_of(Works3D.MODEL_OF[Works3D.OBJECT_KIND.get(id, Works.Type.WIRE)])


## The model of object `id` with every loose piece of it knowing its middle
## and its turn (CUSTOM0: x, y, z, 0..1), lowest pieces first.
static func pieces_of(id: StringName) -> ArrayMesh:
	if not _pieces.has(id):
		_pieces[id] = in_pieces(model_of(id))
	return _pieces[id]


static func in_pieces(mesh: Mesh) -> ArrayMesh:
	var out: ArrayMesh = ArrayMesh.new()
	for surface: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(verts.size()))
		var piece: PackedInt32Array = _loose_pieces(verts, index)
		var boxes: Dictionary[int, AABB] = {}
		for i: int in verts.size():
			boxes[piece[i]] = boxes[piece[i]].expand(verts[i]) if boxes.has(piece[i]) else AABB(verts[i], Vector3.ZERO)
		var order: Array = boxes.keys()
		order.sort_custom(func(a: int, b: int) -> bool:
			var ya: float = boxes[a].position.y
			var yb: float = boxes[b].position.y
			return ya < yb if absf(ya - yb) > 0.0001 else a < b)
		var custom: PackedFloat32Array = PackedFloat32Array()
		custom.resize(verts.size() * 4)
		var turn: Dictionary[int, float] = {}
		for k: int in order.size():
			turn[order[k]] = float(k) / order.size()
		for i: int in verts.size():
			var box: AABB = boxes[piece[i]]
			var mid: Vector3 = box.get_center()
			custom[i * 4] = mid.x
			custom[i * 4 + 1] = box.position.y
			custom[i * 4 + 2] = mid.z
			custom[i * 4 + 3] = turn[piece[i]]
		var made: Array = []
		made.resize(Mesh.ARRAY_MAX)
		for a: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
			made[a] = arrays[a]
		made[Mesh.ARRAY_INDEX] = index
		made[Mesh.ARRAY_CUSTOM0] = custom
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made, [], {},
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return out


## For each vertex the number of the loose piece it belongs to: triangles that
## share a corner are one piece.
static func _loose_pieces(verts: PackedVector3Array, index: PackedInt32Array) -> PackedInt32Array:
	var same: Dictionary[Vector3i, int] = {}
	var up: PackedInt32Array = PackedInt32Array()
	up.resize(verts.size())
	for i: int in verts.size():
		var key: Vector3i = Vector3i((verts[i] * 2000.0).round())
		if not same.has(key):
			same[key] = i
		up[i] = same[key]
	for t: int in range(0, index.size(), 3):
		var a: int = _top(up, index[t])
		for j: int in [1, 2]:
			var b: int = _top(up, index[t + j])
			up[maxi(a, b)] = mini(a, b)
			a = mini(a, b)
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(verts.size())
	for i: int in verts.size():
		out[i] = _top(up, i)
	return out


static func _top(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		i = up[i]
	return i


## A trodden plot with a stake at each corner (its head in the side's
## colour), cord between them, and planks and bags waiting.
static func _plot_mesh() -> ArrayMesh:
	if _plot != null:
		return _plot
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	box(st, Vector3(0, -0.06, 0), Vector3(PLOT * 1.8, 0.14, PLOT * 1.8), EARTH, PLAIN)
	for x: float in [-PLOT, PLOT]:
		for z: float in [-PLOT, PLOT]:
			box(st, Vector3(x, STAKE * 0.5, z), Vector3(0.05, STAKE, 0.05), WOOD, PLAIN)
			box(st, Vector3(x, STAKE + 0.03, z), Vector3(0.09, 0.07, 0.09), Color.WHITE, SIDE)
	for s: float in [-PLOT, PLOT]:
		box(st, Vector3(0, STAKE * 0.8, s), Vector3(PLOT * 2.0, 0.018, 0.018), CORD, PLAIN)
		box(st, Vector3(s, STAKE * 0.8, 0), Vector3(0.018, 0.018, PLOT * 2.0), CORD, PLAIN)
	for k: int in 3:
		box(st, Vector3(-PLOT + 0.12 + k * 0.05, 0.04 + k * 0.03, 0.1), Vector3(0.09, 0.03, 0.6), WOOD.darkened(k * 0.12), PLAIN)
		box(st, Vector3(PLOT - 0.14, 0.05 + (k % 2) * 0.05, -0.25 + k * 0.13), Vector3(0.18, 0.08, 0.12), Color(0.74, 0.66, 0.48), PLAIN)
	st.generate_normals()
	_plot = st.commit()
	return _plot


## A box in the scenery and unit shaders' vertex format; `uv_y` as they read it.
static func box(st: SurfaceTool, mid: Vector3, size: Vector3, paint: Color, part: float, uv_y: float = 0.0) -> void:
	const FACES: Array[Vector3] = [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	for n: Vector3 in FACES:
		var u: Vector3 = Vector3(n.y, n.z, n.x)
		var v: Vector3 = n.cross(u)
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			st.set_color(paint)
			st.set_uv(Vector2(part, uv_y))
			st.set_smooth_group(-1)
			st.add_vertex(mid + (n + u * c.x + v * c.y) * size * 0.5)


static func _make_dust() -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.emitting = false
	p.amount = 12
	p.lifetime = 1.1
	var puff: SphereMesh = SphereMesh.new()
	puff.radius = 0.09
	puff.height = 0.18
	puff.radial_segments = 6
	puff.rings = 3
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.72, 0.63, 0.48, 0.3)
	puff.material = m
	p.mesh = puff
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(PLOT, 0.02, PLOT) * 0.8
	p.direction = Vector3.UP
	p.spread = 40.0
	p.gravity = Vector3(0.0, 0.1, 0.0)
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.35
	var fade: Curve = Curve.new()
	fade.add_point(Vector2(0.0, 0.4))
	fade.add_point(Vector2(0.35, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = fade
	return p
