// Fog of war as FogLayer uploads it: one texel per cell holding Vision.Fog
// (0 never seen, 1 seen before, 2 in sight now) in a byte, filtered so its
// edges are soft. Where no texture is set everything is in sight.
uniform sampler2D fog : filter_linear, hint_default_white;
// How dark ground is that was never seen, and that was seen before
// (StylePack.fog_unexplored, fog_explored).
uniform float fog_unexplored : hint_range(0.0, 1.0) = 1.0;
uniform float fog_explored : hint_range(0.0, 1.0) = 0.5;

// Darkness at `uv` (0..1 across the map), 0 = clear.
float fog_dark(vec2 uv) {
	float seen = texture(fog, uv).r * 255.0;
	return seen < 1.0 ? mix(fog_unexplored, fog_explored, seen) : mix(fog_explored, 0.0, min(seen - 1.0, 1.0));
}
