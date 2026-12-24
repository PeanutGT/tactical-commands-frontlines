shader_type spatial;
render_mode depth_draw_never, blend_mix, shadows_disabled, specular_disabled;
// Shell holes on the ground (Craters3D): one flat quad per hole. A dark
// hollow, a rim of thrown-up earth lit from one side, and scorched ground
// that frays out around it. INSTANCE_CUSTOM.r tells holes apart.

// Colour of the bottom of the hole.
uniform vec3 hollow : source_color = vec3(0.13, 0.1, 0.075);
// Colour of the earth thrown up around it.
uniform vec3 earth : source_color = vec3(0.4, 0.32, 0.22);
// Colour of the burnt ground.
uniform vec3 scorch : source_color = vec3(0.1, 0.09, 0.08);
// Radius of the hole itself, as a share of the quad's half width.
uniform float hole : hint_range(0.05, 0.9) = 0.4;
// How dark the burnt ground is where it meets the rim.
uniform float burnt : hint_range(0.0, 1.0) = 0.6;

varying flat float seed;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	seed = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = noise(p * 3.5 + seed * 53.0) * 0.6 + noise(p * 9.0 + seed * 17.0) * 0.4;
	float r = length(p) + (n - 0.5) * 0.35;
	float inside = 1.0 - smoothstep(hole * 0.55, hole, r);
	float rim = smoothstep(hole * 0.75, hole, r) * (1.0 - smoothstep(hole, hole * 1.55, r));
	float burn = (1.0 - smoothstep(hole, 1.0, r)) * burnt;
	vec3 c = mix(scorch, earth * (0.8 + 0.5 * n), rim);
	ALBEDO = mix(c, hollow, inside);
	ALPHA = max(max(burn, rim * 0.85), inside * 0.92);
	ROUGHNESS = 1.0;
}
