class_name Cursors
extends RefCounted
## Mouse pointers that say what a click will do: select a unit, move,
## attack, attack-move, build, play a card, or pick a second point. Drawn
## once in code as small images; Cursors.apply() swaps the arrow pointer.

enum Mode { NORMAL, SELECT, MOVE, ATTACK, ATTACK_MOVE, BUILD, CARD, CARD_BAD, TARGET }

const SIZE: int = 32
const OUTLINE: Color = Color(0.05, 0.05, 0.05, 0.9)
const MOVE_C: Color = Color("8ef08a")
const ATTACK_C: Color = Color("ff5a4a")
const ATTACK_MOVE_C: Color = Color("ffa040")
const SELECT_C: Color = Color("e6e8e3")
const BUILD_C: Color = Color("ffd24a")
const TARGET_C: Color = Color("ffe080")

static var _images: Dictionary[int, Image] = {}
static var _shown: int = Mode.NORMAL


## Shows the pointer for `mode` (does nothing if it already shows).
static func apply(mode: int) -> void:
	if mode == _shown:
		return
	_shown = mode
	if mode == Mode.NORMAL:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)
		return
	Input.set_custom_mouse_cursor(image(mode), Input.CURSOR_ARROW, Vector2(SIZE, SIZE) * 0.5)


static func shown() -> int:
	return _shown


static func image(mode: int) -> Image:
	if not _images.has(mode):
		_images[mode] = _draw(mode)
	return _images[mode]


static func _draw(mode: int) -> Image:
	var img: Image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c: Vector2 = Vector2(SIZE, SIZE) * 0.5
	match mode:
		Mode.SELECT:
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var q: Vector2 = c + corner * 10.0
				_line(img, q, q - Vector2(corner.x * 6.0, 0), SELECT_C)
				_line(img, q, q - Vector2(0, corner.y * 6.0), SELECT_C)
			_disc(img, c, 1.5, SELECT_C)
		Mode.MOVE:
			for k: float in [0.0, 6.0]:
				_line(img, c + Vector2(-7, -4 + k - 4), c + Vector2(0, 3 + k - 4), MOVE_C)
				_line(img, c + Vector2(7, -4 + k - 4), c + Vector2(0, 3 + k - 4), MOVE_C)
		Mode.ATTACK, Mode.ATTACK_MOVE, Mode.TARGET:
			var col: Color = ATTACK_C if mode == Mode.ATTACK else (ATTACK_MOVE_C if mode == Mode.ATTACK_MOVE else TARGET_C)
			_ring(img, c, 9.0, col)
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				_line(img, c + d * 4.0, c + d * 14.0, col)
			if mode == Mode.ATTACK_MOVE:
				_ring(img, c, 13.0, col)
		Mode.BUILD:
			for corner: Vector2 in [Vector2(-8, -8), Vector2(8, -8), Vector2(8, 8), Vector2(-8, 8)]:
				var nxt: Vector2 = Vector2(-corner.y, corner.x)
				_line(img, c + corner, c + nxt, BUILD_C)
			_line(img, c + Vector2(-4, 0), c + Vector2(4, 0), BUILD_C)
			_line(img, c + Vector2(0, -4), c + Vector2(0, 4), BUILD_C)
		Mode.CARD:
			_line(img, c + Vector2(-8, 0), c + Vector2(8, 0), MOVE_C)
			_line(img, c + Vector2(0, -8), c + Vector2(0, 8), MOVE_C)
			_ring(img, c, 12.0, MOVE_C)
		Mode.CARD_BAD:
			_ring(img, c, 10.0, ATTACK_C)
			_line(img, c + Vector2(-7, 7), c + Vector2(7, -7), ATTACK_C)
	return img


## A 2-px line with a dark 1-px outline.
static func _line(img: Image, a: Vector2, b: Vector2, col: Color) -> void:
	_stroke(img, func(p: Vector2) -> float: return _seg_dist(p, a, b), col)


static func _ring(img: Image, c: Vector2, r: float, col: Color) -> void:
	_stroke(img, func(p: Vector2) -> float: return absf(p.distance_to(c) - r), col)


static func _disc(img: Image, c: Vector2, r: float, col: Color) -> void:
	_stroke(img, func(p: Vector2) -> float: return maxf(p.distance_to(c) - r, 0.0), col)


static func _stroke(img: Image, dist: Callable, col: Color) -> void:
	for y: int in SIZE:
		for x: int in SIZE:
			var d: float = float(dist.call(Vector2(x + 0.5, y + 0.5)))
			if d <= 1.1:
				img.set_pixel(x, y, col)
			elif d <= 2.2 and img.get_pixel(x, y).a < 0.5:
				img.set_pixel(x, y, OUTLINE)


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)
