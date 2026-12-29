class_name CameraRig3D
extends Camera3D
## Camera of the 3D view (docs/map_3d_plan.md section 6.2): orthographic,
## turned `yaw` round the vertical axis by the player and tilted by the zoom:
## straight down from far away, lower and lower on the way in, TILT_NEAR above
## the ground at the closest. Pan and zoom as the 2D CameraController: wheel
## (or pinch) zooms at the cursor; middle-drag or Space + left-drag pans; WASD
## / arrow keys and screen-edge scrolling pan, always along the screen. Holding
## Q / E, holding Alt while the mouse moves left or right (no button needed) or
## Alt + wheel turns the view round the middle of the screen; the slash key turns it back to `home_yaw`, the player's side at
## the bottom. The middle of the view stays on the map, so any ground at its edge
## can be brought clear of the panels.

signal zoom_changed(zoom: float)

## Pitch, measured from the ground (90 looks straight down), far away and at
## the closest zoom.
const TILT_FAR: float = 90.0
const TILT_NEAR: float = 30.0
## Screen pixels per standard cell up to which the view looks straight down.
const TOP_PX_PER_CELL: float = 14.0
const TURN_LEFT_KEY: Key = KEY_Q
const TURN_RIGHT_KEY: Key = KEY_E
const HOME_KEY: Key = KEY_SLASH
## Turning speed: held key (degrees per second), Alt + mouse (degrees per
## pixel), Alt + wheel (degrees per step), and back home (per second).
const KEY_TURN_SPEED: float = 90.0
const DRAG_TURN: float = 0.3
const WHEEL_TURN: float = 15.0
const HOME_TURN_SPEED: float = 540.0
## Screen pixels per standard cell (20 m) at the closest zoom, twice as close as
## the 2D view goes: near enough to see what single men do.
const MAX_PX_PER_CELL: float = 128.0
## The same from which on the view is at its lowest; closer in it stays so.
const LOW_PX_PER_CELL: float = 64.0
## Zooming out stops a little past "whole map fits".
const MIN_ZOOM_FACTOR: float = 0.9
const WHEEL_STEP: float = 1.15
## How quickly the view follows the wheel (per second).
const ZOOM_GLIDE: float = 12.0
const KEY_PAN_SPEED: float = 900.0  # screen px per second
const EDGE_PX: float = 14.0
const EDGE_PAN_SPEED: float = 800.0
## Holding Shift multiplies keyboard / edge pan speed by this (wide maps).
const FAST_PAN: float = 2.5
## How far back the camera sits from the point it looks at (any distance
## works for an orthographic view; it only has to clear the hills).
const DISTANCE: float = 60.0
## Cells beyond the edge of the screen that still count as seen: figures and
## smoke are bigger than the point they stand on, and high ground leans in.
const SEEN_MARGIN: float = 6.0

## MAX_PX_PER_CELL for the map's own cells: units come as close as ever on a
## map with larger ones.
var max_px_per_cell: float = MAX_PX_PER_CELL
## Map size in cells; ZERO until setup.
var map_size: Vector2 = Vector2.ZERO
## Area (cells) the middle of the view stays inside: the playable ground and an edge
## around it; the whole map when the map has no playable-area mask.
var bounds: Rect2 = Rect2()
## Ground point (cells) in the middle of the view.
var target: Vector2 = Vector2.ZERO
## Screen pixels per cell; what the 2D view calls zoom × cell_px.
var px_per_cell: float = 8.0
## Pitch at the present zoom, degrees.
var tilt: float = TILT_FAR
## Callable(screen: Vector2) -> height of the ground there, so that zooming
## keeps the hill under the cursor in place; without one, `target_y`.
var height_under: Callable
## Height the target point sits at.
var target_y: float = 0.0
## Turn round the vertical axis, radians in -PI..PI: 0 = north (-z) up,
## positive looks further left.
var yaw: float = 0.0
## The turn a match starts with and the slash key returns to.
var home_yaw: float = 0.0
## Screen pixels at the top and the bottom that panels cover: the whole map
## fits between them.
var covered: Vector2 = Vector2.ZERO
## Cell size of the 2D view, so `zoom_changed` reports the same numbers.
var cell_px: int = 16

var _dragging: bool = false
## Alt went down while the game had the focus and has not come up since: the
## mouse turns the view. Alt+Tab away ends it, whatever the system says later.
var _alt: bool = false
var _to_home: bool = false
## Zoom the wheel asked for (0 = there already), and the screen point and
## ground height that stay in place on the way.
var _zoom_to: float = 0.0
var _zoom_screen: Vector2 = Vector2.ZERO
var _zoom_y: float = 0.0
## Keyboard / edge pan velocity, eased (screen px per second).
var _pan_vel: Vector2 = Vector2.ZERO
var _mouse_inside: bool = true


func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	rotation = Vector3(-deg_to_rad(tilt), yaw, 0.0)
	near = 0.5
	far = DISTANCE * 2.0 + 20.0
	get_window().mouse_entered.connect(func() -> void: _mouse_inside = true)
	get_window().mouse_exited.connect(func() -> void: _mouse_inside = false)
	get_viewport().size_changed.connect(_on_view_resized)


func setup(p_map_size: Vector2, p_target_y: float, p_cell_px: int, p_bounds: Rect2 = Rect2()) -> void:
	map_size = p_map_size
	bounds = p_bounds if p_bounds.has_area() else Rect2(Vector2.ZERO, map_size)
	target_y = p_target_y
	cell_px = p_cell_px
	fit()


## Turns the view home, now and whenever it is asked for.
func set_home(angle: float) -> void:
	home_yaw = angle
	_to_home = false
	set_yaw(angle)


func set_covered(top: float, bottom: float) -> void:
	covered = Vector2(top, bottom)
	fit()


func fit() -> void:
	_zoom_to = 0.0
	var ppc: float = _fit_ppc()
	_apply(ppc, _reach(ppc).get_center())


func min_px_per_cell() -> float:
	return _fit_ppc() * MIN_ZOOM_FACTOR


## Zoom as the 2D view counts it (screen px per world px).
func zoom_2d() -> float:
	return px_per_cell / float(cell_px)


## The pitch at `ppc` pixels per cell: even steps of the wheel are even steps
## of it, and the whole map is always seen from straight above.
func tilt_at(ppc: float) -> float:
	var top: float = TOP_PX_PER_CELL * max_px_per_cell / MAX_PX_PER_CELL
	var low: float = LOW_PX_PER_CELL * max_px_per_cell / MAX_PX_PER_CELL
	if map_size != Vector2.ZERO:
		top = clampf(_fit_ppc(), top, low * 0.5)
	return lerpf(TILT_FAR, TILT_NEAR, clampf(log(ppc / top) / log(low / top), 0.0, 1.0))


## Zooms to `next_ppc` at once, keeping the ground under `screen` where it is.
func zoom_at(next_ppc: float, screen: Vector2) -> void:
	_zoom_to = 0.0
	_zoom_about(next_ppc, screen, _height_at(screen))


## Glides there instead, as the wheel does.
func glide_to(next_ppc: float, screen: Vector2) -> void:
	_zoom_y = _height_at(screen)
	_zoom_screen = screen
	_zoom_to = clampf(next_ppc, min_px_per_cell(), max_px_per_cell)


func _height_at(screen: Vector2) -> float:
	return float(height_under.call(screen)) if height_under.is_valid() else target_y


func _zoom_about(next_ppc: float, screen: Vector2, y: float) -> void:
	var before: Vector3 = ViewMath3D.ray_plane(project_ray_origin(screen), project_ray_normal(screen), y)
	var least: float = min_px_per_cell()
	var z: float = clampf(next_ppc, least, max_px_per_cell)
	var back: float = CameraMath.settle_share(px_per_cell, z, least)
	_apply(z, target)
	var after: Vector3 = ViewMath3D.ray_plane(project_ray_origin(screen), project_ray_normal(screen), y)
	if before != ViewMath3D.NO_HIT and after != ViewMath3D.NO_HIT:
		_apply(z, target + Vector2(before.x - after.x, before.z - after.z))
	if back > 0.0:
		_apply(z, target.lerp(_settled(), back))


## Moves the view so `cells` (a ground point) sits in the middle.
func center_on(cells: Vector2) -> void:
	_apply(px_per_cell, cells)


## Shows `cells_wide` cells across the screen (zoom clamped), centred on
## the ground point `cells`.
func frame(cells: Vector2, cells_wide: float) -> void:
	_zoom_to = 0.0
	_apply(clampf(_view().x / cells_wide, min_px_per_cell(), max_px_per_cell), cells)


func pan_screen(delta: Vector2) -> void:
	var down: float = sin(deg_to_rad(tilt))
	_apply(px_per_cell, target - ViewMath3D.screen_to_ground(Vector2(delta.x, delta.y / down), yaw) / px_per_cell)


## Turns the view to `angle` (radians) round the point in its middle.
func set_yaw(angle: float) -> void:
	yaw = wrapf(angle, -PI, PI)
	rotation = Vector3(-deg_to_rad(tilt), yaw, 0.0)
	if map_size != Vector2.ZERO:
		_apply(maxf(px_per_cell, min_px_per_cell()), target)


## Turns by `degrees`; positive looks further left.
func turn(degrees: float) -> void:
	_to_home = false
	set_yaw(yaw + deg_to_rad(degrees))


## What a point `h` above the ground hides lies this times `h` further on
## (cells, map plane).
func lean() -> Vector2:
	return ViewMath3D.screen_to_ground(Vector2(0.0, -1.0 / tan(deg_to_rad(tilt))), yaw)


func _process(delta: float) -> void:
	if map_size == Vector2.ZERO or not current:
		return
	_turn_by_keys(delta)
	_glide_zoom(delta)
	var dir: Vector2 = Vector2.ZERO
	# Ctrl+A selects all units; it must not scroll.
	if (Input.is_physical_key_pressed(KEY_A) and not Input.is_physical_key_pressed(KEY_CTRL)) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1.0
	var speed: float = KEY_PAN_SPEED
	if dir == Vector2.ZERO and GameSettings.on(&"edge_scroll") and _mouse_inside and not _dragging and not _alt and get_window().has_focus():
		var m: Vector2 = get_viewport().get_mouse_position()
		var view: Vector2 = _view()
		if m.x < EDGE_PX:
			dir.x = -1.0
		elif m.x > view.x - EDGE_PX:
			dir.x = 1.0
		if m.y < EDGE_PX:
			dir.y = -1.0
		elif m.y > view.y - EDGE_PX:
			dir.y = 1.0
		speed = EDGE_PAN_SPEED
	if Input.is_physical_key_pressed(KEY_SHIFT):
		speed *= FAST_PAN
	speed *= GameSettings.number(&"pan_speed") / 100.0
	_pan_vel = CameraMath.smooth_pan(_pan_vel, dir.normalized() * speed, delta)
	if _pan_vel != Vector2.ZERO:
		pan_screen(-_pan_vel * delta)


func _glide_zoom(delta: float) -> void:
	if _zoom_to <= 0.0:
		return
	var left: float = log(_zoom_to / px_per_cell) * exp(-ZOOM_GLIDE * delta)
	if absf(left) < 0.002:
		left = 0.0
	_zoom_about(_zoom_to * exp(-left), _zoom_screen, _zoom_y)
	if left == 0.0:
		_zoom_to = 0.0


func _turn_by_keys(delta: float) -> void:
	var way: float = 0.0
	if Input.is_physical_key_pressed(TURN_LEFT_KEY):
		way += 1.0
	if Input.is_physical_key_pressed(TURN_RIGHT_KEY):
		way -= 1.0
	if way != 0.0:
		turn(way * KEY_TURN_SPEED * delta)
	elif _to_home:
		var left: float = wrapf(home_yaw - yaw, -PI, PI)
		var step: float = deg_to_rad(HOME_TURN_SPEED) * delta
		_to_home = absf(left) > step
		set_yaw(yaw + signf(left) * step if _to_home else home_yaw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_alt = false
		_dragging = false


## Before the panels, so that the view goes on turning under them. A drag with
## the left or right button (a box, a line, an arrow) keeps the view still.
func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.keycode == KEY_ALT:
		_alt = key.pressed
		return
	var mm: InputEventMouseMotion = event as InputEventMouseMotion
	if mm != null and current and map_size != Vector2.ZERO:
		var by: float = mouse_turn(mm)
		if by != 0.0:
			turn(by)


## Degrees the mouse movement `mm` turns the view.
func mouse_turn(mm: InputEventMouseMotion) -> float:
	_alt = _alt and mm.alt_pressed
	if not _alt or _dragging or mm.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT) != 0:
		return 0.0
	# The near ground follows the mouse.
	return -mm.relative.x * DRAG_TURN


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if current and key != null and key.pressed and not key.echo and key.physical_keycode == HOME_KEY:
		_to_home = true
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not current:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					var steps: float = mb.factor if mb.factor > 0.0 else 1.0
					var dir_sign: float = 1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
					if mb.alt_pressed:
						turn(WHEEL_TURN * dir_sign * steps)
					else:
						glide_to((_zoom_to if _zoom_to > 0.0 else px_per_cell) * pow(WHEEL_STEP, dir_sign * steps), mb.position)
					get_viewport().set_input_as_handled()
			MOUSE_BUTTON_MIDDLE:
				_dragging = mb.pressed and not mb.alt_pressed
			MOUSE_BUTTON_LEFT:
				if mb.pressed and Input.is_physical_key_pressed(KEY_SPACE):
					_dragging = true
					get_viewport().set_input_as_handled()
				elif not mb.pressed and _dragging:
					_dragging = false
					get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		pan_screen((event as InputEventMouseMotion).relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMagnifyGesture:
		var g: InputEventMagnifyGesture = event
		zoom_at(px_per_cell * g.factor, g.position)
	elif event is InputEventPanGesture:
		pan_screen(-(event as InputEventPanGesture).delta * 20.0)


func _apply(ppc: float, at: Vector2) -> void:
	var changed: bool = not is_equal_approx(ppc, px_per_cell)
	px_per_cell = ppc
	tilt = tilt_at(ppc)
	rotation = Vector3(-deg_to_rad(tilt), yaw, 0.0)
	var view: Vector2 = _view()
	size = view.y / ppc
	target = at.clamp(bounds.position, bounds.end)
	var look: Vector3 = Vector3(target.x, target_y, target.y)
	position = look + basis.z * DISTANCE
	if changed:
		zoom_changed.emit(zoom_2d())


## Ground the camera shows (cells), a little more than fits on the screen.
func seen() -> Rect2:
	var shown: Vector2 = ViewMath3D.turned_extent(ViewMath3D.footprint(_view(), size, tilt), yaw)
	return Rect2(target - shown * 0.5, shown).grow(SEEN_MARGIN)


func _fit_ppc() -> float:
	var view: Vector2 = _view()
	view.y -= covered.x + covered.y
	return view.y / ViewMath3D.fit_size(view, ViewMath3D.turned_extent(bounds.size, yaw), TILT_FAR)


## The nearest point to look at from which the screen shows no more beyond the
## map than the panels at the top and bottom hide; zooming out ends there.
func _settled() -> Vector2:
	return ViewMath3D.clamp_target_in(target, ViewMath3D.turned_footprint(ViewMath3D.footprint(_view(), size, tilt), yaw), _reach(px_per_cell))


## The map and the room for the panels at `ppc` pixels per cell.
func _reach(ppc: float) -> Rect2:
	var room: Vector2 = covered / (ppc * sin(deg_to_rad(tilt_at(ppc))))
	return ViewMath3D.with_room(bounds, room.x, room.y, yaw)


func _view() -> Vector2:
	return get_viewport().get_visible_rect().size


func _on_view_resized() -> void:
	if map_size != Vector2.ZERO:
		_apply(maxf(px_per_cell, min_px_per_cell()), target)
