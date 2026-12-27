shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Soldiers and vehicles of the 3D view (Soldiers3D), one MultiMesh per
// model. Vertex COLOR = paint, UV.x = how much of the side's colour the part
// takes (-1: the side's camouflage instead), UV.y = which way the walk cycle swings it (tools/blender/make_units.py).
// INSTANCE_CUSTOM.rgb = the side's colour, .a = place in the walk cycle
// (0 = standing still, below 0 = shovelling: he bends from the hip, and all
// of a tool with UV.y = 2 goes with him). The instance colour multiplies the paint, which
// darkens the wounded and burnt-out wrecks.

// How far feet swing out, in model metres.
uniform float stride : hint_range(0.0, 1.0) = 0.42;
// Steps a second, in radians.
uniform float pace = 11.0;
// Height the legs swing from, in model metres.
uniform float hip = 0.95;
// Strokes of the shovel a second.
uniform float work_pace = 1.1;
// Light added on top of the sun and ambient light, so models stand out from
// the ground they are on.
uniform float glow : hint_range(0.0, 1.0) = 0.16;

// Gamma the paints are read with: higher is darker and more saturated.
uniform float contrast : hint_range(1.0, 2.4) = 1.5;

// Camouflage of the player's army and the enemy's: ground colour and blotches.
uniform vec3 own_camo = vec3(0.58, 0.64, 0.42);
uniform vec3 own_blotch = vec3(0.34, 0.4, 0.28);
uniform vec3 foe_camo = vec3(0.74, 0.62, 0.43);
uniform vec3 foe_blotch = vec3(0.47, 0.35, 0.24);
// Blotches per model metre, roughly.
uniform float blotches : hint_range(0.2, 4.0) = 1.5;

varying vec3 side;
varying vec3 spot;

void vertex() {
	side = INSTANCE_CUSTOM.rgb;
	spot = VERTEX;
	if (INSTANCE_CUSTOM.a > 0.0 && UV.y != 0.0) {
		float drop = clamp((hip - VERTEX.y) / hip, 0.0, 1.0);
		VERTEX.z += sin(TIME * pace + INSTANCE_CUSTOM.a * 6.2832) * UV.y * stride * drop;
	} else if (INSTANCE_CUSTOM.a < 0.0 && (UV.y > 1.5 || VERTEX.y > hip)) {
		// Down fast, up slowly.
		float beat = fract(TIME * work_pace - INSTANCE_CUSTOM.a);
		float bend = mix(0.15, 0.85, beat < 0.35 ? smoothstep(0.0, 0.35, beat) : 1.0 - smoothstep(0.35, 1.0, beat));
		float c = cos(bend);
		float s = sin(bend);
		vec3 up = VERTEX - vec3(0.0, hip, 0.0);
		VERTEX = vec3(up.x, up.y * c - up.z * s + hip, up.y * s + up.z * c);
		NORMAL = vec3(NORMAL.x, NORMAL.y * c - NORMAL.z * s, NORMAL.y * s + NORMAL.z * c);
	}
}

void fragment() {
	// Paints and side colours are picked by eye as sRGB; the full 2.2 would
	// crush the dark parts under this light.
	vec3 paint = pow(COLOR.rgb, vec3(contrast));
	vec3 tint = side;
	if (UV.x < 0.0) {
		vec2 p = (spot.xz + spot.y * 0.6) * blotches;
		float n = sin(p.x * 1.7 + sin(p.y * 1.3) * 1.4) + sin(p.y * 1.9 + sin(p.x * 1.1 + 2.0) * 1.6);
		float dark = step(0.35, n);
		// The enemy's side colour is the redder one.
		tint = side.r > side.b ? mix(foe_camo, foe_blotch, dark) : mix(own_camo, own_blotch, dark);
	}
	ALBEDO = mix(paint, paint * pow(tint, vec3(contrast)), abs(UV.x));
	EMISSION = ALBEDO * glow;
}
