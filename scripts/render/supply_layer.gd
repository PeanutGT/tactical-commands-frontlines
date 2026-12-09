class_name SupplyLayer
extends Sprite2D
## The supply range in the 2D view (the L key, like the 3D ground tint):
## blue over ground in supply, red over ground cut off, a brighter line on
## the edge. One texel per cell, filtered so the edge is soft.

const SHADER_CODE: String = """
shader_type canvas_item;
uniform vec4 inside : source_color = vec4(0.3, 0.6, 1.0, 0.14);
uniform vec4 outside : source_color = vec4(1.0, 0.3, 0.25, 0.1);
uniform vec4 edge : source_color = vec4(1.0, 0.95, 0.7, 0.55);
void fragment() {
	float s = texture(TEXTURE, UV).r;
	float e = 1.0 - smoothstep(0.0, 0.25, abs(s - 0.5));
	vec4 c = mix(outside, inside, step(0.5, s));
	COLOR = mix(c, edge, e);
}
"""

var sim: Simulation
var side: int = GameMap.Side.PLAYER
var _revision: int = -1
var _tex: ImageTexture


func setup(p_sim: Simulation, style: StylePack) -> void:
	sim = p_sim
	centered = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	scale = Vector2.ONE * float(style.cell_px)
	var sh: Shader = Shader.new()
	sh.code = SHADER_CODE
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = sh
	material = mat
	_revision = -1


func _process(_delta: float) -> void:
	if sim == null or not is_visible_in_tree() or sim.supply.revision == _revision:
		return
	_revision = sim.supply.revision
	var img: Image = Image.create_from_data(sim.map.width, sim.map.height, false, Image.FORMAT_L8, sim.supply.supplied[side])
	if _tex == null or _tex.get_size() != Vector2(img.get_size()):
		_tex = ImageTexture.create_from_image(img)
		texture = _tex
	else:
		_tex.update(img)
