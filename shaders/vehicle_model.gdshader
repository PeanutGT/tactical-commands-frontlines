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
//
// On the turrets of detailed models (tools/blender/make_cars.py) .r is how far
// the barrel has run back (0..1), .g how far the hatch is open (0..1) and .b
// how far the roof gun is turned, right above 0. UV.y there: 9 slides back
// with the gun (UV2 = how far), 10 hatch lid (UV2 = its hinge), 11 the man in
// the hatch, 12 turns with the roof gun (its pivot's x in UV.x, z in UV2.x),
// 13 a man always in sight until the vehicle is lost (hulls too), 14 as 9 for
// the second of two barrels. .r below 0: the second barrel is the one back.

#include "unit_paint.gdshaderinc"

// The sides' colours (Soldiers3D.SIDE_COLORS, WRECK_SIDE).
uniform vec3 own_side = vec3(0.42, 0.62, 0.92);
uniform vec3 foe_side = vec3(0.92, 0.4, 0.34);
uniform vec3 wreck_side = vec3(0.6, 0.55, 0.5);

// How far an open lid is swung back (radians) and how deep the man sinks when
// it is shut (model metres).
const float LID_OPEN = 1.85;
const float SINK = 0.95;

varying vec3 side;
varying vec3 spot;
varying flat float mask;

void vertex() {
	side = INSTANCE_CUSTOM.a < 0.5 ? own_side : (INSTANCE_CUSTOM.a < 1.5 ? foe_side : wreck_side);
	spot = VERTEX;
	mask = UV.x;
	int kind = int(round(UV.y));
	if (kind >= 9) {
		bool lost = INSTANCE_CUSTOM.a > 1.5;
		if (kind == 9) {
			VERTEX.zy += UV2 * max(INSTANCE_CUSTOM.r, 0.0);
		} else if (kind == 14) {
			VERTEX.zy += UV2 * max(-INSTANCE_CUSTOM.r, 0.0);
		} else if (kind == 13) {
			if (lost) {
				VERTEX = vec3(0.0);  // no body is shown
			}
		} else if (kind == 10) {
			float a = LID_OPEN * (lost ? 1.0 : INSTANCE_CUSTOM.g);
			mat2 swing = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
			VERTEX.zy = UV2 + swing * (VERTEX.zy - UV2);
			NORMAL.zy = swing * NORMAL.zy;
		} else if (kind == 11) {
			VERTEX.y -= SINK * (lost ? 1.0 : 1.0 - INSTANCE_CUSTOM.g);
		} else {
			float s = INSTANCE_CUSTOM.b;
			mat2 yaw = mat2(vec2(cos(s), sin(s)), vec2(-sin(s), cos(s)));
			vec2 mid = vec2(UV.x, UV2.x);
			VERTEX.xz = mid + yaw * (VERTEX.xz - mid);
			NORMAL.xz = yaw * NORMAL.xz;
			mask = 0.0;
		}
	} else if (kind > 0) {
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
