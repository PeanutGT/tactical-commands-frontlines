class_name Works
extends RefCounted
## Field works dug or built on a cell (trenches, wire, MG nests, observation
## posts). Reserved for the trench/supply blend (docs/map_3d_plan.md section 7):
## the map stores them, nothing in the game uses them yet.
##
## works.png colour table (one pixel per cell, same size as terrain.png).
## Any other colour, black, or a transparent pixel is NONE:
##   TRENCH    (139, 69, 19)   brown
##   WIRE      (255, 255, 255) white
##   MG_NEST   (255, 128, 0)   orange
##   OBS_POST  (128, 0, 255)   purple

enum Type { NONE, TRENCH, WIRE, MG_NEST, OBS_POST }

const COUNT: int = 5

## Palette colour per Type, in enum order (NONE is never matched by colour).
const RGB: Array[Vector3i] = [
	Vector3i(0, 0, 0),
	Vector3i(139, 69, 19),
	Vector3i(255, 255, 255),
	Vector3i(255, 128, 0),
	Vector3i(128, 0, 255),
]

## Durability a work starts with (placeholder until the blend is designed).
const START_HP: Array[int] = [0, 100, 50, 200, 100]

## Max RGB distance still counted as a works colour.
const COLOR_TOLERANCE: int = 40


## Works type of one works.png pixel.
static func from_rgba(r: int, g: int, b: int, a: int) -> int:
	if a < 128:
		return Type.NONE
	for t: int in range(1, COUNT):
		var p: Vector3i = RGB[t]
		var d2: int = (r - p.x) * (r - p.x) + (g - p.y) * (g - p.y) + (b - p.z) * (b - p.z)
		if d2 <= COLOR_TOLERANCE * COLOR_TOLERANCE:
			return t
	return Type.NONE
