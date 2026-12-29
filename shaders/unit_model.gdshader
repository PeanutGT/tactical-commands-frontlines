shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Soldiers of the 3D view (Soldiers3D), one MultiMesh per
// model (vehicles: vehicle_model.gdshader). Vertex COLOR = paint, UV.x = how much of the side's colour the part
// takes (-1: the side's camouflage instead), UV.y = which way the walk cycle swings it (tools/blender/make_units.py).
// INSTANCE_CUSTOM.rgb = the side's colour, .a = place in the walk cycle
// (0 = standing still, below 0 = shovelling: he bends from the hip, and all
// of a tool with UV.y = 2 goes with him). The instance colour multiplies the paint, which
// darkens the wounded.

// How far feet swing out, in model metres.
uniform float stride : hint_range(0.0, 1.0) = 0.42;
// Steps a second, in radians.
uniform float pace = 11.0;
// Height the legs swing from, in model metres.
uniform float hip = 0.95;
// Strokes of the shovel a second.
uniform float work_pace = 1.1;
#include "unit_paint.gdshaderinc"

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
	ALBEDO = unit_paint(COLOR.rgb, UV.x, side, spot);
	EMISSION = ALBEDO * glow;
}
