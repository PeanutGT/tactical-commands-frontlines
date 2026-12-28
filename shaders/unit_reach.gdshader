shader_type canvas_item;
// Sight and range of the selected units on the ground (ReachLayer). One texel
// per cell: red where they see, green where they can fire.

// Colour of the edge of what is seen; its fill is a trace of it.
uniform vec4 sight : source_color = vec4(0.75, 0.93, 1.0, 0.6);
// Colour of the edge of the range.
uniform vec4 reach : source_color = vec4(1.0, 0.75, 0.25, 0.9);
// Opacity of the fills, as a share of the edges'.
uniform float fill : hint_range(0.0, 1.0) = 0.13;

float edge(float v) {
	return 1.0 - smoothstep(0.03, 0.2, abs(v - 0.5));
}

void fragment() {
	vec2 at = texture(TEXTURE, UV).rg;
	float a = sight.a * max(edge(at.r) * 0.8, step(0.5, at.r) * fill);
	float b = reach.a * max(edge(at.g), step(0.5, at.g) * fill);
	float both = max(a, b);
	COLOR = vec4(mix(sight.rgb, reach.rgb, b / max(a + b, 0.001)), both);
}
