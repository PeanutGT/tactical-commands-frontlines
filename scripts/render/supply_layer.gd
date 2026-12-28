class_name SupplyLayer
extends Sprite2D
## The player's own supply range in the 2D view (the L key, like the 3D
## ground tint): blue over ground in supply, red over ground cut off, a
## brighter line on the edge. One texel per cell (SupplyNet.image), filtered
## so the edge is soft. A white line marks the border of the control zone
## (ZoneImage).

const SHADER_CODE: String = """
shader_type canvas_item;
uniform vec4 inside : source_color = vec4(0.3, 0.6, 1.0, 0.14);
uniform vec4 outside : source_color = vec4(1.0, 0.3, 0.25, 0.1);
uniform vec4 edge : source_color = vec4(1.0, 0.95, 0.7, 0.55);
uniform sampler2D zone : hint_default_black, filter_linear, repeat_disable;
uniform bool zone_shown = false;
uniform vec4 zone_line : source_color = vec4(1.0, 1.0, 1.0, 1.0);
void fragment() {
	float s = texture(TEXTURE, UV).r;
	float e = 1.0 - smoothstep(0.0, 0.25, abs(s - 0.5));
	vec4 c = mix(outside, inside, step(0.5, s));
	COLOR = mix(c, edge, e);
	if (zone_shown) {
		float z = texture(zone, UV).r;
		float px = abs(z - 0.5) / max(fwidth(z), 0.0001);
		COLOR = mix(COLOR, vec4(0.03, 0.02, 0.0, 0.75), 1.0 - smoothstep(2.6, 3.6, px));
		COLOR = mix(COLOR, zone_line, 1.0 - smoothstep(1.1, 2.1, px));
	}
}
"""

var sim: Simulation
var side: int = GameMap.Side.PLAYER
var _revision: int = -1
var _tex: ImageTexture
## Whether the border of the control zone is drawn too.
var zone_shown: bool = false
var _zone: ZoneImage = ZoneImage.new()
var _zone_tex: ImageTexture
var _zone_revision: int = -1
var _zone_side: int = -1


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
	if sim == null or not is_visible_in_tree():
		return
	_refresh_zone()
	if sim.supply.revision == _revision:
		return
	_revision = sim.supply.revision
	var img: Image = sim.supply.image(side)
	if _tex == null or _tex.get_size() != Vector2(img.get_size()):
		_tex = ImageTexture.create_from_image(img)
		texture = _tex
	else:
		_tex.update(img)


func _refresh_zone() -> void:
	var mat: ShaderMaterial = material as ShaderMaterial
	mat.set_shader_parameter("zone_shown", zone_shown)
	if not zone_shown or (ZoneImage.revision(sim) == _zone_revision and _zone_side == side):
		return
	_zone_revision = ZoneImage.revision(sim)
	_zone_side = side
	_zone_tex = ImageTexture.create_from_image(_zone.draw(sim, side))
	mat.set_shader_parameter("zone", _zone_tex)
