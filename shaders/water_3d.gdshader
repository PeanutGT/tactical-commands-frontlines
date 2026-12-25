shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert, specular_disabled;
// Rivers, ponds and fords of the 3D view (Water3D): a flat face below the
// banks. Depth comes from the same masks the ground is shaped by, so nothing
// is read back from the screen. Every effect uses the world direction of the
// view and the sun, so it holds whichever way the camera turns.

#include "res://shaders/surface.gdshaderinc"
// Ripple normals, tiling: RG broad waves, BA fine ones.
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
// One texel per cell. RG: the current, direction x speed, 1 = the usual speed;
// B: cells to the nearest bank.
uniform sampler2D current : filter_linear, repeat_disable;
// Cells the water runs in a second at speed 1.
uniform float flow_speed : hint_range(0.0, 2.0) = 0.42;
// Seconds before the pattern carried by the current starts afresh.
uniform float flow_cycle : hint_range(0.5, 10.0) = 3.2;
// Repeats of the broad and of the fine ripples per cell.
uniform vec2 ripple_scale = vec2(0.17, 0.55);
// How much the ripples tilt the surface.
uniform float ripple_strength : hint_range(0.0, 3.0) = 1.0;
// Colour of water over a shallow bed and over a deep one.
uniform vec4 shallow_color : source_color = vec4(0.42, 0.49, 0.38, 1.0);
uniform vec4 deep_color : source_color = vec4(0.16, 0.26, 0.25, 1.0);
// Colour of the channel in the middle of a broad river, and the cells from the
// bank over which the shelf falls away to it.
uniform vec4 channel_color : source_color = vec4(0.09, 0.17, 0.19, 1.0);
uniform vec2 channel_from = vec2(1.1, 2.6);
// How far sand banks along the shore lift the bed towards the surface.
uniform float shoals : hint_range(0.0, 1.0) = 0.6;
// Depth, in cells, over which the bed fades from sight.
uniform float clear_depth = 0.3;
// Cover of the water at the shoreline and in the middle of the river.
uniform vec2 cover_range = vec2(0.28, 1.0);
// Sky mirrored in the surface, and how much of it at least.
uniform vec4 sky_color : source_color = vec4(0.62, 0.74, 0.82, 1.0);
uniform float mirror : hint_range(0.0, 1.0) = 0.10;
// Towards the sun (Battle3D's Sun), its glitter's colour and strength.
uniform vec3 sun_dir = vec3(-0.369, 0.766, 0.527);
uniform vec4 sun_color : source_color = vec4(1.0, 0.96, 0.86, 1.0);
uniform float glitter : hint_range(0.0, 2.0) = 0.35;
// Foam along banks and over fords, and the depth it reaches out to.
uniform vec4 foam_color : source_color = vec4(0.86, 0.90, 0.88, 1.0);
uniform float foam_depth = 0.05;

varying vec3 world_pos;

// Ripples at `p` carried along by `v`: two copies half a cycle apart, each
// faded out while it starts afresh.
vec4 carried(vec2 p, vec2 v, float scale) {
	float shift = value_noise(p * 0.35);
	float a = fract(TIME / flow_cycle + shift);
	float b = fract(a + 0.5);
	vec2 run = v * flow_speed * flow_cycle;
	vec4 first = texture(ripples, (p - run * (a - 0.5)) * scale);
	vec4 second = texture(ripples, (p - run * (b - 0.5)) * scale + 0.37);
	return mix(first, second, abs(2.0 * a - 1.0)) * 2.0 - 1.0;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float water = smooth_cells(cover_map, p).r;
	float ford = clamp(smooth_cells(use_map, p).b / max(water, 0.01), 0.0, 1.0);
	float depth = mix(BED, FORD_BED, ford) * smoothstep(BANK.x, BANK.y, water) - WATER_DROP;
	vec3 stream = texture(current, p / map_size).rgb;
	// A shelf along the banks with sand bars on it, a channel in the middle.
	float channel = smoothstep(channel_from.x, channel_from.y, stream.b + (value_noise(p * 0.45 + 60.0) - 0.5) * 0.9) * (1.0 - ford);
	float bar = smoothstep(0.52, 0.75, value_noise(p * 0.28 + 40.0)) * (1.0 - smoothstep(1.0, 2.0, stream.b));
	depth *= 1.0 - shoals * bar;
	// Slower along the banks, faster where a ford holds it up.
	vec2 v = stream.rg * (smoothstep(-0.02, 0.2, depth) * 0.7 + 0.3) * (1.0 + 0.8 * ford);
	float speed = length(v);
	// Ponds and side arms only drift with the wind.
	v += vec2(0.10, 0.05) * (1.0 - smoothstep(0.0, 0.3, speed));

	vec4 broad = carried(p, v, ripple_scale.x);
	vec4 fine = carried(p + 13.7, v * 1.25, ripple_scale.y);
	vec2 tilt = broad.rg * 0.55 + fine.ba * mix(0.35, 0.7, clamp(speed, 0.0, 1.0)) + fine.rg * 0.6 * ford;
	vec3 n = normalize(vec3(tilt.x * ripple_strength, 2.2, tilt.y * ripple_strength));

	float hidden = 1.0 - exp(-max(depth, 0.0) / clear_depth);
	vec3 col = mix(shallow_color.rgb, deep_color.rgb, hidden);
	col = mix(col, channel_color.rgb, channel * 0.75);
	// Silt drawn out along the current.
	col *= 1.0 + 0.22 * (broad.r + broad.g) * (0.4 + 0.6 * clamp(speed, 0.0, 1.0));
	vec3 view = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	// Sides of the ripples turned to the light are brighter than those turned away.
	col *= 1.0 + 1.5 * dot(n.xz, sun_dir.xz);
	float fresnel = mirror + (1.0 - mirror) * pow(1.0 - max(dot(n, view), 0.0), 5.0);
	col = mix(col, sky_color.rgb, clamp(fresnel * (0.7 + 1.6 * fine.b), 0.0, 1.0));
	vec3 halfway = normalize(sun_dir + view);
	vec3 bumpy = normalize(vec3(tilt.x * 1.6, 1.0, tilt.y * 1.6));
	float spark = pow(max(dot(bumpy, halfway), 0.0), 90.0) * smoothstep(0.0, 0.1, depth);

	// Foam: a lapping line along the banks, broken streaks over fords.
	float lap = foam_depth * (0.7 + 0.5 * sin(TIME * 0.9 + value_noise(p * 0.8) * 9.0));
	float froth = 0.5 + 0.5 * (fine.r * 0.7 + broad.b * 0.6);
	float foam = (1.0 - smoothstep(0.0, lap, depth)) * smoothstep(0.38, 0.62, froth) * 0.75;
	foam = max(foam, ford * smoothstep(0.56, 0.78, froth) * clamp(speed, 0.0, 1.0) * smoothstep(0.0, 0.04, depth) * 0.8);
	// None on dry ground, which can lie a little lower than the water face.
	foam *= smoothstep(-0.02, 0.0, depth);
	col = mix(col, foam_color.rgb, foam);

	float cover = mix(cover_range.x, cover_range.y, hidden) * smoothstep(-0.004, 0.012, depth);
	cover = max(cover, foam * 0.9);
	float dark = fog_dark(p / map_size);
	ALBEDO = overlaid(col, p) * (1.0 - dark);
	EMISSION = sun_color.rgb * spark * glitter * (1.0 - dark) * texture(play_area, p / map_size).r;
	ALPHA = mix(cover, 1.0, dark * 0.5);
	ROUGHNESS = 1.0;
}
