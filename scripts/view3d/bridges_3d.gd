class_name Bridges3D
extends Node3D
## Bridges of the 3D view: a straight deck from bank to bank along the road
## (BridgeDeck), with parapets and piers; when the bridge breaks, its middle lies in the water. Put together
## from the parts in art/models/bridge.glb (tools/blender/make_bridge.py) and
## drawn with the ground's material (Kind PAINTED), so fog, decals and overlays
## match. Units stand at the deck's height by HeightField.stand_at.

const PIER_GAP: float = 1.6
## How much of each half still stands when the bridge is broken.
const STUB_SHARE: float = 0.44
## Width of a gangway, as a share of the bridge's.
const GANGWAY_SHARE: float = 0.3

var nodes: Array[MeshInstance3D] = []

var _map: GameMap
var _decks: Array[BridgeDeck] = []


func build(field: HeightField, map: GameMap, mat: Material) -> void:
	_map = map
	_decks = field.decks
	for n: MeshInstance3D in nodes:
		n.queue_free()
	nodes.clear()
	for k: int in map.bridges.size():
		var b: CellGroup = map.bridges[k]
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Bridge_%d" % b.id
		mi.material_override = mat
		mi.mesh = _mesh(field.decks[k], false)
		mi.set_meta(&"whole", mi.mesh)
		mi.set_meta(&"wreck", _mesh(field.decks[k], true))
		add_child(mi)
		nodes.append(mi)


## Bridges whose cells turned to water show their wreck, those that can only
## be crossed on foot (Bridges.Staged) a gangway over it.
func refresh() -> void:
	for k: int in nodes.size():
		var look: StringName = &"whole"
		match _map.terrain_at(_map.bridges[k].cells[0]):
			Terrain.Type.WATER:
				look = &"wreck"
			Terrain.Type.FORD:
				look = &"gangway"
				if not nodes[k].has_meta(look):
					nodes[k].set_meta(look, _mesh(_decks[k], true, true))
		nodes[k].mesh = nodes[k].get_meta(look)


static func is_broken(map: GameMap, b: CellGroup) -> bool:
	return map.terrain_at(b.cells[0]) == Terrain.Type.WATER


## Way the road runs over the bridge: from the road cells on one bank to those
## on the other; without roads, along its cells.
static func heading(map: GameMap, b: CellGroup) -> Vector2:
	var pull: Transform2D = Transform2D(Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	for reach: int in [2, 0]:
		for c: Vector2i in b.cells:
			for dy: int in range(-reach, reach + 1):
				for dx: int in range(-reach, reach + 1):
					var n: Vector2i = c + Vector2i(dx, dy)
					if reach > 0 and (not map.in_bounds(n) or map.terrain_at(n) != Terrain.Type.ROAD):
						continue
					var d: Vector2 = Vector2(n) + Vector2(0.5, 0.5) - b.center
					pull.x += d * d.x
					pull.y += d * d.y
		if pull.x.x + pull.y.y > 0.0:
			break
	# Main axis of the spread.
	return Vector2.from_angle(0.5 * atan2(2.0 * pull.x.y, pull.x.x - pull.y.y))


## Puts one bridge together. Along it, x of every part becomes a place between
## the ends of its span, whose heights the part follows, so ramps slope.
static func _mesh(deck: BridgeDeck, wreck: bool, gangway: bool = false) -> ArrayMesh:
	var along: Vector2 = deck.along
	var side: Vector2 = deck.side
	var half: float = deck.half
	var ground: float = deck.base
	var k: Kit = Kit.new()
	k.place = Transform3D(Vector3(along.x, 0.0, along.y), Vector3.UP, Vector3(side.x, 0.0, side.y), Vector3(deck.mid.x, 0.0, deck.mid.y))
	var last: int = deck.joints.size() - 1
	var a: float = deck.joints[1]
	var z: float = deck.joints[last - 1]
	for i: int in [0, 1, last - 1, last]:
		for e: float in [-1.0, 1.0]:
			k.part(&"post", Vector4(deck.joints[i], deck.joints[i] + 1.0, deck.heights[i], NAN), half * e, e)
	var gap: float = (z - a) * 0.5
	var stub: float = gap * STUB_SHARE
	for i: int in last:
		var s: Vector4 = Vector4(deck.joints[i], deck.joints[i + 1], deck.heights[i], deck.heights[i + 1])
		if wreck and s.y > a + stub and s.x < z - stub:
			continue
		_span(k, s, half)
		if deck.main_road and not wreck and i > 0 and i < last - 1:
			k.part(&"dash", s, 0.0, 1.0)
	if gangway:
		for i: int in range(1, last - 1):
			_span(k, Vector4(deck.joints[i], deck.joints[i + 1], deck.heights[i] + 0.02, deck.heights[i + 1] + 0.02), half * GANGWAY_SHARE)
	if wreck:
		# Each half breaks off in the piece of deck its stub ends in.
		for i: int in range(1, last - 1):
			var s: float = deck.joints[i]
			var t: float = deck.joints[i + 1]
			if s < a + stub and t > a + stub:
				_span(k, Vector4(s, a + stub, deck.heights[i], deck.height(a + stub) - 0.03), half, true)
			if s < z - stub and t > z - stub:
				_span(k, Vector4(t, z - stub, deck.heights[i + 1], deck.height(z - stub) - 0.05), half, true)
		# What fell lies in the bed, its ends out of the water.
		k.part(&"chunk", Vector4(a + stub * 1.12, a + gap * 0.96, ground + 0.06, ground - 0.3), 0.0, half * 1.9, 0.2)
		k.part(&"chunk", Vector4(z - gap * 0.92, z - stub * 1.15, ground + 0.03, ground - 0.26), half * 0.08, half * -1.8, 0.26)
	var piers: int = maxi(1, roundi((z - a) / PIER_GAP))
	for i: int in piers:
		var s: float = lerpf(a, z, (i + 0.5) / piers)
		# In a wreck only the piers under what still stands reach the deck.
		var stands: bool = not wreck or minf(s - a, z - s) < stub
		var at: Vector4 = Vector4(s, s + 1.0, deck.height(s) if stands else ground + 0.12, NAN)
		k.part(&"pier", at, 0.0, half * 1.7)
		for e: float in [-1.0, 1.0]:
			k.part(&"nose", at, half * 0.85 * e, e)
	return k.mesh()


## Deck and both edges over `s` (from, to, height at each end); from > to runs
## the other way. `broken` breaks off at its far end.
static func _span(k: Kit, s: Vector4, half: float, broken: bool = false) -> void:
	k.part(&"deck_end" if broken else &"deck", s, 0.0, half * 2.0)
	for e: float in [-1.0, 1.0]:
		k.part(&"edge_end" if broken else &"edge", s, half * e, e)


## Collects parts of bridge.glb into one mesh for the ground's material, their
## paint in COLOR.gba beside the Kind.
class Kit:
	extends RefCounted
	const MODELS: PackedScene = preload("res://art/models/bridge.glb")

	## Part -> its surface arrays, loaded once.
	static var _parts: Dictionary[StringName, Array] = {}

	## The bridge's own axes (x along, z across) on the map.
	var place: Transform3D
	var _verts: PackedVector3Array = PackedVector3Array()
	var _normals: PackedVector3Array = PackedVector3Array()
	var _colors: PackedColorArray = PackedColorArray()

	## Adds `what`, its x from s.x to s.y and lifted from s.z to s.w (NAN: all
	## of it to s.z), its z times `wide` from `z0`, that way raised by `lean`.
	func part(what: StringName, s: Vector4, z0: float, wide: float, lean: float = 0.0) -> void:
		var arrays: Array = _load(what)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var rise: float = 0.0 if is_nan(s.w) else s.w - s.z
		var turned: bool = (s.y - s.x) * wide * place.basis.determinant() < 0.0
		for i: int in range(0, index.size(), 3):
			var p: Array[Vector3] = []
			for j: int in 3:
				var v: Vector3 = verts[index[i + j]]
				p.append(place * Vector3(s.x + (s.y - s.x) * v.x, v.y + s.z + rise * v.x + lean * v.z, z0 + v.z * wide))
			var n: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
			if n.length_squared() < 1e-14:
				continue
			n = n.normalized() * (-1.0 if turned else 1.0)
			for j: int in ([0, 2, 1] if turned else [0, 1, 2]) as Array[int]:
				var c: Color = colors[index[i + j]]
				_verts.append(p[j])
				_normals.append(n)
				_colors.append(Color(TerrainMesher.Kind.PAINTED / 255.0, c.r, c.g, c.b))

	func mesh() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _verts
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_COLOR] = _colors
		var out: ArrayMesh = ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out

	static func _load(what: StringName) -> Array:
		if _parts.is_empty():
			var scene: Node = MODELS.instantiate()
			for n: Node in scene.find_children("*", "MeshInstance3D", true, false):
				_parts[StringName(n.name)] = (n as MeshInstance3D).mesh.surface_get_arrays(0)
			scene.free()
		return _parts[what]
