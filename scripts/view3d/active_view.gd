class_name ActiveView
extends WorldView
## Forwards to whichever view is showing, so everything holding a WorldView
## keeps working across the 2D/3D toggle.

var current: WorldView


func screen_to_world(screen: Vector2) -> Vector2:
	return current.screen_to_world(screen)


func world_to_screen(world: Vector2) -> Vector2:
	return current.world_to_screen(world)


func screen_scale() -> float:
	return current.screen_scale()


func center_on(world: Vector2) -> void:
	current.center_on(world)


func fit() -> void:
	current.fit()


func frame(world: Vector2, width: float) -> void:
	current.frame(world, width)
