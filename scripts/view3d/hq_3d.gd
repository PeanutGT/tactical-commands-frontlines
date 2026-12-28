class_name Hq3D
extends Node3D
## Headquarters in the 3D view: every facility of an HqSite as a model of its
## own (art/models/hq.glb, made by tools/blender/make_hq.py) on exactly the
## cells it blocks. The panel on the bunker's roof and the flag are in the
## side's colour, cloth and vehicles in its camouflage. As the HQ's one health
## falls its facilities are wrecked one after another, those nearest the last
## attack first; then the bunker is holed, and at no health it is a ruin.
## Reads only the map and the HQ units.
##
## Nodes made here, for each HQ:
## - Post (Node3D: middle of the bunker, front towards the enemy's side)
##   - Bunker, Staff, Signals... (MeshInstance3D: one per facility, swapped when wrecked)
##   - Mark (MeshInstance3D: sign on the bunker's roof)
##   - Pole (Node3D: turned to the camera)
##     - Staff, Flag (MeshInstance3D)
##   - Smoke, Fire (CPUParticles3D: at the bunker once holed and at the last wrecks)
##   - Dust (CPUParticles3D: one-shot, where something is wrecked)

const MODELS: PackedScene = preload("res://art/models/hq.glb")
## Model of each HqSite.Kind; "_hurt" when wrecked, "_ruin" for a bunker.
const NAMES: Array[String] = ["bunker", "bunker3", "staff", "signals", "command", "dish", "motor", "power", "stores", "nest", "wall", "wall"]

enum Stage { WHOLE, HOLED, RUIN }
## Health share at or below which the bunker is holed, and by which everything
## round it is wrecked; the first piece goes below FIRST_AT.
const HOLED_AT: float = 0.34
const FIRST_AT: float = 0.92
const ALL_AT: float = 0.15
const BURNT: Array[float] = [0.0, 0.3, 0.5]

const POLE_H: float = 1.7
const FLAG: Vector2 = Vector2(0.66, 0.42)
## The flag leans back by this share of the camera's pitch, so it shows its
## face to a camera high above.
const FLAG_LEAN: float = 0.72
## Fires burning at once besides the bunker's.
const FIRES: int = 2

## Camouflage of the player's army and the enemy's, as unit_model.gdshader has it.
const CAMO: Array[Color] = [Color(0.58, 0.64, 0.42), Color(0.74, 0.62, 0.43)]
const BLOTCH: Array[Color] = [Color(0.34, 0.4, 0.28), Color(0.47, 0.35, 0.24)]
const WIND: Vector3 = Vector3(1.0, 0.45, -0.55)
const POLE: Color = Color(0.75, 0.75, 0.72)


class Post:
	var site: HqSite
	var side: int
	var stage: Stage = Stage.WHOLE
	var root: Node3D
	## One for each of the site's facilities, the bunker first.
	var parts: Array[MeshInstance3D] = []
	## Facilities wrecked so far, the latest last (never the bunker).
	var wrecked: Array[int] = []
	var mark: MeshInstance3D
	var pole: Node3D
	var flag: MeshInstance3D
	## The bunker's material, and the one of everything round it.
	var bunker_material: ShaderMaterial
	var material: ShaderMaterial
	## The bunker's smoke and fire first, then FIRES for the latest wrecks.
	var smoke: Array[CPUParticles3D] = []
	var fire: Array[CPUParticles3D] = []
	var dust: CPUParticles3D


static var _meshes: Dictionary[String, Mesh] = {}

var posts: Array[Post] = []
var _sim: Simulation


## `paint`: the scenery's material for models that stand still; every HQ gets
## its own copies, in its side's colours.
func setup(map: GameMap, field: HeightField, style: StylePack, paint: ShaderMaterial) -> void:
	for p: Post in posts:
		p.root.queue_free()
	posts.clear()
	_sim = null
	for site: HqSite in map.hq_sites:
		posts.append(_build(site, map, field, style, paint))


func start_match(sim: Simulation) -> void:
	_sim = sim


## Fog of war, as the scenery has it.
func set_fog(tex: Texture2D, style: StylePack) -> void:
	for p: Post in posts:
		FogLayer.set_uniforms(p.material, tex, style)
		FogLayer.set_uniforms(p.bunker_material, tex, style)


## Which way things lean over what is behind them (CameraRig3D.lean).
func set_lean(lean: Vector2) -> void:
	for p: Post in posts:
		p.material.set_shader_parameter("lean", lean)
		p.bunker_material.set_shader_parameter("lean", lean)


## Turns the flags broadside to a camera turned `yaw` that looks `tilt`
## degrees down.
func face(yaw: float, tilt: float) -> void:
	for p: Post in posts:
		p.pole.rotation.y = yaw - p.root.rotation.y
		_lean_flag(p.flag, tilt)


func _process(_delta: float) -> void:
	if _sim == null:
		return
	for p: Post in posts:
		var h: SimUnit = _sim.hq[p.side]
		if h == null:
			show_health(p, 0.0, p.site.center)
		else:
			show_health(p, h.hp / h.max_hp(), Vector2(h.attacked_from) / Simulation.SUBCELL if h.attacked_tick >= 0 else p.site.center)


static func stage_of(share: float) -> Stage:
	if share <= 0.0:
		return Stage.RUIN
	return Stage.HOLED if share <= HOLED_AT else Stage.WHOLE


## How many of `count` facilities round the bunker are wrecked at `share`.
static func wrecks_at(share: float, count: int) -> int:
	return clampi(ceili((FIRST_AT - share) / (FIRST_AT - ALL_AT) * count), 0, count)


## Shows the site as it stands at `share` of its health; `from`: where the
## last attack came from, in cells.
func show_health(p: Post, share: float, from: Vector2) -> void:
	var due: int = wrecks_at(share, p.parts.size() - 1)
	if due == p.wrecked.size() and stage_of(share) == p.stage:
		return
	while p.wrecked.size() > due:
		_swap(p, p.wrecked.pop_back(), "")
	while p.wrecked.size() < due:
		var next: int = _nearest_whole(p, from)
		p.wrecked.append(next)
		_swap(p, next, "_hurt")
		p.dust.position = p.parts[next].position
		p.dust.restart()
	_show_stage(p, stage_of(share))
	for k: int in FIRES:
		var on: bool = p.wrecked.size() > k
		p.smoke[k + 1].emitting = on
		p.fire[k + 1].emitting = on
		if on:
			_burn_at(p, k + 1, p.parts[p.wrecked[p.wrecked.size() - 1 - k]].position + Vector3(0.0, 0.25, 0.0))


func _show_stage(p: Post, stage: Stage) -> void:
	if stage > p.stage:
		p.dust.position = Vector3.ZERO
		p.dust.restart()
	p.stage = stage
	_swap(p, 0, ["", "_hurt", "_ruin"][stage])
	p.mark.visible = stage != Stage.RUIN
	p.pole.visible = stage != Stage.RUIN
	p.bunker_material.set_shader_parameter("burnt", BURNT[stage])
	p.smoke[0].emitting = stage != Stage.WHOLE
	p.fire[0].emitting = stage != Stage.WHOLE
	_burn_at(p, 0, Vector3(-0.3, 1.0 if stage == Stage.HOLED else 0.3, 0.1))


func _burn_at(p: Post, k: int, at: Vector3) -> void:
	p.fire[k].position = at
	p.smoke[k].position = at + Vector3(0.0, 0.1, 0.0)


func _nearest_whole(p: Post, from: Vector2) -> int:
	var best: int = 0
	var best_d: float = INF
	for i: int in range(1, p.parts.size()):
		var d: float = Vector2(p.site.facilities[i].cells.get_center()).distance_squared_to(from)
		if d < best_d and not p.wrecked.has(i):
			best = i
			best_d = d
	return best


func _swap(p: Post, i: int, state: String) -> void:
	p.parts[i].mesh = mesh_of(NAMES[p.site.facilities[i].kind] + state)


static func mesh_of(model: String) -> Mesh:
	if _meshes.is_empty():
		var scene: Node = MODELS.instantiate()
		for n: Node in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[str(n.name)] = (n as MeshInstance3D).mesh
		scene.free()
	return _meshes.get(model)


func _build(site: HqSite, map: GameMap, field: HeightField, style: StylePack, paint: ShaderMaterial) -> Post:
	var p: Post = Post.new()
	p.site = site
	p.side = site.side
	p.root = Node3D.new()
	p.root.name = "Post%d" % posts.size()
	p.root.position = Vector3(site.center.x, field.ground_at(site.center), site.center.y)
	p.root.rotation.y = 0.0 if site.front > 0 else PI
	add_child(p.root)

	var tint: Color = style.hq_colors[p.side]
	p.material = painted(paint, p.side, tint)
	p.bunker_material = painted(paint, p.side, tint)
	for f: HqSite.Facility in site.facilities:
		var middle: Vector2 = Vector2(f.cells.position) + Vector2(f.cells.size) * 0.5
		var mi: MeshInstance3D = _part(p, NAMES[f.kind].capitalize(), NAMES[f.kind], p.material if not p.parts.is_empty() else p.bunker_material)
		mi.position = Vector3((middle.x - site.center.x) * site.front, field.ground_at(middle) - p.root.position.y, (middle.y - site.center.y) * site.front)
		# The same gabions, turned to look out over the flank they stand on.
		if f.kind == HqSite.Kind.FLANK:
			mi.rotation.y = PI * 0.5 if mi.position.z < 0.0 else -PI * 0.5
		# The bunker is as large as its cells, the rest as the vehicles
		# beside it: those models are made for cells of 20 m.
		if not p.parts.is_empty():
			mi.scale = Vector3.ONE * map.std_cells(1.0)
		p.parts.append(mi)
	p.mark = _part(p, "Mark", "%s_mark_%d" % [NAMES[site.facilities[0].kind], p.side], p.bunker_material)
	p.mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_flag(p, tint)
	for k: int in FIRES + 1:
		var smoke: CPUParticles3D = _puffs("Smoke%d" % k, 34, 4.0, Color(0.17, 0.155, 0.15, 0.5), Vector2(0.5, 1.3), Vector3(0.12, 0.05, -0.08), false)
		# From high above only smoke that blows away reads as smoke.
		smoke.direction = WIND.rotated(Vector3.UP, -p.root.rotation.y)
		smoke.spread = 14.0
		smoke.initial_velocity_min = 0.5
		smoke.initial_velocity_max = 0.9
		var fire: CPUParticles3D = _puffs("Fire%d" % k, 16, 0.55, Color(1.0, 0.42, 0.1, 0.35), Vector2(0.12, 0.26), Vector3(0.1, 0.4, 0.0), true)
		fire.emission_sphere_radius = 0.3
		p.root.add_child(smoke)
		p.root.add_child(fire)
		p.smoke.append(smoke)
		p.fire.append(fire)
	p.dust = _puffs("Dust", 40, 2.0, Color(0.55, 0.47, 0.36, 0.7), Vector2(0.7, 1.4), Vector3(0.05, 0.1, 0.0), false)
	p.dust.one_shot = true
	p.dust.explosiveness = 0.9
	p.dust.emission_sphere_radius = 0.9
	p.root.add_child(p.dust)
	return p


static func painted(paint: ShaderMaterial, side: int, tint: Color) -> ShaderMaterial:
	var m: ShaderMaterial = paint.duplicate()
	m.set_shader_parameter("side_color", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("camo", Vector3(CAMO[side].r, CAMO[side].g, CAMO[side].b))
	m.set_shader_parameter("blotch", Vector3(BLOTCH[side].r, BLOTCH[side].g, BLOTCH[side].b))
	return m


func _part(p: Post, part: String, model: String, material: ShaderMaterial) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = part
	mi.mesh = mesh_of(model)
	mi.material_override = material
	p.root.add_child(mi, true)
	return mi


## The flag stands on the bunker's front corner.
func _add_flag(p: Post, tint: Color) -> void:
	p.pole = Node3D.new()
	p.pole.name = "Pole"
	p.pole.position = Vector3(p.site.facilities[0].cells.size.x * 0.5 - 0.1, 0.0, 0.9)
	p.root.add_child(p.pole)
	var staff: BoxMesh = BoxMesh.new()
	staff.size = Vector3(0.05, POLE_H, 0.05)
	_plain(p.pole, "Staff", staff, POLE).position.y = POLE_H * 0.5
	var cloth: BoxMesh = BoxMesh.new()
	cloth.size = Vector3(FLAG.x, FLAG.y, 0.02)
	var flag: MeshInstance3D = _plain(p.pole, "Flag", cloth, tint.darkened(0.35))
	p.flag = flag
	_lean_flag(flag, CameraRig3D.TILT_FAR)


func _lean_flag(flag: MeshInstance3D, tilt: float) -> void:
	flag.rotation.x = -deg_to_rad(tilt) * FLAG_LEAN
	flag.position = Vector3(FLAG.x * 0.5, POLE_H - 0.03, 0.0) + flag.basis * Vector3(0.0, -FLAG.y * 0.5, 0.0)


func _plain(parent: Node3D, part: String, mesh: Mesh, c: Color) -> MeshInstance3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = part
	mi.mesh = mesh
	mi.material_override = m
	parent.add_child(mi)
	return mi


## Soft round puffs that grow from size.x to size.y cells and fade.
static func _puffs(title: String, amount: int, seconds: float, c: Color, size: Vector2, drift: Vector3, glows: bool) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = title
	p.emitting = false
	p.amount = amount
	p.lifetime = seconds
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.22
	p.direction = Vector3.UP
	p.spread = 30.0
	p.initial_velocity_min = 0.15
	p.initial_velocity_max = 0.4
	p.gravity = drift
	p.scale_amount_min = size.x
	p.scale_amount_max = size.y
	var grow: Curve = Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	var fade: Gradient = Gradient.new()
	fade.set_color(0, c)
	fade.set_color(1, Color(c, 0.0))
	fade.add_point(0.55, Color(c, c.a * 0.8))
	p.color_ramp = fade
	var quad: QuadMesh = QuadMesh.new()
	var soft: GradientTexture2D = GradientTexture2D.new()
	soft.width = 32
	soft.height = 32
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color.WHITE)
	soft.gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	soft.gradient.add_point(0.45, Color(1.0, 1.0, 1.0, 0.75))
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft
	if glows:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = m
	p.mesh = quad
	return p
