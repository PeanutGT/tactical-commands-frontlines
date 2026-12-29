shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Foot soldiers with a skeleton (ManModels), one MultiMesh a kind.
// Vertex COLOR = paint, UV.x = how much of the side's colour the part takes
// (-1: the side's camouflage instead), CUSTOM0 = its two bones and the share
// of the second. INSTANCE_CUSTOM = (row of `frames` he shows, row he showed
// before, share of that one still left, side: 0 the player's, 1 the enemy's). The
// instance colour multiplies the paint, which darkens the wounded.

// All animations: a row a frame, three texels a bone (rows of its matrix).
uniform sampler2D frames : filter_nearest, repeat_disable;
// The same for men lying as they fell, a row a man; rows below 0 are here.
uniform sampler2D fallen : filter_nearest, repeat_disable;
// Colour of helmets and shoulders of either side.
uniform vec3 own_side = vec3(0.42, 0.62, 0.92);
uniform vec3 foe_side = vec3(0.92, 0.4, 0.34);
// Light added on top of the sun and ambient light, so figures stand out from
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
uniform float blotches : hint_range(0.2, 20.0) = 11.0;
// How much lighter the small flecks between the blotches are.
uniform float flecks : hint_range(0.0, 1.0) = 0.3;

varying flat float foe;
varying vec3 spot;

mat4 bone_at(int bone, int row) {
	vec4 a;
	vec4 b;
	vec4 c;
	if (row >= 0) {
		a = texelFetch(frames, ivec2(bone * 3, row), 0);
		b = texelFetch(frames, ivec2(bone * 3 + 1, row), 0);
		c = texelFetch(frames, ivec2(bone * 3 + 2, row), 0);
	} else {
		a = texelFetch(fallen, ivec2(bone * 3, -row - 1), 0);
		b = texelFetch(fallen, ivec2(bone * 3 + 1, -row - 1), 0);
		c = texelFetch(fallen, ivec2(bone * 3 + 2, -row - 1), 0);
	}
	return transpose(mat4(a, b, c, vec4(0.0, 0.0, 0.0, 1.0)));
}

mat4 pose_at(vec3 bones, int row) {
	mat4 m = bone_at(int(bones.x + 0.5), row);
	if (bones.z > 0.01) {
		m = m * (1.0 - bones.z) + bone_at(int(bones.y + 0.5), row) * bones.z;
	}
	return m;
}

void vertex() {
	foe = INSTANCE_CUSTOM.w;
	spot = VERTEX;
	mat4 m = pose_at(CUSTOM0.xyz, int(floor(INSTANCE_CUSTOM.x + 0.5)));
	if (INSTANCE_CUSTOM.z > 0.01) {
		m = m * (1.0 - INSTANCE_CUSTOM.z) + pose_at(CUSTOM0.xyz, int(floor(INSTANCE_CUSTOM.y + 0.5))) * INSTANCE_CUSTOM.z;
	}
	VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mat3(m) * NORMAL + vec3(0.0, 1e-6, 0.0));
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(contrast));
	vec3 tint = mix(own_side, foe_side, foe);
	if (UV.x < 0.0) {
		vec2 p = (spot.xz + spot.y * vec2(0.6, 0.9)) * blotches;
		float n = sin(p.x * 1.7 + sin(p.y * 1.3) * 1.4) + sin(p.y * 1.9 + sin(p.x * 1.1 + 2.0) * 1.6);
		float dark = step(0.35, n);
		vec2 q = p.yx * 1.9 + 7.0;
		float fleck = step(1.05, sin(q.x * 1.3 + sin(q.y * 1.7) * 1.5) + sin(q.y * 1.6 + sin(q.x * 0.9) * 1.8));
		vec3 ground = foe > 0.5 ? foe_camo : own_camo;
		vec3 blotch = foe > 0.5 ? foe_blotch : own_blotch;
		tint = mix(mix(ground, blotch, dark), ground * 0.78 + blotch * 0.05 + flecks * 0.2, fleck * 0.7);
	}
	ALBEDO = mix(paint, paint * pow(tint, vec3(contrast)), abs(UV.x));
	EMISSION = ALBEDO * glow;
}
