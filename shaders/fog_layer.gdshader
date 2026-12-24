shader_type canvas_item;
// Fog of war over the 2D map (FogLayer): black, as dark as fog.gdshaderinc
// says. Its uniforms: `fog` (Vision.Fog per cell), `fog_unexplored` and
// `fog_explored` (darkness of ground never seen, and seen before).
#include "res://shaders/fog.gdshaderinc"

void fragment() {
	COLOR = vec4(0.0, 0.0, 0.0, fog_dark(UV));
}
