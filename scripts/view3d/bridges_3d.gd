class_name Bridges3D
extends Node3D
## Bridges of the 3D view: a straight deck from bank to bank along the road,
## with parapets and piers, laid over the bridge's cells whatever steps those
## make; when the bridge breaks, its middle lies in the water. Painted by the
## ground's material (Kind DECK and DECK_SIDE), so fog, decals and overlays
## match. Units stand at the deck's height by HeightField.stand_at.

## The deck runs this far onto each bank, sloping down to it over RAMP cells.
const ONTO_BANK: float = 0.9
const RAMP: float = 0.8
const THICK: float = 0.1
const PARAPET: Vector2 = Vector2(0.08, 0.1)
const PIER_GAP: float = 1.6
const MIN_WIDTH: float = 1.5
## Width of the deck as a share of what its cells span across the road.
const WIDTH_SHARE: float = 0.86
## Room for the parapets beside a main road, both sides together.
const VERGE: float = 0.35

var nodes: Array[MeshInstance3D] = []

var _map: GameMap


func build(field: HeightField, map: GameMap, mat: Material) -> void:
	_map = map
	for n: MeshInstance3D in nodes:
		n.queue_free()
	nodes.clear()
	for b: CellGroup in map.bridges:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Bridge_%d" % b.id
		mi.material_override = mat
		mi.mesh = _mesh(field, b, false)
		mi.set_meta(&"wreck", _mesh(field, b, true))
		add_child(mi)
		nodes.append(mi)


## Bridges whose cells turned to water show their wreck.
func refresh() -> void:
	for k: int in nodes.size():
		if nodes[k].has_meta(&"wreck") and is_broken(_map, _map.bridges[k]):
			nodes[k].mesh = nodes[k].get_meta(&"wreck")
			nodes[k].remove_meta(&"wreck")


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


static func _mesh(field: HeightField, b: CellGroup, wreck: bool) -> ArrayMesh:
	var along: Vector2 = heading(field._map, b)
	var side: Vector2 = along.orthogonal()
	var lo: Vector2 = Vector2(INF, INF)
	var hi: Vector2 = Vector2(-INF, -INF)
	for c: Vector2i in b.cells:
		var d: Vector2 = Vector2(c) + Vector2(0.5, 0.5) - b.center
		lo = lo.min(Vector2(d.dot(along), d.dot(side)))
		hi = hi.max(Vector2(d.dot(along), d.dot(side)))
	var from: float = lo.x - 0.5 - ONTO_BANK
	var to: float = hi.x + 0.5 + ONTO_BANK
	var span: float = hi.y - lo.y + 1.0
	var least: float = MIN_WIDTH if span < 1.9 else RoadLines.MAIN_WIDTH + VERGE
	var half: float = maxf(span * WIDTH_SHARE, least) * 0.5
	var mid: Vector2 = b.center + side * (lo.y + hi.y) * 0.5
	var ground: float = field.cell_height(b.cells[0])
	var m: TerrainMesher = TerrainMesher.new()
	var at: Callable = func(s: float, t: float, y: float) -> Vector3:
		var p: Vector2 = mid + along * s + side * t
		return Vector3(p.x, y, p.y)
	# Cuts along the deck: [from, to, height at each end].
	var top: float = ground + ViewMath3D.DECK_H
	var foot: float = ground + 0.012
	var spans: Array[Vector4] = [Vector4(from, from + RAMP, foot, top)]
	var a: float = from + RAMP
	var z: float = to - RAMP
	if wreck:
		var third: float = (z - a) * 0.26
		var gap: float = (z - a) * 0.5
		spans.append(Vector4(a, a + third, top, top - 0.03))
		spans.append(Vector4(a + third + 0.05, a + gap - 0.05, top - 0.12, ground - 0.42))
		spans.append(Vector4(a + gap + 0.12, z - third - 0.08, ground - 0.4, top - 0.16))
		spans.append(Vector4(z - third, z, top - 0.05, top))
	else:
		spans.append(Vector4(a, z, top, top))
	spans.append(Vector4(z, to, top, foot))
	for s: Vector4 in spans:
		_slab(m, at, s, -half, half, THICK)
		for e: float in [-half, half - PARAPET.x]:
			_slab(m, at, s + Vector4(0, 0, PARAPET.y, PARAPET.y), e, e + PARAPET.x, PARAPET.y, TerrainMesher.Kind.DECK_SIDE)
	var piers: int = maxi(1, roundi((z - a) / PIER_GAP))
	for k: int in piers:
		var s: float = lerpf(a, z, (k + 0.5) / piers)
		var y: float = top - THICK if not wreck else ground - 0.02
		_slab(m, at, Vector4(s - 0.12, s + 0.12, y, y), -half * 0.9, half * 0.9, 0.7, TerrainMesher.Kind.DECK_SIDE)
	var out: ArrayMesh = ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.arrays())
	return out


## A box from s.x to s.y along the bridge and t0 to t1 across it, its top at
## s.z and s.w at the two ends, `deep` thick.
static func _slab(m: TerrainMesher, at: Callable, s: Vector4, t0: float, t1: float, deep: float, top_kind: int = TerrainMesher.Kind.DECK) -> void:
	var p: Array[Vector3] = [at.call(s.x, t0, s.z), at.call(s.y, t0, s.w), at.call(s.y, t1, s.w), at.call(s.x, t1, s.z)]
	var st: Array[Vector2] = [Vector2(s.x, t0), Vector2(s.y, t0), Vector2(s.y, t1), Vector2(s.x, t1)]
	# Clockwise seen from above, whichever way `along` and `side` turn.
	if (p[2] - p[0]).cross(p[1] - p[0]).y < 0.0:
		p.reverse()
		st.reverse()
	var up: Vector3 = (p[2] - p[0]).cross(p[1] - p[0]).normalized()
	for i: int in [0, 1, 2, 0, 2, 3]:
		m._vertex(p[i], up, st[i], top_kind)
	for k: int in 4:
		var a: Vector3 = p[k]
		var b: Vector3 = p[(k + 1) % 4]
		var out: Vector3 = (b - a).cross(Vector3.UP).normalized()
		m._wall(a, b, a.y - deep, b.y - deep, out, TerrainMesher.Kind.DECK_SIDE)
