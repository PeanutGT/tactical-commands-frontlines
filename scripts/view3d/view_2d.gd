class_name View2D
extends WorldView
## The flat top-down view: world = the Camera2D's canvas.

var camera: CameraController


func _init(p_camera: CameraController) -> void:
	camera = p_camera


func screen_to_world(screen: Vector2) -> Vector2:
	return camera.get_canvas_transform().affine_inverse() * screen


func world_to_screen(world: Vector2) -> Vector2:
	return camera.get_canvas_transform() * world


func screen_scale() -> float:
	return camera.zoom.x


func center_on(world: Vector2) -> void:
	camera.center_on(world)


func fit() -> void:
	camera.fit()


func frame(world: Vector2, width: float) -> void:
	camera.frame(world, width)
