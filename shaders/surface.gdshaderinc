// What the ground and the water of the 3D view share: where things lie
// (GroundMasks), how the ground dips under water, and what is laid over both
// (map decals, supply range, out-of-play dimming, fog).

// Map size in cells.
uniform vec2 map_size = vec2(1.0);
// One texel per cell, read through a smooth curve by `smooth_cells`.
// cover: R = water, A = wood.
uniform sampler2D cover_map : filter_linear, repeat_disable;
// use: R = yards round houses, G = open enough for fields, B = ford,
// A = assembly ground of the spawn zones.
uniform sampler2D use_map : filter_linear, repeat_disable;
// soil: R = marsh, G = standing crops, B = mud, A = sand.
uniform sampler2D soil_map : hint_default_transparent, filter_linear, repeat_disable;
#include "res://shaders/fog.gdshaderinc"
// Map decals (MapMarkers, DeployOverlay, move paths) drawn over the
// ground on screen, premultiplied by alpha; `has_decals` is false until it
// exists. decal_u, decal_v: cells (x, y, 1) to its u and v (DecalWindow).
uniform sampler2D decals : source_color, filter_linear, repeat_disable;
uniform bool has_decals = false;
uniform vec3 decal_u = vec3(0.0);
uniform vec3 decal_v = vec3(0.0);
// Supply range of the side being shown (SupplyNet), one texel per cell:
// 1 = in supply, 0 = cut off. Filtered so the edge of the range is soft.
uniform sampler2D supply : filter_linear;
// How strongly the supply overlay tints the ground, 0 = hidden (the L key).
uniform float supply_overlay : hint_range(0.0, 1.0) = 0.0;
// Tints of ground in supply and out of it, and of the edge line between.
uniform vec4 supplied_tint : source_color = vec4(0.25, 0.55, 1.0, 1.0);
uniform vec4 cut_off_tint : source_color = vec4(0.95, 0.25, 0.15, 1.0);
// Where the shown side may build (ZoneImage), one texel per cell: 1 = inside.
// Only its border is drawn, with the supply overlay.
uniform sampler2D zone : hint_default_black, filter_linear, repeat_disable;
uniform bool zone_shown = false;
// Colour of that border (white: sides, neutral points and groups have the
// others), and half its width in screen pixels.
uniform vec4 zone_line : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float zone_line_px : hint_range(0.5, 6.0) = 1.6;
// Playable area (map format v3), one texel per mask pixel spanning the map:
// 1 = in play. White by default, so maps without a mask show no change.
// Ground out of play is greyed and darkened by `outside_dim`.
uniform sampler2D play_area : hint_default_white, filter_linear;
uniform float outside_dim : hint_range(0.0, 1.0) = 0.55;

// GroundMasks.BED, FORD_BED, WATER_DROP and BANK.
const float BED = 0.5;
const float FORD_BED = 0.2;
const float WATER_DROP = 0.1;
const vec2 BANK = vec2(0.3, 0.9);

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Quadratic B-spline over the 3 x 3 texels around `p` (cells) in four taps:
// the same curve as HeightField's.
vec4 smooth_cells(sampler2D map, vec2 p) {
	vec2 f = fract(p);
	vec2 c = f * (f - 1.0) + 0.5;
	vec2 a = (p - c) / map_size;
	vec2 b = (p + c) / map_size;
	return 0.25 * (texture(map, a) + texture(map, vec2(b.x, a.y)) + texture(map, vec2(a.x, b.y)) + texture(map, b));
}

// How far the ground lies below the banks (GroundMasks.dip).
float dip(float water, float ford) {
	return mix(BED, FORD_BED, clamp(ford / max(water, 0.01), 0.0, 1.0)) * smoothstep(BANK.x, BANK.y, water);
}

// Decals, supply range and out-of-play dimming over `col` at `p` (cells).
vec3 overlaid(vec3 col, vec2 p) {
	vec2 uv = p / map_size;
	if (has_decals) {
		vec2 at = vec2(dot(vec3(p, 1.0), decal_u), dot(vec3(p, 1.0), decal_v));
		vec4 d = texture(decals, at) * step(abs(at.x - 0.5), 0.5) * step(abs(at.y - 0.5), 0.5);
		col = col * (1.0 - d.a) + d.rgb;
	}
	if (supply_overlay > 0.0) {
		float s = texture(supply, uv).r;
		float inside = smoothstep(0.35, 0.65, s);
		vec3 tint = mix(cut_off_tint.rgb, supplied_tint.rgb, inside);
		// Brighter line where the range ends (s near 0.5); cut-off ground is
		// tinted more lightly than ground in supply so the map stays readable.
		float edge = 1.0 - smoothstep(0.0, 0.18, abs(s - 0.5));
		col = mix(col, tint, supply_overlay * (mix(0.22, 0.4, inside) + 0.45 * edge));
	}
	if (zone_shown) {
		// Pixels from the border, so the line is as thin near as far; a dark
		// rim keeps it apart from the soft edge of the supply range.
		float z = smooth_cells(zone, p).r;
		float px = abs(z - 0.5) / max(fwidth(z), 0.0001);
		col = mix(col, vec3(0.03, 0.02, 0.0), 0.75 * (1.0 - smoothstep(zone_line_px + 1.0, zone_line_px + 2.0, px)));
		col = mix(col, zone_line.rgb, 1.0 - smoothstep(zone_line_px - 0.5, zone_line_px + 0.5, px));
	}
	float out_of_play = 1.0 - texture(play_area, uv).r;
	float grey = dot(col, vec3(0.3, 0.59, 0.11));
	return mix(col, vec3(grey) * (1.0 - outside_dim), out_of_play);
}
