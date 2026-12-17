// A cloak swings as its wearer moves: the part below the hips is pushed back and out by `flare` (0 standing, 1 sprinting) and
// sways a little. Shared by the cloak's toon shader and its outline, so the two stay together. Model space is the skeleton's:
// y up, the character faces +z.
uniform float flare = 0.0;
uniform float sway_amt = 1.0;
vec3 cloak_move(vec3 v) {
	float k = smoothstep(1.0, 0.42, v.y);
	vec3 o = v;
	o.z -= (0.30 * flare + 0.012 * sway_amt * sin(TIME * 2.3 + v.y * 4.0)) * k * k;
	o.y += 0.06 * flare * k * k;
	o.x += 0.010 * sway_amt * sin(TIME * 1.7 + v.y * 3.0 + v.x * 6.0) * k * (0.5 + flare);
	o.x *= 1.0 + 0.14 * flare * k;
	return o;
}
