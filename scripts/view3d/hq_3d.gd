class_name Hq3D
extends Node3D
## Headquarters in the 3D view: a field command post (art/models/hq.glb, made
## by tools/blender/make_hq.py) that fills exactly the cells the HQ blocks.
## The bunker's roof panel, the gate's boom and the flag are in the side's
## colour, cloth and vehicles in its camouflage. The yard burns first, then the
## bunker is holed and the mast comes down, and at no health a ruin is left.
## Reads only the map and the HQ units' health.
##
## Nodes made here, for each HQ:
## - Post (Node3D: middle of the footprint, gate towards the other HQ)
##   - Base, Yard, Mast, Mark (MeshInstance3D: swapped by stage)
##   - Pole (Node3D: turned to the camera)
##     - Flag (MeshInstance3D)
##   - Smoke, Fire (CPUParticles3D: from the first damage stage on)
##   - Dust (CPUParticles3D: one-shot, when the stage changes)

const MODELS: PackedScene = preload("res://art/models/hq.glb")

enum Stage { WHOLE, YARD_HIT, BUNKER_HIT, RUIN }
## Health share at or below which the yard burns, and the bunker is holed.
const YARD_AT: float = 0.67
const BUNKER_AT: float = 0.34
const BURNT: Array[float] = [0.0, 0.12, 0.35, 0.5]

## Footprint in cells of each layout, by the prefix of its models.
const LAYOUTS: Dictionary[String, Vector2] = {"hq": Vector2(4.0, 5.0), "hqs": Vector2(3.0, 3.0)}
## Where the flagpole stands in each layout, and where it burns.
const POLE_AT: Dictionary[String, Vector2] = {"hq": Vector2(1.1, 0.42), "hqs": Vector2(0.75, 0.5)}
const FIRE_AT: Dictionary[String, Vector2] = {"hq": Vector2(-0.9, 1.6), "hqs": Vector2(-0.6, 0.9)}
const POLE_H: float = 1.7
const FLAG: Vector2 = Vector2(0.85, 0.52)
## The flag leans back this far, so it shows its face to a camera high above.
const FLAG_LEAN: float = -0.95

## Camouflage of the player's army and the enemy's, as unit_model.gdshader has it.
const CAMO: Array[Color] = [Color(0.58, 0.64, 0.42), Color(0.74, 0.62, 0.43)]
const BLOTCH: Array[Color] = [Color(0.34, 0.4, 0.28), Color(0.47, 0.35, 0.24)]
const WIND: Vector3 = Vector3(1.0, 0.45, -0.55)
const POLE: Color = Color(0.75, 0.75, 0.72)


class Post:
	var prefix: String
	var side: int
	var stage: Stage = Stage.WHOLE
	var root: Node3D
	var base: MeshInstance3D
	var yard: MeshInstance3D
	var mast: MeshInstance3D
	var mark: MeshInstance3D
	var pole: Node3D
	var material: ShaderMaterial
	var smoke: CPUParticles3D
	var fire: CPUParticles3D
	var dust: CPUParticles3D


static var _meshes: Dictionary[String, Mesh] = {}

var posts: Array[Post] = []
var _sim: Simulation


## `paint`: the scenery's material for models that stand still; every HQ gets
## its own copy, in its side's colours.
func setup(map: GameMap, field: HeightField, style: StylePack, paint: ShaderMaterial) -> void:
	for p: Post in posts:
		p.root.queue_free()
	posts.clear()
	_sim = null
	for hq: CellGroup in map.hqs:
		posts.append(_build(hq, map, field, style, paint))


func start_match(sim: Simulation) -> void:
	_sim = sim


## Fog of war, as the scenery has it.
func set_fog(tex: Texture2D, style: StylePack) -> void:
	for p: Post in posts:
		FogLayer.set_uniforms(p.material, tex, style)


## Which way things lean over what is behind them (CameraRig3D.lean).
func set_lean(lean: Vector2) -> void:
	for p: Post in posts:
		p.material.set_shader_parameter("lean", lean)


## Turns the flags broadside to a camera turned `yaw`.
func face(yaw: float) -> void:
	for p: Post in posts:
		p.pole.rotation.y = yaw - p.root.rotation.y


func _process(_delta: float) -> void:
	if _sim == null:
		return
	for p: Post in posts:
		var h: SimUnit = _sim.hq[p.side]
		var stage: Stage = stage_of(h.hp / h.max_hp() if h != null else 0.0)
		if stage != p.stage:
			show_stage(p, stage)


static func stage_of(share: float) -> Stage:
	if share <= 0.0:
		return Stage.RUIN
	if share <= BUNKER_AT:
		return Stage.BUNKER_HIT
	return Stage.YARD_HIT if share <= YARD_AT else Stage.WHOLE


func show_stage(p: Post, stage: Stage) -> void:
	var worse: bool = stage > p.stage
	p.stage = stage
	var holed: bool = stage >= Stage.BUNKER_HIT
	var ruin: bool = stage == Stage.RUIN
	p.base.mesh = mesh_of(p.prefix + ("_ruin" if ruin else ("_base_hurt" if holed else "_base")))
	p.yard.mesh = mesh_of(p.prefix + ("_yard" if stage == Stage.WHOLE else "_yard_hurt"))
	p.yard.visible = not ruin
	p.mast.mesh = mesh_of(p.prefix + ("_mast_down" if holed else "_mast"))
	p.mark.visible = not ruin
	p.pole.visible = not ruin
	p.material.set_shader_parameter("burnt", BURNT[stage])
	p.smoke.emitting = stage != Stage.WHOLE
	p.fire.emitting = stage != Stage.WHOLE
	# The bunker itself burns once it is holed.
	var at: Vector2 = Vector2(-0.4, 0.1) if holed else FIRE_AT[p.prefix]
	var high: float = 1.0 if stage == Stage.BUNKER_HIT else 0.3
	p.smoke.position = Vector3(at.x, high + 0.1, at.y)
	p.fire.position = Vector3(at.x, high, at.y)
	if worse:
		p.dust.restart()


static func mesh_of(model: String) -> Mesh:
	if _meshes.is_empty():
		var scene: Node = MODELS.instantiate()
		for n: Node in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[str(n.name)] = (n as MeshInstance3D).mesh
		scene.free()
	return _meshes.get(model)


## The layout nearest in size to a footprint of `size` cells.
static func layout_for(size: Vector2) -> String:
	var best: String = "hq"
	for l: String in LAYOUTS:
		if (LAYOUTS[l] - size).length() < (LAYOUTS[best] - size).length():
			best = l
	return best


func _build(hq: CellGroup, map: GameMap, field: HeightField, style: StylePack, paint: ShaderMaterial) -> Post:
	var p: Post = Post.new()
	var b: Rect2i = hq.bounds()
	var size: Vector2 = Vector2(b.size)
	var centre: Vector2 = Vector2(b.position) + size * 0.5
	p.side = hq.owner
	p.prefix = layout_for(size)
	p.root = Node3D.new()
	p.root.name = "Post%d" % posts.size()
	p.root.position = Vector3(centre.x, _highest(field, b), centre.y)
	p.root.rotation.y = 0.0 if centre.x < map.width * 0.5 else PI
	var fit: Vector2 = size / LAYOUTS[p.prefix]
	p.root.scale = Vector3(fit.x, 1.0, fit.y)
	add_child(p.root)

	var tint: Color = style.hq_colors[p.side]
	p.material = paint.duplicate()
	p.material.set_shader_parameter("side_color", Vector3(tint.r, tint.g, tint.b))
	p.material.set_shader_parameter("camo", Vector3(CAMO[p.side].r, CAMO[p.side].g, CAMO[p.side].b))
	p.material.set_shader_parameter("blotch", Vector3(BLOTCH[p.side].r, BLOTCH[p.side].g, BLOTCH[p.side].b))
	p.base = _part(p, "Base", "_base")
	p.yard = _part(p, "Yard", "_yard")
	p.mast = _part(p, "Mast", "_mast")
	p.mark = _part(p, "Mark", "_mark_%d" % p.side)
	p.mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_flag(p, tint)
	p.smoke = _puffs("Smoke", 34, 4.0, Color(0.17, 0.155, 0.15, 0.5), Vector2(0.5, 1.3), Vector3(0.12, 0.05, -0.08), false)
	# From high above only smoke that blows away reads as smoke.
	p.smoke.direction = WIND.rotated(Vector3.UP, -p.root.rotation.y)
	p.smoke.spread = 14.0
	p.smoke.initial_velocity_min = 0.5
	p.smoke.initial_velocity_max = 0.9
	p.fire = _puffs("Fire", 16, 0.55, Color(1.0, 0.42, 0.1, 0.35), Vector2(0.12, 0.26), Vector3(0.1, 0.4, 0.0), true)
	p.fire.emission_sphere_radius = 0.3
	p.dust = _puffs("Dust", 40, 2.0, Color(0.55, 0.47, 0.36, 0.7), Vector2(0.7, 1.4), Vector3(0.05, 0.1, 0.0), false)
	p.dust.one_shot = true
	p.dust.explosiveness = 0.9
	p.dust.emission_sphere_radius = 1.2
	for puffs: CPUParticles3D in [p.smoke, p.fire, p.dust]:
		p.root.add_child(puffs)
	return p


## The wall reaches below the ground (SKIRT in make_hq.py), so the post stands
## level on the highest ground of its cells.
static func _highest(field: HeightField, b: Rect2i) -> float:
	var y: float = -INF
	for i: int in b.size.x + 1:
		for j: int in b.size.y + 1:
			y = maxf(y, field.ground_at(Vector2(b.position) + Vector2(i, j)))
	return y


func _part(p: Post, part: String, model: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = part
	mi.mesh = mesh_of(p.prefix + model)
	mi.material_override = p.material
	p.root.add_child(mi)
	return mi


func _add_flag(p: Post, tint: Color) -> void:
	p.pole = Node3D.new()
	p.pole.name = "Pole"
	var at: Vector2 = POLE_AT[p.prefix]
	p.pole.position = Vector3(at.x, 0.0, at.y)
	p.root.add_child(p.pole)
	var staff: BoxMesh = BoxMesh.new()
	staff.size = Vector3(0.05, POLE_H, 0.05)
	_plain(p.pole, "Staff", staff, POLE).position.y = POLE_H * 0.5
	var cloth: BoxMesh = BoxMesh.new()
	cloth.size = Vector3(FLAG.x, FLAG.y, 0.02)
	var flag: MeshInstance3D = _plain(p.pole, "Flag", cloth, tint.darkened(0.35))
	flag.rotation.x = FLAG_LEAN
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
