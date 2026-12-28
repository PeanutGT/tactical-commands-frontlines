class_name Units3D
extends Node3D
## Unit figures of the 3D view: the style pack's flat UnitArt pictures on
## quads lying on the ground (hull and turret separate, the turret turning
## towards the target and kicking back on firing), laid out like the 2D
## UnitLayer, at the interpolated position and the ground height under each
## figure. Lost figures leave their wreck picture, fading out. One MultiMesh
## per picture keeps it to a few dozen draw calls. Bars, rings and effects go
## on the screen overlay (Overlay3D); this draws only pictures.

## Height of pictures above the ground, in cells.
const LIFT_HULL: float = 0.05
const LIFT_TURRET: float = 0.08
const LIFT_WRECK: float = 0.03
## Draw order of the transparent pictures.
const PRIORITY_WRECK: int = 1
const PRIORITY_HULL: int = 2
const PRIORITY_TURRET: int = 3
## Floats per instance in a MultiMesh buffer: 3×4 transform + colour.
const STRIDE: int = 16

## Wrecks of pictured figures: [Transform2D (cells), UnitArt, box, age].
var hulks: Array = []
## Guns firing this frame: [PackedVector2Array muzzles (cells), angle,
## infantry]; Overlay3D draws the flashes.
var flashes: Array = []
## Tread marks left on the ground: [centre (cells), angle, half gauge
## (cells), age]; TrackMarks draws them into the decal texture.
var trails: Array = []
## Vehicles of this frame that have a 3D model (UnitModels), for Soldiers3D
## to draw in place of the picture: [type id, Transform2D (cells), side, unit id].
var modelled: Array[Array] = []
## Set once Soldiers3D draws `modelled`; until then they keep their picture.
var use_models: bool = false

var _layer: UnitLayer
var _sim: Simulation
var _style: StylePack
var _field: HeightField
var _quad: ArrayMesh
var _white: Texture2D
## Texture -> [MultiMeshInstance3D, PackedFloat32Array data, count].
var _batches: Dictionary = {}
var _heading: Dictionary[int, float] = {}
var _aim: Dictionary[int, float] = {}
## Unit id -> [Array[Transform2D], UnitArt, box] last drawn.
var _figs: Dictionary[int, Array] = {}
var _time: float = 0.0
## Unit id -> where (cells) it left its last tread marks.
var _trail_at: Dictionary[int, Vector2] = {}

## Distance between tread marks, how long they last, and most kept.
const TRAIL_STEP: float = 0.3
const TRAIL_SEC: float = 14.0
const TRAIL_MAX: int = 2500


func setup(sim: Simulation, layer: UnitLayer, style: StylePack, field: HeightField) -> void:
	_sim = sim
	_layer = layer
	_style = style
	_field = field
	_quad = _make_quad()
	var img: Image = Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_white = ImageTexture.create_from_image(img)


## Call after every simulation tick: lost units and figures leave wrecks.
func capture_tick() -> void:
	if _sim == null:
		return
	for u: SimUnit in _sim.deaths:
		if _figs.has(u.id) and (Viewer.owns(_layer.view_side, u.side) or Viewer.cell_visible(_sim.vision, _layer.view_side, u.cell())):
			_leave_wrecks(_figs[u.id], 0)
		_forget(u.id)
	for u: SimUnit in _sim.retreated:
		_forget(u.id)


func _process(delta: float) -> void:
	if _sim == null or not is_visible_in_tree():
		return
	_time += delta
	for h: Array in hulks:
		h[3] += delta
	flashes.clear()
	modelled.clear()
	for t: Array in trails:
		t[3] += delta
	if not trails.is_empty() and float(trails[0][3]) > TRAIL_SEC:
		trails = trails.filter(func(t: Array) -> bool: return float(t[3]) < TRAIL_SEC)
	hulks = hulks.filter(func(h: Array) -> bool: return h[3] < (UnitLayer.BODY_SEC if (h[1] as UnitArt).infantry else UnitLayer.HULK_SEC))
	for b: Array in _batches.values():
		b[2] = 0
	for h: Array in hulks:
		_add_hulk(h)
	for u: SimUnit in _sim.units:
		if _layer.shows(u) and not u.type.structure:
			_add_unit(u, delta)
	for b: Array in _batches.values():
		_flush(b)


## Figures of one unit, as UnitLayer._draw_pictured lays them out (in cells).
func _add_unit(u: SimUnit, delta: float) -> void:
	var s: float = _layer.unit_scale()
	var p: Vector2 = _layer.world_pos(u) / float(_style.cell_px)
	var fill: Color = _style.unit_colors[u.side]
	if u.retreating:
		fill.a = UnitLayer.RETREAT_ALPHA
	if u.routing:
		fill.a *= 0.55 + 0.45 * absf(sin(_time * UnitLayer.ROUT_FLICKER))
	var tint: Color = Color(fill.lerp(Color.WHITE, UnitLayer.PICTURE_TINT_LIGHTEN), fill.a)
	var moving: bool = u.pos != u.prev_pos
	var heading: float = _heading.get(u.id, 0.0)
	if moving:
		heading = Vector2(u.pos - u.prev_pos).angle()
		_heading[u.id] = heading
	var aim: float = _turn_aim(u, p, heading, delta)
	var art: UnitArt = _style.unit_art.get(u.type.id)
	var n: int = u.figures()
	var xforms: Array[Transform2D] = []
	var box: float
	if art != null and art.infantry:
		box = UnitLayer.SOLDIER_BOX * s
		var fwd: Vector2 = Vector2.from_angle(aim)
		var sp: Vector2 = Vector2(UnitLayer.SOLDIER_SPACING, UnitLayer.SOLDIER_SPACING)
		var offs: Array[Vector2] = UnitLayer.figure_offsets(n, 4, sp)
		for i: int in n:
			var bob: float = sin(_time * UnitLayer.BOB_RATE + i * 1.7 + u.id) * UnitLayer.BOB * s if moving else 0.0
			xforms.append(Transform2D(aim + PI * 0.5, p + offs[i] * s + fwd * bob))
	elif u.type.vehicle or art != null:
		var fig: Vector2 = UnitLayer.vehicle_figure(u.type)
		box = fig.x * UnitLayer.VEHICLE_BOX * s
		var i: int = 0
		for off: Vector2 in UnitLayer.figure_offsets(n, UnitLayer.vehicles_per_row(u.type), UnitLayer.vehicle_spacing(fig)):
			var sway: float = sin(_time * UnitLayer.SWAY_RATE + i * 2.3 + u.id) * UnitLayer.SWAY if moving else 0.0
			var c: Vector2 = Vector2(-off.y, off.x) * s
			xforms.append(Transform2D(heading + PI * 0.5 + sway, p + c.rotated(heading)))
			i += 1
	else:
		box = UnitLayer.INFANTRY_RADIUS * 2.0 * s
		xforms.append(Transform2D(0.0, p))
	if art == null:
		for xf: Transform2D in xforms:
			_push(_white, PRIORITY_HULL, xf, box * 0.6, LIFT_HULL, tint)
		return
	var prev: Array = _figs.get(u.id, [])
	if not prev.is_empty() and (prev[0] as Array).size() > n:
		_leave_wrecks(prev, n)
	_figs[u.id] = [xforms, art, box]
	var k: float = box / UnitArt.SIZE
	var recoil: float = _layer.recoil_left(u.id)
	var kick: Vector2 = Vector2(0.0, UnitLayer.RECOIL_PX * k * ease(recoil / UnitLayer.RECOIL_SEC, 2.0))
	var piv: Vector2 = (art.pivot - Vector2(32, 32)) * k
	var turret_xf: Transform2D = Transform2D(aim - heading, piv) * Transform2D(0.0, -piv + kick)
	var as_model: bool = use_models and UnitModels.has_car(u.type.id)
	for xf: Transform2D in xforms:
		if as_model:
			modelled.append([u.type.id, xf, u.side, u.id])
			continue
		_push(art.body, PRIORITY_HULL, xf, box, LIFT_HULL, tint)
		if art.turret != null:
			_push(art.turret, PRIORITY_TURRET, xf * turret_xf, box, LIFT_TURRET, tint)
	# Shown while the kick is fresh, and for at least the frame the gun fired
	# in (a slow frame can eat the whole flash time).
	var fired: bool = _layer.fired_frame.get(u.id, -1) == Engine.get_process_frames()
	if fired or recoil > UnitLayer.RECOIL_SEC - UnitLayer.FLASH_SEC:
		var m: Vector2 = (art.muzzle - Vector2(32, 32)) * k
		var rel: float = aim - heading
		var pts: PackedVector2Array = PackedVector2Array()
		for xf: Transform2D in xforms:
			pts.append(xf * (piv + (m - piv + kick).rotated(rel)) if art.turret != null else xf * (m + kick))
		flashes.append([pts, aim if art.turret != null or art.infantry else heading, art.infantry])
	if moving and not art.tracks.is_empty():
		if not _trail_at.has(u.id):
			_trail_at[u.id] = p
		var last: Vector2 = _trail_at.get(u.id, p)
		if last.distance_to(p) >= TRAIL_STEP:
			_trail_at[u.id] = p
			var t: Rect2 = art.tracks[0]
			var gauge: float = absf(t.get_center().x - 32.0) * k
			for xf: Transform2D in xforms:
				trails.append([xf.origin, heading, gauge, 0.0])
			if trails.size() > TRAIL_MAX:
				trails = trails.slice(trails.size() - TRAIL_MAX)


## Turns the turret (or soldiers) towards the target at UnitLayer.TURRET_TURN.
func _turn_aim(u: SimUnit, p: Vector2, heading: float, delta: float) -> float:
	var want: float = heading
	var t: SimUnit = _sim.unit(u.target_id) if u.target_id != 0 else null
	if t != null and t.on_map() and t.side != u.side:
		want = (_layer.world_pos(t) / float(_style.cell_px) - p).angle()
	var cur: float = _aim.get(u.id, want)
	var step: float = UnitLayer.TURRET_TURN * delta
	cur += clampf(wrapf(want - cur, -PI, PI), -step, step)
	_aim[u.id] = cur
	return cur


func _add_hulk(h: Array) -> void:
	var art: UnitArt = h[1]
	var life: float = UnitLayer.BODY_SEC if art.infantry else UnitLayer.HULK_SEC
	var a: float = clampf((life - float(h[3])) / UnitLayer.HULK_FADE_SEC, 0.0, 1.0)
	_push(art.wreck, PRIORITY_WRECK, h[0], h[2], LIFT_WRECK, Color(1, 1, 1, a))


func _leave_wrecks(rec: Array, from: int) -> void:
	var xforms: Array = rec[0]
	for i: int in range(from, xforms.size()):
		hulks.append([xforms[i], rec[1], rec[2], 0.0])


func _forget(id: int) -> void:
	_trail_at.erase(id)
	_heading.erase(id)
	_aim.erase(id)
	_figs.erase(id)


## One picture instance: `xf` in cells (2D, y down), tilted to the slope.
func _push(tex: Texture2D, priority: int, xf: Transform2D, box: float, lift: float, tint: Color) -> void:
	var b: Array = _batches.get(tex, [])
	if b.is_empty():
		b = [_new_batch(tex, priority), PackedFloat32Array(), 0]
		_batches[tex] = b
	var o: Vector2 = xf.origin
	var t3: Transform3D = ViewMath3D.figure_transform(xf, box, _field.stand_at(o) + lift)
	var n: Vector3 = _slope_normal(o)
	if n.y < 0.999:
		t3.basis = Basis(Quaternion(Vector3.UP, n)) * t3.basis
	var data: PackedFloat32Array = b[1]
	var i: int = int(b[2]) * STRIDE
	if data.size() < i + STRIDE:
		data.resize(maxi(STRIDE * 64, data.size() * 2))
	var bs: Basis = t3.basis
	data[i] = bs.x.x
	data[i + 1] = bs.y.x
	data[i + 2] = bs.z.x
	data[i + 3] = t3.origin.x
	data[i + 4] = bs.x.y
	data[i + 5] = bs.y.y
	data[i + 6] = bs.z.y
	data[i + 7] = t3.origin.y
	data[i + 8] = bs.x.z
	data[i + 9] = bs.y.z
	data[i + 10] = bs.z.z
	data[i + 11] = t3.origin.z
	data[i + 12] = tint.r
	data[i + 13] = tint.g
	data[i + 14] = tint.b
	data[i + 15] = tint.a
	b[1] = data
	b[2] = int(b[2]) + 1


func _slope_normal(p: Vector2) -> Vector3:
	const D: float = 0.25
	var dx: float = _field.stand_at(p + Vector2(D, 0)) - _field.stand_at(p - Vector2(D, 0))
	var dz: float = _field.stand_at(p + Vector2(0, D)) - _field.stand_at(p - Vector2(0, D))
	return Vector3(-dx, 2.0 * D, -dz).normalized()


func _flush(b: Array) -> void:
	var mmi: MultiMeshInstance3D = b[0]
	var mm: MultiMesh = mmi.multimesh
	var data: PackedFloat32Array = b[1]
	var cap: int = data.size() / STRIDE
	if mm.instance_count != cap:
		mm.instance_count = cap
	mm.buffer = data
	mm.visible_instance_count = b[2]


func _new_batch(tex: Texture2D, priority: int) -> MultiMeshInstance3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = tex
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.render_priority = priority
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _quad
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Figures move all over the map: never cull the batch by a stale box.
	mmi.custom_aabb = AABB(Vector3(-10000, -100, -10000), Vector3(20000, 200, 20000))
	add_child(mmi)
	return mmi


## A 1 × 1 quad lying flat, facing up; texture top towards -z (screen up).
static func _make_quad() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
