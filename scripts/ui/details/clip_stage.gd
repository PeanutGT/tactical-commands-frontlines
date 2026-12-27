class_name ClipStage
extends SubViewportContainer
## Plays a UnitClip over and over in a small 3D picture of its own: a real
## match on the clip map, drawn with the battle view's parts, with nobody at
## the controls. The ground is built once and kept between clips.
##
## Nodes made here:
## - ClipStage (SubViewportContainer: stretch)
##   - View (SubViewport: own_world_3d)
##     - WorldEnvironment, DirectionalLight3D, Camera3D (orthographic)
##     - Terrain3D, Scenery3D, Soldiers3D, Rounds3D
##   - Bars (Control: health over every squad and vehicle)
##   - Veil (ColorRect: dark while a take is set up)

const TILT_DEG: float = 58.0
const DISTANCE: float = 60.0
const FADE_SEC: float = 0.35
## The camera glides to a new shot this quickly; far ones are cut to.
const CUT_CELLS: float = 12.0
## At most this many ticks are caught up in one frame.
const MOST_TICKS: int = 4
const BAR: Vector2 = Vector2(34, 4)

var clip: UnitClip
var _style: StylePack = StylePack.nato()
var _sim: Simulation
var _members: Array[Array] = []
var _view: SubViewport
var _camera: Camera3D
var _terrain: Terrain3D
var _scenery: Scenery3D
var _soldiers: Soldiers3D
var _rounds: Rounds3D
var _bars: Control
var _veil: ColorRect
var _note: Label
var _clock: float = 0.0
var _owed: float = 0.0
## Frames until the waiting take is set up, so the dark veil shows first.
var _wait: int = 0
## Worker task setting up the next take, -1 for none. Nothing else steps a
## match meanwhile.
var _task: int = -1


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_view)
	_view.add_child(UnitPreview.make_environment(Color(0.1, 0.12, 0.09)))
	_view.add_child(UnitPreview.make_sun())
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 0.5
	_camera.far = DISTANCE * 2.0 + 20.0
	_camera.rotation_degrees.x = -TILT_DEG
	_view.add_child(_camera)
	_camera.make_current()
	_bars = Control.new()
	_bars.clip_contents = true
	_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars.draw.connect(_draw_bars)
	add_child(_bars)
	_veil = ColorRect.new()
	_veil.color = Color.BLACK
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	_note = Label.new()
	_note.text = "載入中…"
	_note.set_anchors_preset(Control.PRESET_FULL_RECT)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_veil.add_child(_note)


func play(p_clip: UnitClip) -> void:
	stop()
	clip = p_clip
	_note.visible = true
	_cue()


## Ends the clip and lets its match go.
func stop() -> void:
	_join()
	clip = null
	if _sim != null:
		_sim.dispose()
		_sim = null


func _exit_tree() -> void:
	stop()


func _join() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _cue() -> void:
	_wait = 3
	_veil.modulate.a = 1.0


func _process(delta: float) -> void:
	if clip == null or not is_visible_in_tree():
		return
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			_task = WorkerThreadPool.add_task(_prepare)
		return
	if _task >= 0:
		if WorkerThreadPool.is_task_completed(_task):
			_join()
			_begin()
		return
	# The long frame a take is set up in does not count.
	delta = minf(delta, 0.1)
	_clock += delta
	_owed = minf(_owed + delta * Simulation.TICK_RATE, MOST_TICKS)
	while _owed >= 1.0:
		_owed -= 1.0
		clip.step(_sim, _members)
	_veil.modulate.a = maxf(1.0 - _clock / FADE_SEC, 1.0 - (clip.length - _clock) / FADE_SEC)
	_look(delta)
	_soldiers.refresh(delta)
	_rounds.refresh(delta)
	_bars.queue_redraw()
	if _clock >= clip.length:
		_note.visible = false
		_cue()


## Sets up a fresh take of the clip; half a second's work, off the main thread.
func _prepare() -> void:
	if _sim != null:
		_sim.dispose()
	_members = []
	_sim = clip.make_match(_members)
	for i: int in roundi(clip.start * Simulation.TICK_RATE):
		clip.step(_sim, _members)


## Puts the prepared take on the stage.
func _begin() -> void:
	if _terrain == null:
		_terrain = Terrain3D.new()
		_view.add_child(_terrain)
		_terrain.build(_sim.map, _style)
		_scenery = Scenery3D.new()
		_view.add_child(_scenery)
		_soldiers = Soldiers3D.new()
		_view.add_child(_soldiers)
		_rounds = Rounds3D.new()
		_view.add_child(_rounds)
	# Whatever the last take broke stands again.
	_scenery.setup(_sim.map, _terrain.field)
	_scenery.start_match(_sim.scenery)
	_scenery.set_lean(Vector2(0.0, -1.0 / tan(deg_to_rad(TILT_DEG))))
	_soldiers.setup(_sim.squad_world(), _terrain.field)
	_rounds.setup(_sim.squad_world(), _terrain.field)
	_clock = 0.0
	_owed = 0.0
	_look(-1.0)


## Points the camera at the shot of the moment; `delta` below 0 jumps there.
func _look(delta: float) -> void:
	var s: UnitClip.Shot = clip.shot_at(_clock)
	var up: float = _terrain.field.stand_at(s.at)
	var want: Vector3 = Vector3(s.at.x, up, s.at.y) + _camera.basis.z * DISTANCE
	if delta < 0.0 or _camera.position.distance_to(want) > CUT_CELLS:
		_camera.position = want
	else:
		_camera.position = _camera.position.lerp(want, 1.0 - exp(-3.0 * delta))
	var box: Vector2 = Vector2(_view.size)
	_camera.size = s.wide * box.y / maxf(box.x, 1.0)
	var ppc: float = box.x / s.wide
	_soldiers.set_zoom(ppc)
	_rounds.set_zoom(ppc)
	_scenery.set_zoom(ppc)
	_terrain.detail.set_zoom(ppc)


## Health of every squad and vehicle still in the fight.
func _draw_bars() -> void:
	if _sim == null or clip == null or _soldiers == null or _wait > 0 or _task >= 0:
		return
	var mpc: float = _sim.map.config.meters_per_cell
	for u: GroupUnit in UnitClip.units_in(_sim):
		var sq: Squad = u as Squad
		var v: CombatVehicle = u as CombatVehicle
		if (v != null and v.dead) or (sq != null and (sq.is_wiped_out() or sq.riding != null)):
			continue
		var c: Vector2 = (sq.center if sq != null else v.ground_pos()) / mpc
		var at: Vector2 = _camera.unproject_position(Vector3(c.x, _terrain.field.stand_at(c), c.y))
		var r: Rect2 = Rect2((at + Vector2(-BAR.x * 0.5, -46.0 if sq != null else -34.0)).round(), BAR)
		_bars.draw_rect(r.grow(1.0), Color(0, 0, 0, 0.7))
		_bars.draw_rect(Rect2(r.position, Vector2(BAR.x * u.strength(), BAR.y)), UiTheme.side_color(u.side))
