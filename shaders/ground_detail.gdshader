shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// Reeds, grass tufts and stones of the 3D view (GroundDetail3D), one MultiMesh
// per kind and chunk. COLOR = paint of the vertex x paint of the instance;
// UV.y = how much the wind moves it (0 at the root).

// Map size in cells.
uniform vec2 map_size = vec2(1.0);
#include "res://shaders/fog.gdshaderinc"
// Playable area, 1 = in play; `outside_dim` darkens and greys the rest.
uniform sampler2D play_area : hint_default_white, filter_linear;
uniform float outside_dim : hint_range(0.0, 1.0) = 0.55;
// How far the wind bends the tips, in cells, and how fast.
uniform float wind = 0.03;
uniform float wind_pace = 1.6;

varying vec3 at;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wind_pace + root.x * 0.6 + root.z * 0.35;
	vec3 push = vec3(sin(t) + 0.4 * sin(t * 2.3), 0.0, 0.6 * cos(t * 0.7)) * wind * UV.y;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
	// Lit like the ground it grows on, not blade by blade.
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), UV.x));
}

void fragment() {
	vec2 uv = at.xz / map_size;
	vec3 col = COLOR.rgb;
	float out_of_play = 1.0 - texture(play_area, uv).r;
	col = mix(col, vec3(dot(col, vec3(0.3, 0.59, 0.11))) * (1.0 - outside_dim), out_of_play);
	ALBEDO = col * (1.0 - fog_dark(uv));
	ROUGHNESS = 1.0;
	// Both sides of a blade face up.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
