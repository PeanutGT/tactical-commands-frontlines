class_name UnitPreview
extends SubViewportContainer
## A unit type's own models on a turntable: one of its vehicles, or the men
## of the squad with what they carry. It turns by itself; dragging turns it
## by hand.
##
## Nodes made here:
## - UnitPreview (SubViewportContainer: stretch)
##   - View (SubViewport: own_world_3d)
##     - WorldEnvironment, DirectionalLight3D, Camera3D (perspective)
##     - Table (Node3D: a disc and the models)

const SPIN: float = 0.45
const DRAG_TURN: float = 0.01
const TILT_DEG: float = 24.0
const FOV: float = 30.0
const MAN_GAP: float = 1.25
const PER_ROW: int = 5

var _view: SubViewport
var _camera: Camera3D
var _table: Node3D
var _paint: ShaderMaterial
var _car_paint: ShaderMaterial
var _held: bool = false
## The men who breathe (ManModels), and the time they are at.
var _breathing: Array[MultiMesh] = []
var _breathing_clips: Array[ManModels.Clip] = []
var _clock: float = 0.0


func _init() -> void:
	stretch = true
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_view)
	_view.add_child(make_environment(Color(0.075, 0.085, 0.095)))
	_view.add_child(make_sun())
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.rotation_degrees.x = -TILT_DEG
	_view.add_child(_camera)
	_camera.make_current()
	_table = Node3D.new()
	_view.add_child(_table)
	_paint = ShaderMaterial.new()
	_paint.shader = preload("res://shaders/unit_model.gdshader")
	_car_paint = Soldiers3D.vehicle_material()


static func make_environment(sky: Color) -> WorldEnvironment:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.8, 0.84)
	env.ambient_light_energy = 0.55
	var out: WorldEnvironment = WorldEnvironment.new()
	out.environment = env
	return out


static func make_sun() -> DirectionalLight3D:
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	return sun


func show_type(id: StringName) -> void:
	for c: Node in _table.get_children():
		_table.remove_child(c)
		c.queue_free()
	_table.rotation.y = -0.7
	_breathing.clear()
	_breathing_clips.clear()
	var t: UnitType = UnitType.of(id)
	var radius: float = _add_men(t) if t.kind == UnitType.Kind.INFANTRY else _add_car(id)
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = radius * 1.12
	disc.bottom_radius = radius * 1.18
	disc.height = radius * 0.06
	disc.radial_segments = 64
	var stone: StandardMaterial3D = StandardMaterial3D.new()
	stone.albedo_color = UiTheme.GRAPHITE_LIGHT
	disc.material = stone
	var base: MeshInstance3D = MeshInstance3D.new()
	base.mesh = disc
	base.position.y = -disc.height * 0.5
	_table.add_child(base)
	var back: float = radius * 1.25 / tan(deg_to_rad(FOV * 0.5))
	_camera.position = Vector3(0.0, radius * 0.25, 0.0) + _camera.basis.z * back


## Both return how far the models reach from the middle, metres.
func _add_car(id: StringName) -> float:
	var c: UnitModels.Car = UnitModels.close_car(id)
	_put(c.hull, Transform3D.IDENTITY, _car_paint)
	var box: AABB = c.hull.get_aabb()
	if c.turret != null:
		_put(c.turret, Transform3D(Basis.IDENTITY, c.mount), _car_paint)
		box = box.merge(AABB(c.turret.get_aabb().position + c.mount, c.turret.get_aabb().size))
	return maxf(maxf(-box.position.z, box.end.z), maxf(-box.position.x, box.end.x))


func _add_men(t: UnitType) -> float:
	var men: Array[UnitModels.Man] = men_of(t)
	var rows: int = ceili(float(men.size()) / PER_ROW)
	var reach: float = 0.9
	for i: int in men.size():
		var row: int = i / PER_ROW
		var wide: int = mini(PER_ROW, men.size() - row * PER_ROW)
		var at: Vector3 = Vector3((i % PER_ROW - (wide - 1) * 0.5) * MAN_GAP, 0.0, ((rows - 1) * 0.5 - row) * MAN_GAP * 1.2)
		if ManModels.has(men[i]):
			_breathing.append(_put(ManModels.mesh(men[i]), Transform3D(Basis.IDENTITY, at), ManModels.material()))
			_breathing_clips.append(ManMotion.clip_of(Soldier.Stance.STAND, &"ready", men[i]))
		else:
			_put(UnitModels.man(men[i], UnitModels.Pose.STAND), Transform3D(Basis.IDENTITY, at))
		reach = maxf(reach, at.length() + 0.7)
	_breathe()
	return reach


func _breathe() -> void:
	for i: int in _breathing.size():
		_breathing[i].set_instance_custom_data(0, ManModels.custom_of(GameMap.Side.PLAYER, _breathing_clips[i].row(_clock + i * 0.7)))


## Who stands in a full squad of `t`, as Simulation.spawn_squad makes it.
static func men_of(t: UnitType) -> Array[UnitModels.Man]:
	var out: Array[UnitModels.Man] = []
	var rifles: bool = SquadLoadout.is_rifle_card(t.id)
	for i: int in t.figures:
		if not rifles and (i > 0 or SquadLoadout.ALL_CARRY.has(t.id)):
			out.append(UnitModels.TEAM_MEN[t.id])
		elif rifles and i == 1 and t.figures >= Simulation.SQUAD_MG_FROM:
			out.append(UnitModels.Man.MG)
		elif rifles and i == t.figures - 1 and t.figures >= Simulation.SQUAD_MEDIC_FROM:
			out.append(UnitModels.Man.MEDIC)
		else:
			out.append(UnitModels.Man.LEADER if i == 0 else UnitModels.Man.RIFLE)
	return out


## The unit shader reads the side from the instance data of a MultiMesh.
func _put(mesh: Mesh, at: Transform3D, paint: Material = _paint) -> MultiMesh:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, at)
	mm.set_instance_color(0, Color.WHITE)
	mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, GameMap.Side.PLAYER) if paint == _car_paint else Color(Soldiers3D.SIDE_COLORS[GameMap.Side.PLAYER], 0.0))
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = paint
	_table.add_child(node)
	return mm


func _process(delta: float) -> void:
	if not _breathing.is_empty() and is_visible_in_tree():
		_clock += delta
		_breathe()
	if not _held and is_visible_in_tree():
		_table.rotate_y(SPIN * delta)


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_held = mb.pressed
		accept_event()
	elif _held and event is InputEventMouseMotion:
		_table.rotate_y((event as InputEventMouseMotion).relative.x * DRAG_TURN)
		accept_event()
