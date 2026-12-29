// Paint of soldiers and vehicles, shared by unit_model and vehicle_model.

// Light added on top of the sun and ambient light, so models stand out from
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
uniform float blotches : hint_range(0.2, 4.0) = 1.5;

// `mask`: how much of `side`, the side's colour, the paint takes; -1: the
// side's camouflage at `spot` (model metres) instead.
vec3 unit_paint(vec3 color, float mask, vec3 side, vec3 spot) {
	// Paints and side colours are picked by eye as sRGB; the full 2.2 would
	// crush the dark parts under this light.
	vec3 paint = pow(color, vec3(contrast));
	vec3 tint = side;
	if (mask < 0.0) {
		vec2 p = (spot.xz + spot.y * 0.6) * blotches;
		float n = sin(p.x * 1.7 + sin(p.y * 1.3) * 1.4) + sin(p.y * 1.9 + sin(p.x * 1.1 + 2.0) * 1.6);
		float dark = step(0.35, n);
		// The enemy's side colour is the redder one.
		tint = side.r > side.b ? mix(foe_camo, foe_blotch, dark) : mix(own_camo, own_blotch, dark);
	}
	return mix(paint, paint * pow(tint, vec3(contrast)), abs(mask));
}
