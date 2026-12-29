class_name CameraMath
extends RefCounted
## Pure camera maths for a centre-anchored Camera2D:
##   world = position + (screen - view / 2) / zoom


static func screen_to_world(cam_pos: Vector2, view: Vector2, zoom: float, screen: Vector2) -> Vector2:
	return cam_pos + (screen - view * 0.5) / zoom


## Camera position that keeps the world point under `screen` fixed when zoom
## changes from `zoom` to `next_zoom`.
static func position_for_zoom_at(cam_pos: Vector2, view: Vector2, zoom: float, next_zoom: float, screen: Vector2) -> Vector2:
	var world: Vector2 = screen_to_world(cam_pos, view, zoom, screen)
	return world - (screen - view * 0.5) / next_zoom


## Zoom that fits the whole world inside the view.
static func fit_zoom(view: Vector2, world: Vector2) -> float:
	return minf(view.x / world.x, view.y / world.y)


## Keeps the view inside the world; on an axis where the world is smaller
## than the view, centres the world instead.
static func clamp_position(cam_pos: Vector2, view: Vector2, zoom: float, world: Vector2) -> Vector2:
	return clamp_position_in(cam_pos, view, zoom, Rect2(Vector2.ZERO, world))


## Keeps the view inside `rect` (world px, e.g. the playable area and its
## edge); on an axis where the rect is smaller than the view, centres it.
static func clamp_position_in(cam_pos: Vector2, view: Vector2, zoom: float, rect: Rect2) -> Vector2:
	var half: Vector2 = view * 0.5 / zoom
	var out: Vector2 = cam_pos
	for axis: int in 2:
		if rect.size[axis] <= half[axis] * 2.0:
			out[axis] = rect.position[axis] + rect.size[axis] * 0.5
		else:
			out[axis] = clampf(cam_pos[axis], rect.position[axis] + half[axis], rect.end[axis] - half[axis])
	return out


## Share of the way back over the map a zoom from `zoom` to `next_zoom` takes a
## view that looks past the edge: all of it at the furthest zoom `least`, in
## proportion before that however many steps it takes, none on the way in.
static func settle_share(zoom: float, next_zoom: float, least: float) -> float:
	if next_zoom >= zoom or zoom <= least:
		return 0.0
	return clampf(1.0 - log(next_zoom / least) / log(zoom / least), 0.0, 1.0)


## How fast keyboard / edge panning reaches and leaves its full speed
## (per second); higher is snappier.
const PAN_EASE: float = 12.0


## Next pan velocity (screen px per second) easing from `vel` towards
## `want`; settles to exactly zero once nearly stopped.
static func smooth_pan(vel: Vector2, want: Vector2, delta: float) -> Vector2:
	var next: Vector2 = vel.lerp(want, 1.0 - exp(-PAN_EASE * delta))
	if want == Vector2.ZERO and next.length() < 5.0:
		return Vector2.ZERO
	return next
