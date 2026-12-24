shader_type spatial;
// Ground of the 3D view (docs/map_3d_plan.md section 3). Meshes come from
// TerrainMesher: UV = cell coordinates on top faces (x along / y down the
// wall on walls), vertex colour R = TerrainMesher.Kind / 255. Painting
// follows terrain.gdshader (the 2D ground): soft borders between the terrain
// pictures, then the map decals (markers, orders) and fog.

// One texel per cell: R = Terrain.Type, G = height level, B = 1 where a
// bridge deck runs left-right. Same layout as the 2D ground's `cells`.
uniform sampler2D cells : filter_nearest;
// Ground pictures, one texture layer each (StylePack.terrain_textures).
uniform sampler2DArray ground : source_color, filter_linear_mipmap, repeat_enable;
// Map size in cells.
uniform vec2 map_size;
// Cells covered by one repeat of a ground picture.
uniform float tile_cells = 8.0;
// Texture layer per Terrain.Type (StylePack.terrain_layer).
uniform int layer_of[13];
// Colour multiplier per Terrain.Type (StylePack.terrain_tints).
uniform vec4 tint_of[13];
// Width of the soft border between two terrain types, in cells.
uniform float blend_width = 0.3;
// How far borders wander from the cell grid, in cells.
uniform float edge_wobble = 0.22;
#include "res://shaders/fog.gdshaderinc"
// Map decals (MapMarkers, DeployOverlay, move paths) drawn over the whole
// map, premultiplied by alpha; `has_decals` is false until it exists.
uniform sampler2D decals : source_color, filter_linear;
uniform bool has_decals = false;
// Supply range of the side being shown (SupplyNet), one texel per cell:
// 1 = in supply, 0 = cut off. Filtered so the edge of the range is soft.
uniform sampler2D supply : filter_linear;
// How strongly the supply overlay tints the ground, 0 = hidden (the L key).
uniform float supply_overlay : hint_range(0.0, 1.0) = 0.0;
// Tints of ground in supply and out of it, and of the edge line between.
uniform vec4 supplied_tint : source_color = vec4(0.25, 0.55, 1.0, 1.0);
uniform vec4 cut_off_tint : source_color = vec4(0.95, 0.25, 0.15, 1.0);
// Playable area (map format v3), one texel per mask pixel spanning the map:
// 1 = in play. White by default, so maps without a mask show no change.
// Ground out of play is greyed and darkened by `outside_dim`.
uniform sampler2D play_area : hint_default_white, filter_linear;
uniform float outside_dim : hint_range(0.0, 1.0) = 0.55;
// Ground brightness at level 0 and at level 3 (in between follows the
// surface height, so ramps shade smoothly): high ground reads lighter.
uniform float low_shade = 0.84;
uniform float high_shade = 1.2;
// World height of one elevation level (ViewMath3D.LEVEL_H).
uniform float level_h = 1.0;
// Colour of cliff faces and bridge sides.
uniform vec4 cliff_color : source_color = vec4(0.42, 0.37, 0.30, 1.0);
uniform vec4 deck_side_color : source_color = vec4(0.30, 0.24, 0.18, 1.0);
// Colour of dug earth: trench floors and trench walls (TerrainMesher.Kind
// TRENCH), and the earth thrown up beside them (Kind SPOIL). Mottled with
// noise and darker on the walls' lower half.
uniform vec4 trench_color : source_color = vec4(0.36, 0.27, 0.18, 1.0);

// Trodden earth between houses, and leaves and needles under trees.
uniform vec4 yard_color : source_color = vec4(0.56, 0.48, 0.36, 1.0);
uniform vec4 floor_color : source_color = vec4(0.36, 0.32, 0.20, 1.0);

varying flat int kind;
varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 cell_data(ivec2 c) {
	c = clamp(c, ivec2(0), ivec2(map_size) - 1);
	return texelFetch(cells, c, 0).rgb * 255.0;
}

vec3 ground_color(int t, vec2 p, bool across) {
	vec2 uv = p / tile_cells;
	if (t == 4 || t == 11) {
		// Yards round the houses: trodden earth, grass and paving in patches;
		// dustier once the house has come down.
		vec3 earth = yard_color.rgb * (0.8 + 0.4 * value_noise(p * 6.0));
		vec3 paved = texture(ground, vec3(uv, float(layer_of[2]))).rgb * 0.9;
		vec3 grass = texture(ground, vec3(uv, float(layer_of[0]))).rgb * tint_of[0].rgb;
		vec3 yard = mix(mix(earth, paved, smoothstep(0.35, 0.6, value_noise(p * 0.23))), grass, smoothstep(0.55, 0.8, value_noise(p * 0.9 + 7.0)));
		return t == 11 ? mix(yard, vec3(0.30, 0.26, 0.21), 0.55) : yard;
	}
	if (t == 1 || t == 12) {
		// The trees are models; this is the forest floor under them.
		vec3 grass = texture(ground, vec3(uv, float(layer_of[0]))).rgb * tint_of[0].rgb;
		vec3 litter = floor_color.rgb * (0.7 + 0.6 * value_noise(p * 7.0));
		return mix(grass * 0.55, litter, 0.35 + 0.45 * value_noise(p * 1.3)) * (t == 12 ? 1.25 : 1.0);
	}
	float layer = float(layer_of[t]);
	vec3 a;
	if (t == 9) {
		a = texture(ground, vec3(across ? uv.yx : uv, layer)).rgb;
	} else {
		a = texture(ground, vec3(uv, layer)).rgb;
		vec3 b = texture(ground, vec3(uv * 0.71 + vec2(0.37, 0.59), layer)).rgb;
		a = mix(a, b, smoothstep(0.35, 0.65, value_noise(p * 0.09)));
	}
	return a * tint_of[t].rgb;
}

// Soft blend of the four nearest cells' ground pictures at `p` (cells).
vec3 blended_ground(vec2 p) {
	vec2 q = p + (vec2(value_noise(p * 1.7), value_noise(p * 1.7 + 19.3)) - 0.5) * edge_wobble * 2.0;
	vec2 g = q - 0.5;
	ivec2 base = ivec2(floor(g));
	vec2 f = smoothstep(vec2(0.5 - blend_width * 0.5), vec2(0.5 + blend_width * 0.5), fract(g));
	vec3 c00 = cell_data(base);
	vec3 c10 = cell_data(base + ivec2(1, 0));
	vec3 c01 = cell_data(base + ivec2(0, 1));
	vec3 c11 = cell_data(base + ivec2(1, 1));
	int t00 = int(round(c00.r));
	int t10 = int(round(c10.r));
	int t01 = int(round(c01.r));
	int t11 = int(round(c11.r));
	if (t00 == t10 && t00 == t01 && t00 == t11) {
		return ground_color(t00, p, cell_data(ivec2(floor(p))).b > 0.5);
	}
	vec4 w = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	return ground_color(t00, p, c00.b > 0.5) * w.x + ground_color(t10, p, c10.b > 0.5) * w.y
		+ ground_color(t01, p, c01.b > 0.5) * w.z + ground_color(t11, p, c11.b > 0.5) * w.w;
}

void vertex() {
	kind = int(round(COLOR.r * 255.0));
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Map position in cells, from the world position (walls included).
	vec2 p = world_pos.xz;
	vec3 col;
	if (kind == 0) {
		col = blended_ground(UV) * mix(low_shade, high_shade, clamp(world_pos.y / (3.0 * level_h), 0.0, 1.0));
	} else if (kind == 3) {
		// Trench: floor and walls share the dug-earth colour; the floor is
		// darker (in shadow between the walls), walls fade darker downwards.
		float n = 0.8 + 0.35 * value_noise(UV * 5.0);
		bool floor_face = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y > 0.7;
		// Trodden mud, lighter where it has dried.
		float dry = value_noise(p * 9.0) * 0.45;
		col = trench_color.rgb * n * (floor_face ? 0.6 + dry : mix(0.95, 1.35, fract(-UV.y * 4.0)));
	} else if (kind == 4) {
		// Spoil thrown up along a trench: bare earth thinning out into grass.
		float bare = smoothstep(0.25, 0.7, value_noise(p * 2.3) * 0.7 + value_noise(p * 6.0) * 0.35) * 0.8;
		vec3 earth = vec3(0.40, 0.34, 0.24) * (0.85 + 0.3 * value_noise(p * 8.0));
		col = mix(blended_ground(UV), earth, bare) * mix(low_shade, high_shade, clamp(world_pos.y / (3.0 * level_h), 0.0, 1.0));
	} else {
		// Walls: a flat colour with a little noise, darker towards the foot.
		vec3 base = kind == 1 ? cliff_color.rgb : deck_side_color.rgb;
		float n = 0.85 + 0.3 * value_noise(UV * vec2(3.0, 6.0));
		col = base * n * mix(0.75, 1.0, fract(-UV.y));
	}
	if (has_decals) {
		vec4 d = texture(decals, p / map_size);
		col = col * (1.0 - d.a) + d.rgb;
	}
	if (supply_overlay > 0.0) {
		float s = texture(supply, p / map_size).r;
		float inside = smoothstep(0.35, 0.65, s);
		vec3 tint = mix(cut_off_tint.rgb, supplied_tint.rgb, inside);
		// Brighter line where the range ends (s near 0.5); cut-off ground is
		// tinted more lightly than ground in supply so the map stays readable.
		float edge = 1.0 - smoothstep(0.0, 0.18, abs(s - 0.5));
		col = mix(col, tint, supply_overlay * (mix(0.22, 0.4, inside) + 0.45 * edge));
	}
	float out_of_play = 1.0 - texture(play_area, p / map_size).r;
	if (out_of_play > 0.0) {
		float grey = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, vec3(grey) * (1.0 - outside_dim), out_of_play);
	}
	float f = fog_dark(p / map_size);
	ALBEDO = col * (1.0 - f);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
