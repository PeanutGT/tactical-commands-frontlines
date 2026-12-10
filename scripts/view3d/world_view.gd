class_name WorldView
extends RefCounted
## The one place the game converts between the screen and the world. "World"
## is the 2D view's world pixels (cells × StylePack.cell_px) on the map
## plane, which is what selection, orders and the minimap already speak; the
## 2D and 3D views each implement this, and ActiveView forwards to the one
## showing. Screen positions are viewport positions, as in input events.


## Point on the ground under `screen` (world pixels).
func screen_to_world(_screen: Vector2) -> Vector2:
	return Vector2.ZERO


## Where the ground point `world` (world pixels) shows on screen.
func world_to_screen(_world: Vector2) -> Vector2:
	return Vector2.ZERO


## Screen pixels per world pixel at the middle of the view.
func screen_scale() -> float:
	return 1.0


## Moves the camera so `world` is in the middle.
func center_on(_world: Vector2) -> void:
	pass


## Shows the whole map.
func fit() -> void:
	pass


## Moves the camera so `world` is in the middle with about `width` world
## pixels across the screen.
func frame(_world: Vector2, _width: float) -> void:
	pass
