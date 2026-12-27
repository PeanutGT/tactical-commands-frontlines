shader_type spatial;
// Ground and bridges of the 3D view (docs/terrain_look.md). Meshes come from
// TerrainMesher and Bridges3D: vertex colour R = TerrainMesher.Kind / 255,
// UV = cell coordinates on the ground, along / across a bridge on its deck,
// along / down on walls.

#include "res://shaders/surface.gdshaderinc"
// Ground materials, one layer each (StylePack.surface_textures): RGB colour,
// A height, so borders between two materials follow stones and tufts.
uniform sampler2DArray ground : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Cells covered by one repeat of a material.
uniform float tile_cells = 5.0;
// Distance to the middle of the nearest main road (R) and lane (G), white at
// `road_reach` cells, and whether that lane is a paved street (B): RoadLines.
uniform sampler2D road_map : hint_default_white, filter_linear, repeat_disable;
uniform float road_reach = 1.4;
// Half the width in cells of a main road, a lane and a street (set from
// RoadLines, where the widths are kept).
uniform vec3 road_half = vec3(0.90, 0.45, 0.50);
// How deep each spot lies in a field of standing crops, 0.5 at its edge
// (CropFields.image).
uniform sampler2D crop_map : hint_default_black, filter_linear, repeat_disable;
// Heading in radians of the fields in each square of `field_patch` cells.
uniform sampler2D field_turns : filter_nearest, repeat_disable;
uniform float field_patch = 32.0;
// Middle of each side's headquarters in cells (xy, zw).
uniform vec4 camps = vec4(-1000.0);
// Size of one field in cells: a multiple of the 3-cell grid hedges stand on.
uniform vec2 field_size = vec2(12.0, 6.0);
// How strongly fields differ from the grass around them.
uniform float field_strength : hint_range(0.0, 1.0) = 0.8;
// Ground brightness at level 0 and at level 3 (in between follows the
// surface height, so ramps shade smoothly): high ground reads lighter.
uniform float low_shade = 0.9;
uniform float high_shade = 1.22;
// Brightness of all materials, and how much of their colour is kept (1 = all):
// muted ground lets the camouflaged units stand out.
uniform float brightness = 1.08;
uniform float saturation : hint_range(0.0, 1.5) = 0.72;
// World height of one elevation level (ViewMath3D.LEVEL_H).
uniform float level_h = 1.0;
// How steep the ground must be to show rock: upward part of its normal where
// rock begins and where it is all rock.
uniform vec2 rock_slope = vec2(0.86, 0.62);
// Two layers of baked FastNoiseLite over all ground (noise_broad.tres,
// noise_grain.tres): wide patches of tone and fine grain. One tap each; the
// mipmaps fade the grain out as the camera pulls back, so it never shimmers.
uniform sampler2D noise_broad : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_grain : filter_linear_mipmap, repeat_enable;
// Cells covered by one repeat of each layer.
uniform float broad_cells = 97.0;
uniform float grain_cells = 13.0;
// Most each layer lightens or darkens the ground (0.1 = 10 % of the light, about 5 % on screen; 0 = off). Kept
// low so units, flags and map marks stay the strongest contrast.
uniform float broad_strength : hint_range(0.0, 0.4) = 0.18;
uniform float grain_strength : hint_range(0.0, 0.4) = 0.14;
// How far the patches lean to warm (light) and cool (dark), as a share of
// `broad_strength`.
uniform float broad_warmth : hint_range(0.0, 1.0) = 0.2;
// Paving of towns, one texel per cell: R = brick, G = concrete.
uniform sampler2D paving_map : hint_default_black, filter_linear, repeat_disable;
// Screen pixels per cell at which ripe grain is one flat colour (x) and at
// which it shows all its texture (y).
uniform vec2 wheat_ppc = vec2(16.0, 60.0);
// Mountains nobody can cross (PlayArea.rock), 1 on them.
uniform sampler2D rock_map : hint_default_black, filter_linear, repeat_disable;

// Layers of `ground`, in the order of StylePack.surface_textures.
const float GRASS = 0.0;
const float DRY = 1.0;
const float DIRT = 2.0;
const float GRAVEL = 3.0;
const float ROCK = 4.0;
const float PAVED = 5.0;
const float PLOUGH = 6.0;
const float WHEAT = 7.0;
const float CROP = 8.0;
const float LITTER = 9.0;
const float MUD = 10.0;
const float SAND = 12.0;
const float BRICK = 13.0;
const float SLABS = 14.0;

varying flat int kind;
varying vec3 paint;
varying vec3 world_pos;
varying vec3 world_normal;

// Material `layer` at `uv` (cells), whose change per pixel is `dx`, `dy`.
vec4 material(float layer, vec2 uv, vec2 dx, vec2 dy) {
	return textureGrad(ground, vec3(uv / tile_cells, layer), dx / tile_cells, dy / tile_cells);
}

// `b` over `a` by the share `w`; the higher material wins on the border.
vec4 over(vec4 a, vec4 b, float w) {
	float rough = (b.a - a.a) * (1.0 - abs(2.0 * w - 1.0));
	return mix(a, b, smoothstep(0.3, 0.7, w + rough * 0.45));
}

// Scenery.mix: whole numbers only, so every graphics card finds the same fields.
uint mix_cells(int x, int y, uint salt) {
	uint h = (uint(x) * 374761393u + uint(y) * 668265263u + salt * 1274126177u) & 0x7FFFFFFFu;
	h = ((h ^ (h >> 13u)) * 1103515245u) & 0x7FFFFFFFu;
	return h ^ (h >> 16u);
}

// Fields: strips of grass, stubble, plough land and low green crops. Ripe
// grain is left to the ground that hides infantry (soil_map).
vec4 fields(vec4 grass, vec2 p, vec2 dx, vec2 dy, float open) {
	vec2 patch_at = floor(p / field_patch);
	float turn = texelFetch(field_turns, ivec2(patch_at), 0).r;
	mat2 r = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn)));
	vec2 q = r * p;
	float row = floor(q.y / field_size.y);
	q.x += float(mix_cells(int(row), int(patch_at.x + 7.0 * patch_at.y), 71u) % 4u) * field_size.x / 4.0;
	vec2 id = vec2(floor(q.x / field_size.x), row) + patch_at * 31.0;
	float pick = float(mix_cells(int(id.x), int(id.y), 72u) % 1000u) / 1000.0;
	if (pick < 0.4) {
		return grass;
	}
	// Grass verge along the field's edges, and where fields must end.
	vec2 in_field = vec2(mod(q.x, field_size.x), mod(q.y, field_size.y));
	vec2 border = min(in_field, field_size - in_field);
	vec2 in_patch = mod(p, field_patch);
	vec2 rim = min(in_patch, field_patch - in_patch);
	float verge = min(min(border.x, border.y), min(rim.x, rim.y));
	float w = smoothstep(0.1, 0.45, verge + 0.2 * value_noise(p * 2.0) - 0.1) * smoothstep(0.45, 0.65, open);
	if (w <= 0.0) {
		return grass;
	}
	bool lengthways = hash(id + 5.3) < 0.7;
	vec2 uv = lengthways ? q : q.yx;
	vec2 gx = r * dx;
	vec2 gy = r * dy;
	gx = lengthways ? gx : gx.yx;
	gy = lengthways ? gy : gy.yx;
	float layer = pick < 0.62 ? DRY : (pick < 0.76 ? PLOUGH : CROP);
	vec4 crop = material(layer, uv, gx, gy);
	crop.rgb *= 0.92 + 0.16 * hash(id + 2.1);
	return over(grass, mix(grass, crop, field_strength), w);
}

// Ground with rules of its own over `c`; `pool` becomes the share of open
// water standing on it.
vec4 soils(vec4 c, vec2 p, vec2 dx, vec2 dy, float fine, inout float pool) {
	vec4 soil = smooth_cells(soil_map, p);
	float rough = (fine - 0.5) * 0.3;
	// Standing crops end in a straight line inside their hedge.
	float ripe = texture(crop_map, p / map_size).r;
	if (ripe > 0.0) {
		vec4 grain = material(WHEAT, p, dx, dy);
		// Its mean colour from afar: the ears must not hide what stands there.
		float cells_per_px = max(length(dx), length(dy));
		grain = mix(grain, textureLod(ground, vec3(p / tile_cells, WHEAT), 16.0), smoothstep(1.0 / wheat_ppc.y, 1.0 / wheat_ppc.x, cells_per_px));
		grain.rgb *= vec3(1.02, 0.92, 0.66);
		c = over(c, grain, smoothstep(0.44, 0.56, ripe + rough * 0.15));
	}
	if (soil.a > 0.0) {
		c = over(c, material(SAND, p, dx, dy) * vec4(0.84, 0.82, 0.76, 1.0), smoothstep(0.25, 0.65, soil.a + rough));
	}
	if (soil.b > 0.0) {
		float mud = smoothstep(0.25, 0.65, soil.b + rough);
		vec4 wet = material(MUD, p, dx, dy);
		wet.rgb *= vec3(0.80, 0.70, 0.60);
		c = over(c, wet, mud);
		pool = mud * smoothstep(0.66, 0.74, value_noise(p * 1.3 + 20.0)) * 0.7;
	}
	if (soil.r > 0.0) {
		float marsh = smoothstep(0.25, 0.65, soil.r + rough);
		vec4 moss = over(material(GRASS, p, dx, dy) * vec4(0.62, 0.80, 0.62, 1.0), material(MUD, p, dx, dy) * vec4(0.72, 0.80, 0.70, 1.0),
				smoothstep(0.35, 0.6, value_noise(p * 0.8 + 11.0)));
		c = over(c, moss, marsh);
		pool = max(pool, marsh * smoothstep(0.52, 0.6, value_noise(p * 0.8 + 11.0) * 0.8 + fine * 0.2));
	}
	c.rgb = mix(c.rgb, vec3(0.11, 0.15, 0.14), pool * 0.85);
	return c;
}

// Factor both noise layers put on the ground colour at `p` (cells).
vec3 noise_tint(vec2 p) {
	float broad = texture(noise_broad, p / broad_cells).r * 2.0 - 1.0;
	float grain = texture(noise_grain, p / grain_cells).r * 2.0 - 1.0;
	vec3 lean = vec3(1.0 + broad_warmth, 1.0, 1.0 - broad_warmth);
	return 1.0 + broad * broad_strength * lean + grain * grain_strength;
}

// Kerb and the walk of slabs along it over `col`, `d` cells from the middle
// of a street `half_way` wide each way.
vec3 kerb(vec3 col, float d, float half_way, float soft) {
	vec3 walk = mix(col, vec3(0.36, 0.35, 0.32), 0.45 * (1.0 - smoothstep(half_way + 0.3 - soft, half_way + 0.3 + soft, d)));
	return mix(walk, vec3(0.50, 0.49, 0.45), 1.0 - smoothstep(half_way + 0.07 - soft, half_way + 0.07 + soft, d));
}

vec3 ground_at(vec2 p, vec3 n, inout float pool) {
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	vec4 cover = smooth_cells(cover_map, p);
	vec4 use = smooth_cells(use_map, p);
	float fine = value_noise(p * 1.7);
	float broad = value_noise(p * 0.13) * 0.65 + value_noise(p * 0.31 + 9.0) * 0.35;
	float up = clamp(world_pos.y / (3.0 * level_h), 0.0, 1.0);

	// Meadow: green in the hollows, dry on open and high ground. A second
	// look at another scale hides the repeat.
	vec4 grass = material(GRASS, p, dx, dy);
	vec4 grass2 = material(GRASS, p * 0.43 + 1.7, dx * 0.43, dy * 0.43);
	grass = mix(grass, grass2, 0.4);
	float dry = smoothstep(0.42, 0.72, broad + up * 0.1 + fine * 0.12 - 0.05);
	if (dry > 0.0) {
		grass = over(grass, material(DRY, p * 0.8, dx * 0.8, dy * 0.8), dry * 0.75);
	}
	grass.rgb *= 0.9 + 0.2 * value_noise(p * 0.55 + 31.0);
	vec4 c = grass;
	if (use.g > 0.4) {
		c = fields(c, p, dx, dy, use.g);
	}
	c = soils(c, p, dx, dy, fine, pool);
	// Woods: leaves and needles, thinning out at the edge.
	float wood = smoothstep(0.2, 0.75, cover.a + (fine - 0.5) * 0.3);
	if (wood > 0.0) {
		c = over(c, material(LITTER, p, dx, dy), wood * 0.9);
	}
	// Yards: trodden earth with grass left over, gravel near the houses.
	float yard = smoothstep(0.12, 0.6, use.r + (fine - 0.5) * 0.25);
	if (yard > 0.0) {
		vec4 earth = material(DIRT, p, dx, dy);
		vec4 stone = material(GRAVEL, p, dx, dy);
		// An army camp is trodden earth, with little gravel.
		float camp = 1.0 - smoothstep(12.0, 15.0, min(distance(p, camps.xy), distance(p, camps.zw)));
		c = over(c, over(earth, stone, smoothstep(0.35, 0.7, value_noise(p * 0.45 + 3.0) - camp * 0.3)), yard * 0.85);
	}
	// Assembly ground where a side comes on: churned up by tracks.
	float churned = use.a * smoothstep(0.3, 0.75, value_noise(p * 0.3 + 50.0) * 0.7 + value_noise(p * 1.1) * 0.3) * 0.8;
	if (churned > 0.0) {
		c = over(c, material(DIRT, p, dx, dy), churned);
	}
	// Town ground: brick or concrete from house to house, worn, with earth and
	// grass coming up where nobody walks.
	vec4 floor_of = smooth_cells(paving_map, p);
	float town_floor = smoothstep(0.35, 0.65, floor_of.r + floor_of.g);
	if (town_floor > 0.0) {
		vec4 laid = over(material(SLABS, p * 1.6, dx * 1.6, dy * 1.6) * vec4(0.70, 0.68, 0.64, 1.0), material(BRICK, p * 1.25, dx * 1.25, dy * 1.25),
				smoothstep(0.4, 0.6, floor_of.r / max(floor_of.r + floor_of.g, 0.01)));
		laid.rgb *= 0.88 + 0.22 * value_noise(p * 0.7 + 60.0);
		float bare = smoothstep(0.7, 0.82, value_noise(p * 0.55 + 70.0) * 0.75 + fine * 0.25) * 0.7;
		c = mix(c, over(laid, material(DIRT, p, dx, dy), bare), town_floor);
	}
	// Lanes: a paved street between houses, else two ruts with grass between.
	vec3 way = texture(road_map, p / map_size).rgb * vec3(road_reach, road_reach, 1.0);
	float ragged = (value_noise(p * 3.0) - 0.5) * 0.10 + (value_noise(p * 9.0) - 0.5) * 0.05;
	float soft = max(0.03, length(vec2(length(dx), length(dy))) * 0.5);
	float street = smoothstep(0.35, 0.65, way.b);
	float lane = way.g + ragged * mix(1.0, 0.4, street);
	float lane_half = mix(road_half.y, road_half.z, street);
	if (lane < lane_half + 0.3) {
		vec4 rut = material(DIRT, p, dx, dy);
		float middle = 1.0 - smoothstep(0.05, 0.11, lane);
		rut.rgb *= 1.14 - 0.24 * (1.0 - smoothstep(0.0, 0.1, abs(way.g - road_half.y * 0.55)));
		vec4 track = over(c, rut, (1.0 - smoothstep(lane_half - 0.06 - soft, lane_half + 0.06 + soft, lane)) * (1.0 - 0.75 * middle));
		vec4 town = over(c, material(GRAVEL, p * 1.3, dx * 1.3, dy * 1.3), (1.0 - smoothstep(lane_half + 0.02, lane_half + 0.2, lane)) * 0.8);
		vec4 stone = material(PAVED, p * 1.4, dx * 1.4, dy * 1.4);
		stone.rgb *= vec3(1.05, 0.98, 0.88);
		// Within a town a kerb of pale stone instead of gravel.
		town.rgb = mix(town.rgb, kerb(c.rgb, lane, lane_half, soft), town_floor);
		town = over(town, stone, 1.0 - smoothstep(lane_half - soft, lane_half + soft, lane));
		c = mix(track, town, street);
	}
	// Main roads: gravel shoulder, asphalt with wheel tracks and a worn line.
	float road = way.r + ragged * 0.5;
	float asphalt = 1.0 - smoothstep(road_half.x - soft, road_half.x + soft, road);
	if (road < road_half.x + 0.4) {
		vec3 edge = kerb(c.rgb, road, road_half.x, soft);
		c = over(c, material(GRAVEL, p * 1.3, dx * 1.3, dy * 1.3), (1.0 - smoothstep(road_half.x + 0.04, road_half.x + 0.24, road)) * 0.9);
		c.rgb = mix(c.rgb, edge, town_floor);
		vec4 paved = material(PAVED, p, dx, dy);
		paved.rgb *= mix(vec3(0.76, 0.76, 0.78), vec3(0.88, 0.83, 0.75), smoothstep(road_half.x - 0.2, road_half.x, road));
		paved.rgb *= 1.0 - 0.10 * (1.0 - smoothstep(0.03, 0.13, abs(way.r - road_half.x * 0.5)));
		float line = (1.0 - smoothstep(0.02, 0.02 + soft, way.r)) * smoothstep(0.3, 0.5, value_noise(p * 5.0) + 0.1);
		paved.rgb = mix(paved.rgb, vec3(0.62, 0.61, 0.56), line * 0.55);
		c = over(c, paved, asphalt);
	}
	// Banks: lush grass, then mud and gravel bars down into the water.
	if (cover.r > 0.0) {
		float deep = dip(cover.r, use.b);
		c.rgb *= mix(vec3(1.0), vec3(0.86, 0.95, 0.82), smoothstep(0.0, 0.2, cover.r) * (1.0 - asphalt));
		float bar = max(smoothstep(0.4, 0.62, value_noise(p * 0.22 + 40.0)), clamp(use.b * 3.0, 0.0, 1.0));
		vec4 shore = over(material(MUD, p, dx, dy), material(GRAVEL, p, dx, dy), bar);
		c = over(c, shore, smoothstep(0.004, 0.06, deep + (fine - 0.5) * 0.03));
		// Wet at the waterline, darker the deeper it lies.
		c.rgb *= mix(1.0, 0.68, smoothstep(WATER_DROP - 0.05, WATER_DROP, deep));
	}
	// Steep ground: rock, with grass left on its ledges.
	float steep = smoothstep(rock_slope.x, rock_slope.y, n.y + (fine - 0.5) * 0.16);
	steep *= 1.0 - smoothstep(0.0, 0.2, cover.r);
	// Mountains: bare rock and scree all over, a little moss in the hollows.
	float mountain = texture(rock_map, p / map_size).r;
	mountain = smoothstep(0.35, 0.65, mountain + (fine - 0.5) * 0.3);
	steep = max(steep, mountain * (1.0 - 0.35 * smoothstep(0.62, 0.8, value_noise(p * 0.35 + 80.0)) * (1.0 - steep)));
	if (steep > 0.0) {
		// Seen along whichever axis the face turns to.
		vec2 side = abs(n.x) > abs(n.z) ? vec2(world_pos.z, -world_pos.y) : vec2(world_pos.x, -world_pos.y);
		vec4 rock = material(ROCK, side * 1.2, dFdx(world_pos.xz) * 1.2, dFdy(world_pos.xz) * 1.2);
		if (n.y > 0.8) {
			rock = mix(rock, material(ROCK, p, dx, dy), smoothstep(0.8, 0.95, n.y));
		}
		rock.rgb *= mix(vec3(1.0), vec3(0.62, 0.61, 0.62), mountain);
		c = over(c, rock, steep);
	}
	c.rgb = mix(vec3(dot(c.rgb, vec3(0.3, 0.59, 0.11))), c.rgb, saturation);
	return c.rgb * mix(low_shade, high_shade, up) * brightness * noise_tint(p);
}

void vertex() {
	kind = int(round(COLOR.r * 255.0));
	paint = COLOR.gba;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 n = normalize(world_normal);
	vec3 col;
	float pool = 0.0;
	if (kind == 0) {
		col = ground_at(p, n, pool);
	} else if (kind == 3) {
		// Trench: trodden earth, the floor in the shade of its walls.
		vec3 earth = texture(ground, vec3((n.y > 0.7 ? p : UV) / tile_cells * 2.0, DIRT)).rgb;
		float damp = value_noise(p * 7.0) * 0.4;
		col = earth * (n.y > 0.7 ? 0.5 + damp : 0.95);
	} else if (kind == 4) {
		// Spoil thrown up along a trench: bare earth thinning out into grass.
		float bare = smoothstep(0.25, 0.7, value_noise(p * 2.3) * 0.7 + value_noise(p * 6.0) * 0.35) * 0.85;
		vec3 earth = texture(ground, vec3(p / tile_cells, DIRT)).rgb * brightness;
		col = mix(ground_at(p, n, pool), earth, bare);
	} else if (kind == 2) {
		// Bridges bring their own paint, weathered a little.
		col = pow(paint, vec3(2.0)) * brightness * (0.84 + 0.2 * value_noise(p * 2.7) + 0.12 * value_noise(p * 23.0));
	} else {
		// The map's edge: a cut through topsoil and subsoil.
		col = texture(ground, vec3(UV / tile_cells, DIRT)).rgb * 0.7;
	}
	col = overlaid(col, p);
	ALBEDO = col * (1.0 - fog_dark(p / map_size));
	// Standing water shines a little.
	ROUGHNESS = mix(0.95, 0.3, pool);
	SPECULAR = mix(0.1, 0.5, pool);
}
