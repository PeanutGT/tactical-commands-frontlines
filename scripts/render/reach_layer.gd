class_name ReachLayer
extends Sprite2D
## Sight (thin pale edge) and range (strong edge) of the units in `ids` on
## the ground, in both views: it lies on the decal layer. Nothing shows for
## more than MOST_CARDS cards at once. Works from UnitReach.

const REFRESH_SEC: float = 0.2
const MOST_CARDS: int = 4
const SHADER: Shader = preload("res://shaders/unit_reach.gdshader")

var _sim: Simulation
var _layer: UnitLayer
var _ids: Dictionary[int, bool]
var _wait: float = 0.0
var _key: Array = []
var _cell_px: float = 1.0


## `ids`: UnitLayer.selected or UnitLayer.inspected.
func setup(sim: Simulation, layer: UnitLayer, ids: Dictionary[int, bool], style: StylePack, sight: Color, reach: Color) -> void:
	_sim = sim
	_layer = layer
	_ids = ids
	_key = []
	_cell_px = float(style.cell_px)
	centered = false
	visible = false
	visibility_layer = Battle3D.DECAL_LAYER
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	scale = Vector2.ONE * _cell_px * UnitReach.SMOOTH
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("sight", sight)
	mat.set_shader_parameter("reach", reach)
	material = mat


func _process(delta: float) -> void:
	if _sim == null:
		return
	_wait -= delta
	if _wait > 0.0 and not _ids.is_empty():
		return
	_wait = REFRESH_SEC
	refresh()


## Texels drawn per screen pixel, so that the edges keep their width.
func set_texels(per_px: float) -> void:
	if material != null:
		(material as ShaderMaterial).set_shader_parameter("texels", per_px)


func refresh() -> void:
	var from: Array[UnitReach.Post] = []
	if _cards() <= MOST_CARDS:
		from = UnitReach.posts(_sim, _layer.view_side, PackedInt32Array(_ids.keys()))
	visible = not from.is_empty()
	if not visible:
		_key = []
		return
	var key: Array = [_sim.map_revision, _sim.vision.smoke_zones.duplicate()]
	for p: UnitReach.Post in from:
		key.append(p.key())
	if key == _key:
		return
	_key = key
	var r: UnitReach = UnitReach.of(_sim.vision, from)
	texture = ImageTexture.create_from_image(r.image())
	position = Vector2(r.area.position) * _cell_px


func _cards() -> int:
	var cards: Dictionary[int, bool] = {}
	for id: int in _ids:
		var e: GroupUnit = _sim.any_unit(id)
		if e != null:
			cards[e.section_key()] = true
	return cards.size()
