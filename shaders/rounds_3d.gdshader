shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_premul_alpha, shadows_disabled, fog_disabled;
// Tracers, flashes, smoke and sparks of the 3D view (Rounds3D): one quad per
// instance that always faces the camera. The instance colour is the colour
// and opacity. INSTANCE_CUSTOM: r = 1 for a streak lying along the
// instance's x axis (0: a round puff), g = how much it glows instead of
// covering what is behind, b = how ragged a puff is, a = a number to tell
// puffs apart.

// How many lumps a ragged puff has across.
uniform float lumps : hint_range(1.0, 8.0) = 3.0;
// Where the soft edge of a puff begins, as a share of its radius.
uniform float core : hint_range(0.0, 1.0) = 0.35;

varying vec4 how;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	how = INSTANCE_CUSTOM;
	vec3 mid = MODEL_MATRIX[3].xyz;
	vec3 along = MODEL_MATRIX[0].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 at;
	if (how.r > 0.5) {
		vec3 across = cross(along, INV_VIEW_MATRIX[2].xyz);
		float l = length(across);
		at = mid + along * VERTEX.x + (l > 0.0001 ? across / l : INV_VIEW_MATRIX[1].xyz) * size * VERTEX.y;
	} else {
		at = mid + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size;
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a;
	if (how.r > 0.5) {
		// Bright at the head (x = 1), fading to the tail.
		a = smoothstep(-1.0, 0.8, p.x) * (1.0 - smoothstep(0.3, 1.0, abs(p.y)));
	} else {
		float n = noise(p * lumps + how.a * 37.0) * 0.65 + noise(p * lumps * 2.3 + how.a * 91.0) * 0.35;
		float r = length(p) + (n - 0.5) * how.b;
		a = 1.0 - smoothstep(core, 1.0, r);
	}
	a *= COLOR.a;
	ALBEDO = COLOR.rgb * a;
	ALPHA = a * (1.0 - how.g);
}
