shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Soldiers and vehicles of the 3D view (Soldiers3D), one MultiMesh per
// model. Vertex COLOR = paint, UV.x = how much of the side's colour the part
// takes, UV.y = which way the walk cycle swings it (both from ModelKit).
// INSTANCE_CUSTOM.rgb = the side's colour, .a = place in the walk cycle
// (0 = standing still). The instance colour multiplies the paint, which
// darkens the wounded and burnt-out wrecks.

// How far feet swing out, in model metres.
uniform float stride : hint_range(0.0, 1.0) = 0.42;
// Steps a second, in radians.
uniform float pace = 11.0;
// Height the legs swing from, in model metres.
uniform float hip = 0.95;
// Light added on top of the sun and ambient light, so models stand out from
// the ground they are on.
uniform float glow : hint_range(0.0, 1.0) = 0.16;

// Gamma the paints are read with: higher is darker and more saturated.
uniform float contrast : hint_range(1.0, 2.4) = 1.5;

varying vec3 side;

void vertex() {
	side = INSTANCE_CUSTOM.rgb;
	if (INSTANCE_CUSTOM.a > 0.0 && UV.y != 0.0) {
		float drop = clamp((hip - VERTEX.y) / hip, 0.0, 1.0);
		VERTEX.z += sin(TIME * pace + INSTANCE_CUSTOM.a * 6.2832) * UV.y * stride * drop;
	}
}

void fragment() {
	// Paints and side colours are picked by eye as sRGB; the full 2.2 would
	// crush the dark parts under this light.
	vec3 paint = pow(COLOR.rgb, vec3(contrast));
	vec3 tinted = paint * pow(side, vec3(contrast));
	ALBEDO = mix(paint, tinted, UV.x);
	EMISSION = ALBEDO * glow;
}
