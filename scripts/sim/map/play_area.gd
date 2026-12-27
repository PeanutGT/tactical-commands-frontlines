class_name PlayArea
extends RefCounted
## Playable-area mask of a version 3 map (docs/core_redesign.md section 13):
## ground the battle may use, which need not be a rectangle. One mask pixel
## covers `cell_m` metres; a light opaque pixel is in play, a dark or
## transparent one is out. The mask may be finer than the terrain cells.
## A grey near ROCK_GREY marks a mountain inside the battle zone: out of play
## too, but it stands there, and nobody sees or shoots through it.

## Grey (red channel) from which an opaque pixel counts as in play.
const IN_PLAY_GREY: int = 128
## Greys from here up to IN_PLAY_GREY are mountains (tools draw them 85).
const ROCK_GREY: int = 60
## Alpha below which a pixel counts as out of play.
const OPAQUE_ALPHA: int = 128

var width: int = 0
var height: int = 0
var cell_m: float = 0.0
## 1 = in play, row-major.
var bits: PackedByteArray = PackedByteArray()
## 1 = mountain, row-major; empty when the mask has none.
var rock: PackedByteArray = PackedByteArray()


## Mask from RGBA8 pixels spanning `map_size_m`. Returns null and fills
## `error` when the mask does not cover the map at one scale that divides the
## tile size.
static func from_rgba(rgba: PackedByteArray, p_width: int, p_height: int, map_size_m: Vector2, tile_m: float, error: Array[String]) -> PlayArea:
	if p_width <= 0 or p_height <= 0 or rgba.size() != p_width * p_height * 4:
		error.append("mask is empty or not RGBA8")
		return null
	var mx: float = map_size_m.x / p_width
	var my: float = map_size_m.y / p_height
	if not is_equal_approx(mx, my):
		error.append("mask %dx%d does not keep the map's shape (%.2f m vs %.2f m a pixel)" % [p_width, p_height, mx, my])
		return null
	var per_tile: float = tile_m / mx
	if per_tile < 1.0 - 0.001 or not is_equal_approx(per_tile, roundf(per_tile)):
		error.append("mask pixel %.2f m must divide the tile size %.1f m" % [mx, tile_m])
		return null
	var a: PlayArea = PlayArea.new()
	a.width = p_width
	a.height = p_height
	a.cell_m = mx
	a.bits.resize(p_width * p_height)
	for i: int in p_width * p_height:
		var grey: int = rgba[i * 4] if rgba[i * 4 + 3] >= OPAQUE_ALPHA else 0
		a.bits[i] = 1 if grey >= IN_PLAY_GREY else 0
		if grey >= ROCK_GREY and grey < IN_PLAY_GREY:
			if a.rock.is_empty():
				a.rock.resize(p_width * p_height)
			a.rock[i] = 1
	return a


func contains_m(p: Vector2) -> bool:
	var x: int = floori(p.x / cell_m)
	var y: int = floori(p.y / cell_m)
	if x < 0 or y < 0 or x >= width or y >= height:
		return false
	return bits[y * width + x] == 1


## Per terrain cell (`map_w` × `map_h` cells of `tile_m`): 1 when at least
## half of the mask pixels inside it are in play.
func cells_in_play(map_w: int, map_h: int, tile_m: float) -> PackedByteArray:
	return _cells_of(bits, map_w, map_h, tile_m)


## Per terrain cell: 1 where at least half of it is mountain; empty without any.
func cells_of_rock(map_w: int, map_h: int, tile_m: float) -> PackedByteArray:
	return PackedByteArray() if rock.is_empty() else _cells_of(rock, map_w, map_h, tile_m)


func _cells_of(on: PackedByteArray, map_w: int, map_h: int, tile_m: float) -> PackedByteArray:
	var k: int = roundi(tile_m / cell_m)
	var out: PackedByteArray = PackedByteArray()
	out.resize(map_w * map_h)
	for cy: int in map_h:
		for cx: int in map_w:
			var n: int = 0
			for y: int in range(cy * k, cy * k + k):
				var row: int = y * width
				for x: int in range(cx * k, cx * k + k):
					n += on[row + x]
			out[cy * map_w + cx] = 1 if n * 2 >= k * k else 0
	return out


## Smallest rectangle (metres) holding every pixel in play; empty when none is.
func bounds_m() -> Rect2:
	var lo: Vector2i = Vector2i(width, height)
	var hi: Vector2i = Vector2i(-1, -1)
	for y: int in height:
		for x: int in width:
			if bits[y * width + x] == 1:
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	if hi.x < 0:
		return Rect2()
	return Rect2(Vector2(lo) * cell_m, Vector2(hi - lo + Vector2i.ONE) * cell_m)
