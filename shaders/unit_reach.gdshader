shader_type canvas_item;
// Sight and range of the selected units on the ground (ReachLayer). Red where
// they see, green where they can fire (UnitReach.image); the edge is the
// smooth curve through the half-way values, as wide on screen at every zoom.

// Colour of the edge of what is seen; its fill is a trace of it.
uniform vec4 sight : source_color = vec4(0.75, 0.93, 1.0, 0.6);
// Colour of the edge of the range.
uniform vec4 reach : source_color = vec4(1.0, 0.75, 0.25, 0.9);
// Opacity of the fills, as a share of the edges'.
uniform float fill : hint_range(0.0, 1.0) = 0.13;
// Width of the edges, in screen pixels.
uniform float width = 2.5;
// Pixels drawn per screen pixel (the decal picture is finer than the screen).
uniform float texels = 1.0;

// Cubic B-spline over the 4 x 4 texels around `uv` in four taps.
vec2 smooth_at(sampler2D map, vec2 uv, vec2 texel) {
	vec2 p = uv / texel - 0.5;
	vec2 f = fract(p);
	vec2 i = p - f;
	vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
	vec2 w1 = 2.0 / 3.0 - f * f * (2.0 - f) * 0.5;
	vec2 w3 = f * f * f / 6.0;
	vec2 w2 = 1.0 - w0 - w1 - w3;
	vec2 g0 = w0 + w1;
	vec2 g1 = w2 + w3;
	vec2 a = (i - 0.5 + w1 / g0) * texel;
	vec2 b = (i + 1.5 + w3 / g1) * texel;
	return (texture(map, a).rg * g0.x + texture(map, vec2(b.x, a.y)).rg * g1.x) * g0.y
			+ (texture(map, vec2(a.x, b.y)).rg * g0.x + texture(map, b).rg * g1.x) * g1.y;
}

// Edge (x) and inside (y) of the area where `v` is above one half.
vec2 outline(float v) {
	float slope = max(length(vec2(dFdx(v), dFdy(v))), 0.0001);
	float away = (v - 0.5) / slope / texels;
	return vec2(1.0 - smoothstep(width * 0.5 - 0.5, width * 0.5 + 0.5, abs(away)), clamp(away + 0.5, 0.0, 1.0));
}

void fragment() {
	vec2 at = smooth_at(TEXTURE, UV, TEXTURE_PIXEL_SIZE);
	vec2 s = outline(at.r);
	vec2 r = outline(at.g);
	float a = sight.a * max(s.x, s.y * fill);
	float b = reach.a * max(r.x, r.y * fill);
	COLOR = vec4(mix(sight.rgb, reach.rgb, b / max(a + b, 0.001)), max(a, b));
}
