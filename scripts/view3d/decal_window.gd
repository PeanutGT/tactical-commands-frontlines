class_name DecalWindow
extends RefCounted
## The part of the ground the decal picture covers: what the camera shows and
## a margin, laid out as on the screen, with SHARP texels for each pixel of
## the window as far as MOST_TEXELS allows.

const SHARP: float = 1.5
const MOST_TEXELS: float = 4096.0
## Pixels round the screen for the camera's next step.
const MARGIN: float = 48.0
## Height levels the ground may lie above or below the plane looked at.
const LEVELS: float = 3.0

var size: Vector2i
## Ground (cells) to texels.
var from_cells: Transform2D
## Texels per interface pixel.
var texels: float


## `view`: the screen in interface pixels, `window`: in real ones.
static func of(camera: CameraRig3D, view: Vector2, window: Vector2) -> DecalWindow:
	var w: DecalWindow = DecalWindow.new()
	# Hills shift the ground up and down the screen, most at the closest zoom.
	var margin: Vector2 = Vector2(MARGIN, MARGIN + LEVELS * ViewMath3D.LEVEL_H * cos(deg_to_rad(CameraRig3D.TILT_NEAR)) * camera.max_px_per_cell)
	var whole: Vector2 = view + margin * 2.0
	w.texels = minf(SHARP * maxf(window.y / view.y, 0.1), MOST_TEXELS / maxf(whole.x, whole.y))
	w.size = Vector2i((whole * w.texels).ceil())
	var down: float = sin(deg_to_rad(camera.tilt))
	var x: Vector2 = Vector2(cos(camera.yaw), sin(camera.yaw) * down) * camera.px_per_cell
	var y: Vector2 = Vector2(-sin(camera.yaw), cos(camera.yaw) * down) * camera.px_per_cell
	var mid: Vector2 = view * 0.5 + margin
	var at: Transform2D = Transform2D(x, y, mid - x * camera.target.x - y * camera.target.y)
	w.from_cells = Transform2D().scaled(Vector2.ONE * w.texels) * at
	return w


## Ground (cells) to 0..1 across the picture.
func to_uv() -> Transform2D:
	return Transform2D().scaled(Vector2.ONE / Vector2(size)) * from_cells
