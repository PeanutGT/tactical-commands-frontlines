shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Edge of a point's capture area, drawn on a band of ground round it
// (PointAreas3D). UV = place relative to the point's centre, in cells. Widths
// are in screen pixels, so the edge reads the same at every zoom, and angles
// count clockwise from the top of the screen, however the camera is turned.

// 0 = line on the map (solid when held, dashed when nobody holds it),
// 1 = ticks like a dial, 2 = four corner brackets.
uniform int look = 0;
// Radius of the capture area, in cells.
uniform float radius = 6.0;
// Cells one screen pixel covers.
uniform float cells_per_px = 0.04;
// Ground directions (x, z) of the top and the right of the screen.
uniform vec2 up = vec2(0.0, -1.0);
uniform vec2 right = vec2(1.0, 0.0);
// Colours of the holder and of the side taking the point.
uniform vec3 owner_color : source_color = vec3(1.0);
uniform vec3 taker_color : source_color = vec3(1.0);
uniform vec3 ink : source_color = vec3(0.08, 0.09, 0.11);
// 1 = somebody holds it.
uniform float held = 0.0;
// 0..1 of the way to being taken.
uniform float share = 0.0;
// 1 = both sides are on it: the two colours alternate and creep round.
uniform float contested = 0.0;
uniform vec3 side_a : source_color = vec3(0.5, 0.88, 1.0);
uniform vec3 side_b : source_color = vec3(1.0, 0.5, 0.5);

varying vec2 at;

void vertex() {
	at = UV;
}

// 1 inside a band `half_w` pixels either side of `mid`, soft over a pixel.
float band(float v, float mid, float half_w) {
	return 1.0 - smoothstep(half_w - 0.5, half_w + 0.5, abs(v - mid));
}

void fragment() {
	float turn = fract(atan(dot(at, right), dot(at, up)) / TAU + 1.0);
	float px = (length(at) - radius) / cells_per_px;
	float around = TAU * radius / cells_per_px;
	float taken = share > 0.0 && turn < share ? 1.0 : 0.0;
	vec3 col = mix(owner_color, taker_color, taken);
	float line = 0.0;
	float edge = 0.0;
	float wash = 0.0;
	if (look == 0) {
		float dashes = clamp(exp2(floor(log2(around / 20.0))), 8.0, 64.0);
		float phase = turn * dashes + contested * TIME * 0.6;
		if (contested > 0.5) {
			col = mod(floor(phase), 2.0) < 1.0 ? side_a : side_b;
		}
		float on = max(held, max(taken, contested));
		float gap = band(fract(phase) * around / dashes, 0.5 * around / dashes, 0.3 * around / dashes);
		on = max(on, gap);
		float w = mix(1.3, 2.6, max(taken, contested));
		line = band(px, 0.0, w) * on;
		edge = band(px, 0.0, w + 1.5) * on;
		wash = px < 0.0 ? 0.22 * exp(px * cells_per_px / 0.5) : 0.0;
	} else if (look == 1) {
		float ticks = 20.0;
		float k = floor(turn * ticks);
		float side_px = (fract(turn * ticks) - 0.5) * around / ticks;
		taken = share > 0.0 && (k + 0.5) / ticks < share ? 1.0 : 0.0;
		col = mix(owner_color, taker_color, taken);
		if (contested > 0.5) {
			col = mod(k + floor(TIME * 1.5), 2.0) < 1.0 ? side_a : side_b;
		}
		float big = clamp(around / 500.0, 0.5, 1.0);
		float deep = mix(5.0, 8.0, max(taken, contested)) * big;
		float wide = mix(1.6, 2.6, max(taken, contested)) * big;
		line = band(px, -deep, deep) * band(side_px, 0.0, wide);
		edge = band(px, -deep, deep + 1.5) * band(side_px, 0.0, wide + 1.5);
	} else {
		float q = (fract(turn * 4.0) - 0.5) * 0.25 * around;
		float half_len = 0.052 * around;
		if (contested > 0.5) {
			col = mod(floor(turn * 4.0), 2.0) < 1.0 ? side_a : side_b;
		} else {
			col = share > 0.0 ? taker_color : owner_color;
		}
		float hook = min(9.0, half_len * 0.5);
		line = max(band(px, 0.0, 1.8) * band(q, 0.0, half_len), band(px, -hook, hook) * band(abs(q), half_len, 1.8));
		edge = max(band(px, 0.0, 3.3) * band(q, 0.0, half_len + 1.5), band(px, -hook, hook + 1.5) * band(abs(q), half_len, 3.3));
	}
	ALBEDO = mix(mix(owner_color, ink, step(0.001, edge)), col, line);
	ALPHA = max(max(line * 0.95, edge * 0.6), wash);
}
