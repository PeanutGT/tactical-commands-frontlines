shader_type canvas_item;
// Ground picture of the minimap under the viewing side's fog. TEXTURE = the
// ground, one texel per cell; UV runs over the whole map (the part shown is
// picked by draw_texture_rect_region). `fog`, `fog_unexplored`,
// `fog_explored`: see fog.gdshaderinc.
#include "res://shaders/fog.gdshaderinc"

void fragment() {
	COLOR = vec4(texture(TEXTURE, UV).rgb * (1.0 - fog_dark(UV)), 1.0);
}
