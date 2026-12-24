class_name CameraRig3D
extends Camera3D
## Camera of the 3D view (docs/map_3d_plan.md section 6.2): orthographic,
## tilted TILT_DEG down from level, turned `yaw` round the vertical axis by
## the player. Pan and zoom as the 2D CameraController: wheel (or pinch)
## zooms at the cursor; middle-drag or Space + left-drag pans; WASD / arrow
## keys and screen-edge scrolling pan, always along the screen. Alt +
## middle-drag, Alt + wheel or holding , / . turns the view round the middle
## of the screen; the slash key turns it back north up. The view stays on the map.

signal zoom_changed(zoom: float)

## Pitch, measured from the ground: 90 looks straight down.
const TILT_DEG: float = 75.0
const TURN_LEFT_KEY: Key = KEY_COMMA
const TURN_RIGHT_KEY: Key = KEY_PERIOD
const NORTH_KEY: Key = KEY_SLASH
## Turning speed: held key (degrees per second), Alt + drag (degrees per
## pixel), Alt + wheel (degrees per step), and back to north (per second).
const KEY_TURN_SPEED: float = 90.0
const DRAG_TURN: float = 0.3
const WHEEL_TURN: float = 15.0
const NORTH_TURN_SPEED: float = 540.0
## Screen pixels per cell at the closest zoom (as the 2D view's MAX_ZOOM ×
## cell_px).
const MAX_PX_PER_CELL: float = 64.0
## Zooming out stops a little past "whole map fits".
const MIN_ZOOM_FACTOR: float = 0.9
const WHEEL_STEP: float = 1.15
const KEY_PAN_SPEED: float = 900.0  # screen px per second
const EDGE_PX: float = 14.0
const EDGE_PAN_SPEED: float = 800.0
## Holding Shift multiplies keyboard / edge pan speed by this (wide maps).
const FAST_PAN: float = 2.5
## How far back the camera sits from the point it looks at (any distance
## works for an orthographic view; it only has to clear the hills).
const DISTANCE: float = 60.0

## Map size in cells; ZERO until setup.
var map_size: Vector2 = Vector2.ZERO
## Area (cells) the view stays inside: the playable ground and an edge
## around it; the whole map when the map has no playable-area mask.
var bounds: Rect2 = Rect2()
## Ground point (cells) in the middle of the view.
var target: Vector2 = Vector2.ZERO
## Screen pixels per cell; what the 2D view calls zoom × cell_px.
var px_per_cell: float = 8.0
## Height the target point sits at.
var target_y: float = 0.0
## Turn round the vertical axis, radians in -PI..PI: 0 = north (-z) up,
## positive looks further left.
var yaw: float = 0.0
## Cell size of the 2D view, so `zoom_changed` reports the same numbers.
var cell_px: int = 16

var _dragging: bool = false
var _turning: bool = false
var _to_north: bool = false
## Where the view was last asked to look, before it was kept on the map, so
## turning there and back near the edge ends where it began.
var _asked: Vector2 = Vector2.ZERO
## Keyboard / edge pan velocity, eased (screen px per second).
var _pan_vel: Vector2 = Vector2.ZERO
var _mouse_inside: bool = true


func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	rotation = Vector3(-deg_to_rad(TILT_DEG), yaw, 0.0)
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


func fit() -> void:
	_apply(_fit_ppc(), bounds.get_center())


func min_px_per_cell() -> float:
	return _fit_ppc() * MIN_ZOOM_FACTOR


## Zoom as the 2D view counts it (screen px per world px).
func zoom_2d() -> float:
	return px_per_cell / float(cell_px)


## Zooms to `next_ppc` keeping the ground under `screen` where it is.
func zoom_at(next_ppc: float, screen: Vector2) -> void:
	var before: Vector3 = ViewMath3D.ray_plane(project_ray_origin(screen), project_ray_normal(screen), target_y)
	var z: float = clampf(next_ppc, min_px_per_cell(), MAX_PX_PER_CELL)
	_apply(z, target)
	var after: Vector3 = ViewMath3D.ray_plane(project_ray_origin(screen), project_ray_normal(screen), target_y)
	if before != ViewMath3D.NO_HIT and after != ViewMath3D.NO_HIT:
		_apply(z, target + Vector2(before.x - after.x, before.z - after.z))


## Moves the view so `cells` (a ground point) sits in the middle.
func center_on(cells: Vector2) -> void:
	_apply(px_per_cell, cells)


## Shows `cells_wide` cells across the screen (zoom clamped), centred on
## the ground point `cells`.
func frame(cells: Vector2, cells_wide: float) -> void:
	_apply(clampf(_view().x / cells_wide, min_px_per_cell(), MAX_PX_PER_CELL), cells)


func pan_screen(delta: Vector2) -> void:
	var down: float = sin(deg_to_rad(TILT_DEG))
	_apply(px_per_cell, target - ViewMath3D.screen_to_ground(Vector2(delta.x, delta.y / down), yaw) / px_per_cell)


## Turns the view to `angle` (radians) round the point in its middle.
func set_yaw(angle: float) -> void:
	yaw = wrapf(angle, -PI, PI)
	rotation = Vector3(-deg_to_rad(TILT_DEG), yaw, 0.0)
	if map_size != Vector2.ZERO:
		_apply(maxf(px_per_cell, min_px_per_cell()), _asked)


## Turns by `degrees`; positive looks further left.
func turn(degrees: float) -> void:
	_to_north = false
	set_yaw(yaw + deg_to_rad(degrees))


## What a point `h` above the ground hides lies this times `h` further on
## (cells, map plane).
func lean() -> Vector2:
	return ViewMath3D.screen_to_ground(Vector2(0.0, -1.0 / tan(deg_to_rad(TILT_DEG))), yaw)


func _process(delta: float) -> void:
	if map_size == Vector2.ZERO or not current:
		return
	_turn_by_keys(delta)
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
	if dir == Vector2.ZERO and _mouse_inside and not _dragging and not _turning and get_window().has_focus():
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
	_pan_vel = CameraMath.smooth_pan(_pan_vel, dir.normalized() * speed, delta)
	if _pan_vel != Vector2.ZERO:
		pan_screen(-_pan_vel * delta)


func _turn_by_keys(delta: float) -> void:
	var way: float = 0.0
	if Input.is_physical_key_pressed(TURN_LEFT_KEY):
		way += 1.0
	if Input.is_physical_key_pressed(TURN_RIGHT_KEY):
		way -= 1.0
	if way != 0.0:
		turn(way * KEY_TURN_SPEED * delta)
	elif _to_north:
		set_yaw(move_toward(yaw, 0.0, deg_to_rad(NORTH_TURN_SPEED) * delta))
		_to_north = yaw != 0.0


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if current and key != null and key.pressed and not key.echo and key.physical_keycode == NORTH_KEY:
		_to_north = true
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
						zoom_at(px_per_cell * pow(WHEEL_STEP, dir_sign * steps), mb.position)
					get_viewport().set_input_as_handled()
			MOUSE_BUTTON_MIDDLE:
				_turning = mb.pressed and mb.alt_pressed
				_dragging = mb.pressed and not mb.alt_pressed
			MOUSE_BUTTON_LEFT:
				if mb.pressed and Input.is_physical_key_pressed(KEY_SPACE):
					_dragging = true
					get_viewport().set_input_as_handled()
				elif not mb.pressed and _dragging:
					_dragging = false
					get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _turning:
		# The near ground follows the mouse.
		turn(-(event as InputEventMouseMotion).relative.x * DRAG_TURN)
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
	var view: Vector2 = _view()
	size = view.y / ppc
	_asked = at
	target = ViewMath3D.clamp_target_in(at, ViewMath3D.turned_footprint(ViewMath3D.footprint(view, size, TILT_DEG), yaw), bounds)
	var look: Vector3 = Vector3(target.x, target_y, target.y)
	position = look + basis.z * DISTANCE
	if changed:
		zoom_changed.emit(zoom_2d())


func _fit_ppc() -> float:
	var view: Vector2 = _view()
	return view.y / ViewMath3D.fit_size(view, ViewMath3D.turned_extent(bounds.size, yaw), TILT_DEG)


func _view() -> Vector2:
	return get_viewport().get_visible_rect().size


func _on_view_resized() -> void:
	if map_size != Vector2.ZERO:
		_apply(maxf(px_per_cell, min_px_per_cell()), target)
