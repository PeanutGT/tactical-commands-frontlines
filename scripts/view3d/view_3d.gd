class_name View3D
extends WorldView
## The 3D view: a mouse ray meets the ground (roofs included) where the
## HeightField says it is; a ground point shows where the camera projects it
## at the height a unit there would stand.

## Seen steeper than this, figures hide nothing and nothing hides them.
const STEEP_DEG: float = 80.0

var camera: CameraRig3D
var field: HeightField
var cell_px: int = 16
## Cells of the map to a standard cell, which figures are sized by.
var figure_scale: float = 1.0


func _init(p_camera: CameraRig3D, p_field: HeightField, p_cell_px: int) -> void:
	camera = p_camera
	field = p_field
	cell_px = p_cell_px
	camera.height_under = func(screen: Vector2) -> float: return field.stand_at(screen_to_world(screen) / float(cell_px))


func screen_to_world(screen: Vector2) -> Vector2:
	var origin: Vector3 = camera.project_ray_origin(screen)
	var dir: Vector3 = camera.project_ray_normal(screen)
	var hit: Vector3 = ViewMath3D.ray_ground(origin, dir, field.surface_at, field.max_height(), TerrainMesher.SKIRT_Y)
	if hit == ViewMath3D.NO_HIT:
		hit = ViewMath3D.ray_plane(origin, dir, 0.0)
	return ViewMath3D.cells_to_px(Vector2(hit.x, hit.z), cell_px)


func world_to_screen(world: Vector2) -> Vector2:
	var c: Vector2 = ViewMath3D.px_to_cells(world, cell_px)
	return camera.unproject_position(Vector3(c.x, field.stand_at(c), c.y))


## 3D position (cells) of the ground point `world` (world pixels).
func world_to_3d(world: Vector2, lift: float = 0.0) -> Vector3:
	var c: Vector2 = ViewMath3D.px_to_cells(world, cell_px)
	return Vector3(c.x, field.stand_at(c) + lift, c.y)


## Whether a hill hides a figure standing at `cells` from the camera.
func hidden(cells: Vector2) -> bool:
	return camera.tilt < STEEP_DEG and ViewMath3D.behind_ground(cells, field.stand_at(cells) + Soldiers3D.FIGURE_HIGH * figure_scale, camera.lean(),
		field.ground_at, field.max_height())


func screen_scale() -> float:
	return camera.px_per_cell / float(cell_px)


func center_on(world: Vector2) -> void:
	camera.center_on(ViewMath3D.px_to_cells(world, cell_px))


func fit() -> void:
	camera.fit()


func frame(world: Vector2, width: float) -> void:
	camera.frame(ViewMath3D.px_to_cells(world, cell_px), width / float(cell_px))
