shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Vehicles of the 3D view (Soldiers3D), one MultiMesh per model. Vertex
// COLOR and UV.x are the paint as for soldiers. UV.y says what the part does
// when the vehicle drives (tools/blender/make_units.py), odd on the left,
// even on the right: 1 track link, 3 road wheel, 5 tyre, 7 tyre that steers
// (its middle's x in UV.x). UV2: a link's way to the next one's place, or the
// middle of the wheel (z, y).
// INSTANCE_CUSTOM.r, .g = how far the left and right running gear has turned,
// 0..1 of its cycle (two track links and half a turn of a road wheel, or one
// turn of a tyre); .b = steering angle, radians, right above 0; .a = side
// (0 own, 1 enemy, 2 wreck). The instance colour multiplies the paint.

#include "unit_paint.gdshaderinc"

// The sides' colours (Soldiers3D.SIDE_COLORS, WRECK_SIDE).
uniform vec3 own_side = vec3(0.42, 0.62, 0.92);
uniform vec3 foe_side = vec3(0.92, 0.4, 0.34);
uniform vec3 wreck_side = vec3(0.6, 0.55, 0.5);

varying vec3 side;
varying vec3 spot;
varying flat float mask;

void vertex() {
	side = INSTANCE_CUSTOM.a < 0.5 ? own_side : (INSTANCE_CUSTOM.a < 1.5 ? foe_side : wreck_side);
	spot = VERTEX;
	mask = UV.x;
	int kind = int(round(UV.y));
	if (kind > 0) {
		float turned = kind % 2 == 1 ? INSTANCE_CUSTOM.r : INSTANCE_CUSTOM.g;
		if (kind <= 2) {
			VERTEX.zy += UV2 * fract(turned * 2.0);
		} else {
			float a = turned * (kind <= 4 ? PI : TAU);
			mat2 roll = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a)));
			VERTEX.zy = UV2 + roll * (VERTEX.zy - UV2);
			NORMAL.zy = roll * NORMAL.zy;
			if (kind >= 7) {
				float s = INSTANCE_CUSTOM.b;
				mat2 yaw = mat2(vec2(cos(s), sin(s)), vec2(-sin(s), cos(s)));
				vec2 mid = vec2(UV.x, UV2.x);
				VERTEX.xz = mid + yaw * (VERTEX.xz - mid);
				NORMAL.xz = yaw * NORMAL.xz;
				mask = 0.0;
			}
		}
	}
}

void fragment() {
	ALBEDO = unit_paint(COLOR.rgb, mask, side, spot);
	EMISSION = ALBEDO * glow;
}
