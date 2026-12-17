shader_type spatial;
// Ground of the 3D view (docs/map_3d_plan.md section 3). Meshes come from
// TerrainMesher: UV = cell coordinates on top faces (x along / y down the
// wall on walls), vertex colour R = TerrainMesher.Kind / 255. Painting
// follows terrain.gdshader (the 2D ground): soft borders between the terrain
// pictures, painted roofs, then the map decals (markers, orders) and fog.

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
uniform int layer_of[11];
// Colour multiplier per Terrain.Type (StylePack.terrain_tints).
uniform vec4 tint_of[11];
// Width of the soft border between two terrain types, in cells.
uniform float blend_width = 0.3;
// How far borders wander from the cell grid, in cells.
uniform float edge_wobble = 0.22;
// Gap between neighbouring buildings' roofs, in cells.
uniform float alley = 0.09;
// Fog of war, one texel per cell, alpha = how dark (FogLayer's texture).
uniform sampler2D fog : filter_linear;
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
// Colour of cliff faces, building walls and bridge sides.
// Ground brightness at level 0 and at level 3 (in between follows the
// surface height, so ramps shade smoothly): high ground reads lighter.
uniform float low_shade = 0.84;
uniform float high_shade = 1.2;
// World height of one elevation level (ViewMath3D.LEVEL_H).
uniform float level_h = 1.0;
uniform vec4 cliff_color : source_color = vec4(0.42, 0.37, 0.30, 1.0);
uniform vec4 wall_color : source_color = vec4(0.55, 0.53, 0.50, 1.0);
uniform vec4 deck_side_color : source_color = vec4(0.30, 0.24, 0.18, 1.0);
// Colour of dug earth: trench floors and trench walls (TerrainMesher.Kind
// TRENCH). Mottled with noise and darker on the walls' lower half.
uniform vec4 trench_color : source_color = vec4(0.36, 0.27, 0.18, 1.0);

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
	if (t == 4) {
		return texture(ground, vec3(uv, float(layer_of[2]))).rgb * 0.78;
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

// Building cells pair up with a neighbour (across or down, picked per 2×2
// block) into one 20 × 40 m building, or stand alone. Writes the roof
// rectangle in cells and an id for the building; false if `c` is no building.
bool roof_of(ivec2 c, out vec2 rmin, out vec2 rmax, out vec2 id) {
	if (int(round(cell_data(c).r)) != 4) {
		return false;
	}
	vec2 block = vec2(c / 2);
	ivec2 partner = hash(block) < 0.5 ? ivec2(c.x ^ 1, c.y) : ivec2(c.x, c.y ^ 1);
	bool paired = hash(block + 7.3) < 0.75 && int(round(cell_data(partner).r)) == 4;
	vec2 lo = vec2(paired ? min(c, partner) : c);
	vec2 hi = vec2(paired ? max(c, partner) : c) + 1.0;
	rmin = lo + alley * 0.5;
	rmax = hi - alley * 0.5;
	id = lo * 1.37 + hi * 0.71;
	return true;
}

// Painted roof at `p` inside the roof [rmin, rmax]: flat with a lip and a
// rooftop unit, or pitched with the half facing the top-left light brighter.
vec3 roof_color(vec2 p, vec2 rmin, vec2 rmax, vec2 id) {
	float h = hash(id);
	vec3 base = h < 0.3 ? vec3(0.58, 0.58, 0.56) : (h < 0.55 ? vec3(0.40, 0.42, 0.46) : (h < 0.8 ? vec3(0.60, 0.40, 0.32) : vec3(0.33, 0.33, 0.35)));
	base *= 0.9 + 0.2 * hash(id + 3.1);
	// Grain from the painted rooftops picture.
	vec3 grain = texture(ground, vec3(p / tile_cells, float(layer_of[4]))).rgb;
	base *= 0.8 + 0.5 * (dot(grain, vec3(0.333)) - 0.35);
	vec2 size = rmax - rmin;
	vec2 l = (p - rmin) / size;
	float edge = min(min(p.x - rmin.x, rmax.x - p.x), min(p.y - rmin.y, rmax.y - p.y));
	vec3 col;
	if (hash(id + 11.7) < 0.6) {
		// Pitched: ridge along the long side.
		bool along_x = size.x >= size.y;
		float u = along_x ? l.y : l.x;
		col = base * (u < 0.5 ? 1.1 : 0.78);
		col = mix(col, base * 0.55, 1.0 - smoothstep(0.0, 0.025, abs(u - 0.5) * min(size.x, size.y)));
	} else {
		col = base * 0.95;
		col = mix(col, base * 1.15, 1.0 - smoothstep(0.03, 0.06, edge));
		vec2 unit = rmin + size * vec2(0.25 + 0.5 * hash(id + 5.0), 0.25 + 0.5 * hash(id + 6.0));
		vec2 d = abs(p - unit);
		if (max(d.x, d.y) < 0.09) {
			col = (p.x - unit.x + p.y - unit.y < 0.0) ? vec3(0.75) : vec3(0.5);
		}
	}
	return mix(col, vec3(0.12), 1.0 - smoothstep(0.0, 0.022, edge));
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
	} else if (kind == 2) {
		// Roofs as the 2D ground paints them: cells pair into buildings with
		// alleys between; the alley shows as a dark gap on the block's top.
		vec2 rmin;
		vec2 rmax;
		vec2 id;
		if (roof_of(ivec2(floor(UV)), rmin, rmax, id) && all(greaterThan(UV, rmin)) && all(lessThan(UV, rmax))) {
			col = roof_color(UV, rmin, rmax, id);
		} else {
			col = vec3(0.16);
		}
	} else if (kind == 5) {
		// Trench: floor and walls share the dug-earth colour; the floor is
		// darker (in shadow between the walls), walls fade darker downwards.
		float n = 0.8 + 0.35 * value_noise(UV * 5.0);
		bool floor_face = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y > 0.7;
		col = trench_color.rgb * n * (floor_face ? 0.5 : mix(0.85, 1.2, fract(-UV.y * 4.0)));
	} else {
		// Walls: a flat colour with a little noise, darker towards the foot.
		vec3 base = kind == 1 ? cliff_color.rgb : (kind == 3 ? wall_color.rgb : deck_side_color.rgb);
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
	float f = texture(fog, p / map_size).a;
	ALBEDO = col * (1.0 - f);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
