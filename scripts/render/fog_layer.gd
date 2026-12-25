class_name FogLayer
extends Sprite2D
## Draws one side's fog of war over the map: black where it has never looked,
## dimmed where it has looked before, clear where it sees now. The table of
## Vision goes to the graphics card as it is, one byte per cell; shaders turn
## it into darkness (fog.gdshaderinc), with soft edges.

const SHADER: Shader = preload("res://shaders/fog_layer.gdshader")

## GameMap.Side, or Viewer.ALL for no fog at all.
var view_side: int = GameMap.Side.PLAYER:
	set(side):
		view_side = side
		_revision = -1

var _sim: Simulation
var _img: Image
var _tex: ImageTexture
var _revision: int = -1


func setup(sim: Simulation, style: StylePack) -> void:
	_sim = sim
	_img = Image.create_empty(sim.map.width, sim.map.height, false, Image.FORMAT_L8)
	_tex = ImageTexture.create_from_image(_img)
	texture = _tex
	centered = false
	scale = Vector2(style.cell_px, style.cell_px)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = SHADER
	material = mat
	set_uniforms(mat, _tex, style)
	_refresh()


## Gives `mat` (a shader with fog.gdshaderinc) the fog in `tex`.
static func set_uniforms(mat: ShaderMaterial, tex: Texture2D, style: StylePack) -> void:
	mat.set_shader_parameter("fog", tex)
	mat.set_shader_parameter("fog_unexplored", style.fog_unexplored)
	mat.set_shader_parameter("fog_explored", style.fog_explored)


func _process(_delta: float) -> void:
	if _sim != null and _sim.vision.revision != _revision:
		_refresh()


func _refresh() -> void:
	_revision = _sim.vision.revision
	_img.set_data(_sim.map.width, _sim.map.height, false, Image.FORMAT_L8, Viewer.fog(_sim.vision, view_side))
	_tex.update(_img)
