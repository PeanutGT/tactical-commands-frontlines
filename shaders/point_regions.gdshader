shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;
// Districts of the points of interest and the HQs (PointRegions), as a second pass over
// the ground's own material, so they lie exactly on it. A border in the
// holder's colour fades inwards; as it is taken, the taker's colour closes in
// from the border. Both keep off the middle, where the fighting is. Widths are in screen pixels.

// Per cell: point index (255 none), distance to the border in 1/16 cells.
uniform sampler2D regions : filter_nearest, repeat_disable;
// Per district: holder's colour, a = 1 when held, 2 for an HQ (a stronger
// tint, and a full border against its own side's points too).
uniform vec4 owners[32];
// Per point: taker's colour, a = 0..1 of the way to being taken.
uniform vec4 takers[32];
// Per point: x, z of its centre, how far its border is at most (cells),
// 1 while both sides are on it.
uniform vec4 places[32];
// Radius points are really taken from, in cells.
uniform float radius = 3.0;
// Cells one screen pixel covers.
uniform float cells_per_px = 0.04;
// Ground directions (x, z) of the top and the right of the screen.
uniform vec2 up = vec2(0.0, -1.0);
uniform vec2 right = vec2(1.0, 0.0);
uniform vec3 side_a = vec3(0.5, 0.88, 1.0);
uniform vec3 side_b = vec3(1.0, 0.5, 0.5);
// Tint over the whole of a held district.
uniform float fill : hint_range(0.0, 0.5) = 0.08;
// How solid borders and hatching are; low close up, where they are in the way.
uniform float lines : hint_range(0.0, 1.0) = 1.0;
// How strongly the four corner marks of the capture area show.
uniform float marks : hint_range(0.0, 1.0) = 1.0;

varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float band(float v, float mid, float half_w) {
	return 1.0 - smoothstep(half_w - 0.5, half_w + 0.5, abs(v - mid));
}

vec3 spline(float f) {
	return vec3(0.5 * (1.0 - f) * (1.0 - f), 0.75 - (f - 0.5) * (f - 0.5), 0.5 * f * f);
}

// District at `p`, its strongest rival there and the distance to the border
// between them (cells), along a smooth curve through the cells.
void district(vec2 p, out int own, out int rival, out float dist) {
	ivec2 size = textureSize(regions, 0);
	ivec2 cell = ivec2(floor(p));
	vec3 wx = spline(fract(p.x));
	vec3 wy = spline(fract(p.y));
	int id[9];
	float d[9];
	bool same = true;
	for (int k = 0; k < 9; k++) {
		ivec2 o = ivec2(k % 3, k / 3);
		vec2 t = texelFetch(regions, clamp(cell + o - 1, ivec2(0), size - 1), 0).rg * 255.0;
		id[k] = int(round(t.x));
		d[k] = t.y / 16.0 * wx[o.x] * wy[o.y];
		same = same && id[k] == id[0];
	}
	float all = d[0] + d[1] + d[2] + d[3] + d[4] + d[5] + d[6] + d[7] + d[8];
	own = id[0];
	rival = id[0];
	dist = all;
	if (same) {
		return;
	}
	float best = -1.0;
	float second = -1.0;
	for (int k = 0; k < 9; k++) {
		float sum = 0.0;
		for (int j = 0; j < 9; j++) {
			sum += id[j] == id[k] ? d[j] : 0.0;
		}
		if (sum > best) {
			if (id[k] != own || best < 0.0) {
				second = best;
				rival = own;
			}
			best = sum;
			own = id[k];
		} else if (id[k] != own && sum > second) {
			second = sum;
			rival = id[k];
		}
	}
	dist = max(best - max(second, 0.0), 0.0);
}

void fragment() {
	int own;
	int rival;
	float dist;
	district(at, own, rival, dist);
	if (own >= 32) {
		discard;
	}
	vec4 holder = owners[own];
	vec4 taker = takers[own];
	vec4 place = places[own];
	float px = dist / cells_per_px;
	vec2 screen = vec2(dot(at, right), -dot(at, up)) / cells_per_px;
	float slant = screen.x + screen.y;
	vec3 col = holder.rgb;
	// Border: quiet between two districts of one side and along the map's
	// edge, broken where nobody holds the district.
	bool hq = holder.a > 1.5 || (rival < 32 && owners[rival].a > 1.5);
	bool quiet = rival == 255 || (rival < 32 && !hq && owners[rival].rgb == holder.rgb && takers[rival].a == 0.0 && taker.a == 0.0);
	float strong = quiet ? 0.45 : 1.0;
	float broken = holder.a > 0.5 ? 1.0 : 0.25 + 0.75 * step(0.4, fract(slant / 16.0));
	float line = band(px, 1.6, 1.5) * strong * broken;
	float alpha = holder.a * fill + mix(0.14, 0.34, min(holder.a, 1.0)) * strong * exp(-px / 13.0);
	// Being taken: hatching in from the border to the share done; fought over:
	// both colours in a belt along it.
	float hatch = 1.0 - smoothstep(1.4, 2.4, abs(mod(slant, 12.0) - 6.0));
	if (place.w > 0.5) {
		vec3 two = mod(floor(slant / 12.0), 2.0) < 1.0 ? side_a : side_b;
		float belt = hatch * exp(-px / 38.0);
		col = mix(col, two, max(step(0.05, belt), line));
		alpha = max(alpha, belt * 0.7);
		line = band(px, 1.6, 1.5);
	} else if (taker.a > 0.0) {
		float front = (dist - taker.a * place.z) / cells_per_px;
		float in_reach = 1.0 - smoothstep(-0.5, 0.5, front);
		float lead = band(front, 0.0, 1.5);
		float cover = max(hatch * 0.26 * in_reach, lead * 0.7);
		col = mix(col, taker.rgb, max(cover > alpha ? 1.0 : 0.0, line * in_reach));
		alpha = max(alpha, cover);
	}
	alpha = max(alpha, line * 0.9) * lines;
	// Four short marks at the corners of the area it is taken from.
	vec2 rel = at - place.xy;
	float from = length(rel);
	float turn = fract(atan(dot(rel, right), dot(rel, up)) / TAU + 1.0);
	float along = abs(fract(turn * 4.0) - 0.5) * 0.25;
	float corner = (1.0 - step(0.03, along)) * marks;
	float mark = band((from - radius) / cells_per_px, 0.0, 1.3) * corner;
	float case_ = band((from - radius) / cells_per_px, 0.0, 2.8) * corner;
	col = mix(mix(col, vec3(0.08, 0.09, 0.11), step(0.01, case_)), vec3(0.92, 0.93, 0.9), mark);
	alpha = max(alpha, max(mark * 0.9, case_ * 0.5));
	ALBEDO = pow(col, vec3(2.2));
	ALPHA = alpha;
}
