shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Buildings, trees and cover objects of the 3D view (Scenery3D), one
// MultiMesh per model and chunk. Models come from tools/blender/make_scenery.py:
// COLOR = paint × baked ambient occlusion, UV.x = part (0 plain, 1 roof,
// 2 leaves, 3 wall, and of an HQ (Hq3D, tools/blender/make_hq.py) 4 side's
// colour, 5 camouflage), UV.y = how much the wind moves it.
// INSTANCE_CUSTOM: x = when its event began on `clock` (-1 = none yet),
// y = soot 0..1, z = its own number 0..1 (tints, wind), w = hidden when > 0.5.

// What the event does: 0 nothing, 1 a tree falls over, 2 a building sinks into
// its own dust, 3 a heap of rubble rises, 4 it is being built (BuildSites3D):
// `built` of its pieces are there, CUSTOM0 = a piece's foot and its turn 0..1.
uniform int event = 0;
uniform float built : hint_range(0.0, 1.0) = 1.0;
// Seconds since the map was built, as Scenery3D counts them.
uniform float clock = 0.0;
// Map size in cells.
uniform vec2 map_size = vec2(1.0);
#include "res://shaders/fog.gdshaderinc"
// Playable area, 1 = in play; `outside_dim` darkens and greys the rest.
uniform sampler2D play_area : hint_default_white, filter_linear;
uniform float outside_dim : hint_range(0.0, 1.0) = 0.55;
// Where soldiers and vehicles are drawn, VEIL_PER_CELL texels a cell
// (Scenery3D): whatever stands in front of them is see-through there.
uniform sampler2D veil : filter_linear, hint_default_black;
// How see-through, 1 = gone.
uniform float veil_strength : hint_range(0.0, 1.0) = 0.8;
// What a point hides on the ground lies this far on (cells, map plane) for
// each cell of its height: the way the camera looks (CameraRig3D.lean()).
uniform vec2 lean = vec2(0.0, -0.268);
// How far the wind bends a tree top, in cells, and how fast.
uniform float wind = 0.022;
uniform float wind_pace = 1.3;
// HQs: the side's colour, its camouflage (ground colour, blotches), and how
// burnt all of it is, 0..1.
uniform vec3 side_color = vec3(1.0);
uniform vec3 camo = vec3(1.0);
uniform vec3 blotch = vec3(0.6);
uniform float burnt : hint_range(0.0, 1.0) = 0.0;
// Light added on top of the sun and ambient light.
uniform float glow : hint_range(0.0, 1.0) = 0.08;
// Gamma the paints are read with: higher is darker and more saturated.
uniform float contrast : hint_range(1.0, 2.4) = 1.55;

// Roof colours: clay, dark clay, slate, brown, moss, blue-grey.
const vec3 ROOFS[6] = {vec3(0.70, 0.45, 0.35), vec3(0.60, 0.40, 0.33), vec3(0.45, 0.47, 0.51), vec3(0.54, 0.45, 0.37), vec3(0.50, 0.50, 0.41), vec3(0.52, 0.56, 0.60)};
// Clutter on open ground: how far its paint is drawn towards `ground_tone`, so
// that it does not pass for units, and how much of it is there at all.
uniform float mute : hint_range(0.0, 1.0) = 0.0;
uniform vec3 ground_tone = vec3(0.27, 0.31, 0.15);
uniform float presence : hint_range(0.0, 1.0) = 1.0;
const vec3 SOOT = vec3(0.10, 0.09, 0.08);

varying vec3 at;
varying vec3 local;
varying float base_y;
varying flat vec2 own;
varying flat float part;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	own = INSTANCE_CUSTOM.yz;
	part = UV.x;
	local = VERTEX;
	float since = INSTANCE_CUSTOM.x < 0.0 ? -1.0 : clock - INSTANCE_CUSTOM.x;
	vec3 root = MODEL_MATRIX[3].xyz;
	base_y = root.y;
	if (UV.y > 0.0 && (since < 0.0 || event != 1)) {
		float t = TIME * wind_pace + root.x * 0.35 + root.z * 0.2 + own.y * 2.0;
		VERTEX.x += (sin(t) + 0.4 * sin(t * 2.7)) * UV.y * wind;
		VERTEX.z += cos(t * 0.8) * UV.y * wind * 0.6;
	}
	if (event == 1 && since >= 0.0) {
		// Over it goes, faster and faster, and comes to rest on its crown.
		float a = min(since / (0.7 + own.y * 0.5), 1.0);
		float turn = a * a * (1.38 + 0.12 * own.y);
		float dir = own.y * 37.0;
		vec3 axis = vec3(cos(dir), 0.0, sin(dir));
		float c = cos(turn);
		float s = sin(turn);
		VERTEX = VERTEX * c + cross(axis, VERTEX) * s + axis * dot(axis, VERTEX) * (1.0 - c);
		NORMAL = NORMAL * c + cross(axis, NORMAL) * s + axis * dot(axis, NORMAL) * (1.0 - c);
		VERTEX.y = max(VERTEX.y * mix(1.0, 0.75, a), 0.0);
	} else if (event == 2 && since >= 0.0) {
		float a = clamp(since / 1.5, 0.0, 1.0);
		float shake = sin(since * 55.0) * 0.012 * (1.0 - a);
		VERTEX.x += shake + VERTEX.y * a * 0.18 * (own.y - 0.5);
		VERTEX.z += shake * 0.7;
		VERTEX.y -= a * a * 1.7 * (0.8 + 0.2 * hash(floor(local.xz * 3.0)));
		// What is left of a tall block folds up on the way.
		VERTEX.y = min(VERTEX.y, 3.0 * (1.0 - a * a));
		if (a >= 1.0) {
			VERTEX = vec3(0.0, -5.0, 0.0);
		}
	} else if (event == 3 && since >= 0.0) {
		VERTEX.y *= smoothstep(0.35, 1.3, since);
	} else if (event == 4) {
		// Each piece drops into place in its turn.
		float up = clamp((built * 1.06 - CUSTOM0.w) / 0.06, 0.0, 1.0);
		VERTEX = mix(CUSTOM0.xyz, VERTEX, up) + vec3(0.0, up * (1.0 - up) * 0.5, 0.0);
		if (up <= 0.0) {
			VERTEX = vec3(0.0, -5.0, 0.0);
		}
	}
	if (INSTANCE_CUSTOM.w > 0.5) {
		VERTEX = vec3(0.0, -5.0, 0.0);
	}
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 behind = at.xz + max(0.0, at.y - base_y) * lean;
	float cover = texture(veil, behind / map_size).r;
	if (cover > 0.02) {
		float grain = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (smoothstep(0.05, 0.5, cover) * veil_strength > grain) {
			discard;
		}
	}
	if (presence < 1.0 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) >= presence) {
		discard;
	}
	vec3 paint = pow(COLOR.rgb, vec3(contrast));
	if (part > 0.5 && part < 1.5) {
		// Each tile a little different.
		float tile = hash(floor(local.xz * 26.0) + own.y * 91.0);
		paint *= pow(ROOFS[int(own.y * 5.99)], vec3(contrast)) * 1.35 * (0.86 + 0.28 * tile);
	} else if (part > 1.5 && part < 2.5) {
		paint *= mix(vec3(0.70, 0.74, 0.66), vec3(0.98, 0.88, 0.74), own.y);
	} else if (part > 4.5) {
		vec2 p = local.xz * 6.0 + local.y * 3.0;
		float n = sin(p.x * 1.7 + sin(p.y * 1.3) * 1.4) + sin(p.y * 1.9 + sin(p.x * 1.1 + 2.0) * 1.6);
		paint *= pow(mix(camo, blotch, step(0.35, n)), vec3(contrast));
	} else if (part > 3.5) {
		paint *= pow(side_color, vec3(contrast));
	} else if (part > 2.5) {
		paint *= mix(vec3(0.86, 0.86, 0.88), vec3(1.1, 1.05, 0.96), fract(own.y * 7.0));
	}
	float soot = max(own.x, burnt);
	if (soot > 0.0) {
		float blot = hash(floor(at.xz * 9.0) + floor(at.y * 9.0));
		paint = mix(paint, SOOT, clamp(soot * (0.45 + 0.7 * blot), 0.0, 0.85));
	}
	paint = mix(paint, ground_tone, mute);
	vec2 uv = at.xz / map_size;
	float out_of_play = 1.0 - texture(play_area, uv).r;
	paint = mix(paint, vec3(dot(paint, vec3(0.3, 0.59, 0.11))) * (1.0 - outside_dim), out_of_play);
	ALBEDO = paint * (1.0 - fog_dark(uv));
	EMISSION = ALBEDO * glow;
	ROUGHNESS = 1.0;
}
