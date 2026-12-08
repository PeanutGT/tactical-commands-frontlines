class_name Battle3D
extends Node3D
## The 3D view (docs/map_3d_plan.md section 3): fixed orthographic camera,
## chunked terrain with fog and map decals, unit pictures on the ground and
## a screen-space overlay. It only reads the simulation; orders still go
## through SelectionController and main.gd, which convert positions with
## `view`.
##
## Map decals: MapMarkers, DeployOverlay and PathDecals draw in world pixels
## on visibility layer DECAL_LAYER. The decal SubViewport shares the main 2D
## world but sees only that layer, scaled to DECAL_PX_PER_CELL, and the
## terrain shader lays the result over the ground.

## Visibility layer (bit value) of 2D nodes drawn onto the 3D ground.
const DECAL_LAYER: int = 2
const DECAL_PX_PER_CELL: int = 8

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


func _ready() -> void:
	# Light from the top left, as the 2D pictures are shaded.
	($Sun as DirectionalLight3D).rotation_degrees = Vector3(-50.0, -35.0, 0.0)


func setup_map(p_map: GameMap, style: StylePack) -> void:
	map = p_map
	terrain.build(map, style)
	if works == null:
		works = Works3D.new()
		works.name = "Works"
		add_child(works)
	works.setup(map, terrain.field)
	view = View3D.new(camera, terrain.field, style.cell_px)
	camera.setup(Vector2(map.width, map.height), ViewMath3D.LEVEL_H, style.cell_px)
	_decals.world_2d = get_viewport().world_2d
	_decals.size = Vector2i(map.width, map.height) * DECAL_PX_PER_CELL
	_decals.canvas_transform = Transform2D().scaled(Vector2.ONE * float(DECAL_PX_PER_CELL) / float(style.cell_px))
	_decals.canvas_cull_mask = DECAL_LAYER
	terrain.set_decals(_decals.get_texture())


func start_match(sim: Simulation, layer: UnitLayer, fog: FogLayer, style: StylePack, selection: SelectionController) -> void:
	units.setup(sim, layer, style, terrain.field)
	overlay.setup(sim, layer, units, view, style, selection)
	terrain.set_fog(fog.texture)


## The map changed under us (sim.map_revision): rebuild the ground chunks
## and the wire that the changed cells touch. Returns the changed cells.
func refresh_ground() -> Array[Vector2i]:
	var changed: Array[Vector2i] = terrain.refresh()
	works.refresh(changed)
	return changed


## Shows or hides the 3D view; hidden, it neither draws nor updates.
func set_active(on: bool) -> void:
	visible = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	camera.current = on
	_overlay_layer.visible = on
	_decals.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	get_viewport().set_canvas_cull_mask_bit(DECAL_LAYER >> 1, not on)
