class_name Battle3D
extends Node3D
## The 3D view (docs/map_3d_plan.md section 3): orthographic camera,
## chunked terrain with fog and map decals, unit pictures on the ground and
## a screen-space overlay. It only reads the simulation; orders still go
## through SelectionController and main.gd, which convert positions with
## `view`.
##
## Map decals: MapMarkers, DeployOverlay and PathDecals draw in world pixels
## on visibility layer DECAL_LAYER. The decal SubViewport shares the main 2D
## world but sees only that layer and only the ground on screen, turned and
## scaled as the camera sees it (DecalWindow), so lines are as sharp as the
## screen at every zoom; the
## terrain shader lays the result over the ground.

## Visibility layer (bit value) of 2D nodes drawn onto the 3D ground.
const DECAL_LAYER: int = 2

@onready var camera: CameraRig3D = $Camera
@onready var terrain: Terrain3D = $Terrain
@onready var units: Units3D = $Units
@onready var overlay: Overlay3D = $OverlayLayer/Overlay
@onready var _decals: SubViewport = $Decals
@onready var _overlay_layer: CanvasLayer = $OverlayLayer

var view: View3D
var map: GameMap
## Barbed wire on the ground (trenches are part of the terrain mesh).
var works: Works3D
var hq: Hq3D
## Buildings, trees and cover objects.
var scenery: Scenery3D
## Camps, anti-tank guns, hospitals and signal stations infantry built.
var objects: Objects3D
## Objects being built.
var build_sites: BuildSites3D
## Points of interest: their districts on the ground, and their names.
var point_signs: PointSigns = PointSigns.new()
## Supply range overlay on the ground (L), for `supply_side`.
var supply_shown: bool = false
var supply_side: int = GameMap.Side.PLAYER
## Whether the overlay also draws the border of that side's control zone.
var zone_shown: bool = false
## Game speed, for what moves between two ticks (0 while paused).
var match_speed: float = 1.0
## Texels of the decal picture per pixel of the interface.
var decal_texels: float = 1.0
var _cell_px: float = 16.0

## How strongly the supply overlay tints the ground.
const SUPPLY_OVERLAY_STRENGTH: float = 0.55
## Where the light comes from with north up.
const SUN_YAW_DEG: float = -35.0

var _sim: Simulation
var _soldiers: Soldiers3D
var _rounds: Rounds3D
var _layer: UnitLayer
var _selection: SelectionController
var _supply_tex: ImageTexture
var _supply_revision: int = -1
var _zone: ZoneImage = ZoneImage.new()
var _zone_tex: ImageTexture
var _zone_revision: int = -1


func _ready() -> void:
	# Light from the top left, as the 2D pictures are shaded.
	($Sun as DirectionalLight3D).rotation_degrees = Vector3(-50.0, SUN_YAW_DEG, 0.0)
	point_signs.name = "PointSigns"
	_overlay_layer.add_child(point_signs)
	_overlay_layer.move_child(point_signs, 0)


func setup_map(p_map: GameMap, style: StylePack) -> void:
	map = p_map
	terrain.build(map, style)
	if works == null:
		works = Works3D.new()
		works.name = "Works"
		add_child(works)
	if scenery == null:
		scenery = Scenery3D.new()
		scenery.name = "Scenery"
		add_child(scenery)
	scenery.setup(map, terrain.field)
	works.setup(map, terrain.field, scenery.material_of(Scenery3D.Family.SMALL))
	if hq == null:
		hq = Hq3D.new()
		hq.name = "Hq"
		add_child(hq)
	hq.setup(map, terrain.field, style, scenery.material_of(Scenery3D.Family.OBJECT))
	if objects == null:
		objects = Objects3D.new()
		objects.name = "Objects"
		add_child(objects)
	objects.setup(terrain.field, style, scenery.material_of(Scenery3D.Family.OBJECT))
	if build_sites == null:
		build_sites = BuildSites3D.new()
		build_sites.name = "BuildSites"
		add_child(build_sites)
	build_sites.setup(terrain.field, style, scenery.material_of(Scenery3D.Family.OBJECT))
	view = View3D.new(camera, terrain.field, style.cell_px)
	view.figure_scale = map.std_cells(1.0)
	var home: float = ViewMath3D.home_yaw_of(map)
	camera.set_home(home)
	# The light stays at the top left of the screen a match opens with.
	($Sun as DirectionalLight3D).rotation.y = deg_to_rad(SUN_YAW_DEG) + home
	camera.max_px_per_cell = CameraRig3D.MAX_PX_PER_CELL / map.std_cells(1.0)
	camera.setup(Vector2(map.width, map.height), ViewMath3D.LEVEL_H, style.cell_px, map.play_bounds_cells(GameMap.VIEW_EDGE_M))
	_decals.world_2d = get_viewport().world_2d
	_cell_px = float(style.cell_px)
	_decals.canvas_cull_mask = DECAL_LAYER
	terrain.set_decals(_decals.get_texture())
	_aim_decals()


func start_match(sim: Simulation, layer: UnitLayer, fog: FogLayer, style: StylePack, selection: SelectionController) -> void:
	_sim = sim
	_layer = layer
	_selection = selection
	_supply_revision = -1
	_zone_revision = -1
	units.setup(sim, layer, style, terrain.field)
	hq.start_match(sim)
	objects.clear()
	build_sites.clear()
	overlay.setup(sim, layer, units, view, style, selection)
	point_signs.start_match(sim, view, terrain.chunks[0].material_override)
	terrain.set_fog(fog.texture, style)
	scenery.set_fog(fog.texture, style)
	hq.set_fog(fog.texture, style)
	objects.set_fog(fog.texture, style)
	for m: ShaderMaterial in build_sites.materials():
		FogLayer.set_uniforms(m, fog.texture, style)
	scenery.start_match(sim.scenery)


## The map changed under us (sim.map_revision): rebuild the ground chunks,
## field works and bridges that the changed cells touch. Returns the changed cells.
func refresh_ground() -> Array[Vector2i]:
	var changed: Array[Vector2i] = terrain.refresh()
	works.refresh(changed)
	return changed


## The squad or vehicle whose map symbol is under `screen`, or null.
func mark_under(screen: Vector2) -> GroupUnit:
	var id: int = overlay.marks.id_at(screen) if visible and _sim != null else 0
	return _sim.any_unit(id) if id != 0 else null


## Where the man or vehicle whose figure is under `screen` stands (cells);
## Vector2.INF without one, and from above, where the ground says it as well.
func figure_under(screen: Vector2) -> Vector2:
	if not visible or _soldiers == null or camera.tilt >= View3D.STEEP_DEG:
		return Vector2.INF
	return _soldiers.figure_under(camera.project_ray_origin(screen), camera.project_ray_normal(screen), camera.lean())


## Where a point of the match (metres, with height) is on the screen, as the
## rounds are drawn; Vector2.INF when the 3D view cannot say.
func screen_of(p: Vector3) -> Vector2:
	if not visible or _rounds == null:
		return Vector2.INF
	return camera.unproject_position(_rounds.place(p))


## Shows or hides the supply range overlay, with the border of the control
## zone if `with_zone`.
func set_supply_overlay(on: bool, with_zone: bool = false) -> void:
	supply_shown = on
	zone_shown = on and with_zone
	_supply_revision = -1
	_update_supply()
	_update_zone()


## Points the decal picture at the ground on screen.
func _aim_decals() -> void:
	var w: DecalWindow = DecalWindow.of(camera, get_viewport().get_visible_rect().size, Vector2(get_window().size))
	if _decals.size != w.size:
		_decals.size = w.size
	_decals.canvas_transform = w.from_cells * Transform2D().scaled(Vector2.ONE / _cell_px)
	decal_texels = w.texels
	terrain.set_decal_window(w.to_uv())


func _process(delta: float) -> void:
	_aim_decals()
	scenery.set_zoom(camera.px_per_cell)
	terrain.detail.set_zoom(camera.px_per_cell)
	scenery.set_lean(camera.lean())
	hq.set_lean(camera.lean())
	objects.set_lean(camera.lean())
	for m: ShaderMaterial in build_sites.materials():
		m.set_shader_parameter("lean", camera.lean())
	hq.face(camera.yaw, camera.tilt)
	_refresh_soldiers(delta)
	if _sim != null:
		works.show_objects(_sim, _layer.shows)
		objects.refresh(_sim, _layer.shows)
		build_sites.refresh(_sim, _layer.shows, delta * match_speed)
	if supply_shown and _sim != null and _sim.supply.revision != _supply_revision:
		_update_supply()
	if zone_shown and _sim != null and ZoneImage.revision(_sim) != _zone_revision:
		_update_zone()


## Individual soldiers of the match's squads (made with the first squad).
func _refresh_soldiers(delta: float) -> void:
	if _sim == null or _sim.soldier_world == null:
		return
	if _soldiers == null:
		_soldiers = Soldiers3D.new()
		_soldiers.name = "Soldiers"
		add_child(_soldiers)
		_soldiers.shown = func(id: int, side: int) -> bool: return Viewer.sees_id(_sim.vision, _layer.view_side, id, side)
		_soldiers.selected = _layer.selected
		_soldiers.inspected = _layer.inspected
		_soldiers.cards = units
		units.use_models = true
		_soldiers.focus = func() -> int: return _selection.focus_soldier
		_soldiers.workplace = _workplace
		_soldiers.setup(_sim.soldier_world, terrain.field)
		_rounds = Rounds3D.new()
		_rounds.name = "Rounds"
		add_child(_rounds)
		_rounds.shown = _sees_round
		_rounds.setup(_sim.soldier_world, terrain.field)
		_rounds.tops = _soldiers.tops
		_rounds.thuds = _soldiers.thuds
	_soldiers.set_zoom(camera.px_per_cell * map.std_cells(1.0))
	_soldiers.seen = camera.seen()
	_soldiers.match_speed = match_speed
	_soldiers.refresh(delta)
	_rounds.seen = _soldiers.seen
	_rounds.set_zoom(camera.px_per_cell)
	_rounds.refresh(delta * match_speed)
	scenery.set_units(_soldiers.men_at, _soldiers.cars_at, delta)


## What squad `sq` is building or digging right now, in cells; Vector2.INF
## when it does neither.
func _workplace(sq: Squad) -> Vector2:
	if _sim.build_queue.at_work.has(sq.id):
		return Vision.at_of(_sim.unit(_sim.build_queue.at_work[sq.id]))
	return _sim.squad_works.digging_at(sq.id)


## Whether the viewer sees a round of `side` at `at_m`: his own always,
## others where he sees the ground.
func _sees_round(at_m: Vector2, side: int) -> bool:
	var c: Vector2i = map.cell_of_m(at_m)
	return Viewer.owns(_layer.view_side, side) or (map.in_bounds(c) and _sim.vision.cell_visible(_layer.view_side, c))


## Copies the shown side's supply table into the overlay texture (only when
## it was rebuilt).
func _update_supply() -> void:
	if _sim == null:
		return
	if not supply_shown:
		terrain.set_supply(_supply_tex, 0.0)
		return
	_supply_revision = _sim.supply.revision
	var img: Image = _sim.supply.image(supply_side)
	if _supply_tex == null or _supply_tex.get_size() != Vector2(map.width, map.height):
		_supply_tex = ImageTexture.create_from_image(img)
	else:
		_supply_tex.update(img)
	terrain.set_supply(_supply_tex, SUPPLY_OVERLAY_STRENGTH)


func _update_zone() -> void:
	if _sim == null:
		return
	if not zone_shown:
		terrain.set_zone(null)
		return
	_zone_revision = ZoneImage.revision(_sim)
	var img: Image = _zone.draw(_sim, supply_side)
	if _zone_tex == null or _zone_tex.get_size() != Vector2(img.get_size()):
		_zone_tex = ImageTexture.create_from_image(img)
	else:
		_zone_tex.update(img)
	terrain.set_zone(_zone_tex)


## Shows or hides the 3D view; hidden, it neither draws nor updates.
func set_active(on: bool) -> void:
	visible = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	camera.current = on
	_overlay_layer.visible = on
	_decals.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	get_viewport().set_canvas_cull_mask_bit(DECAL_LAYER >> 1, not on)
