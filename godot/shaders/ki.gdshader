// The Monk's ki orb on a camera-facing quad: a violet-and-white swirl turning inside a round body (noise in twisted polar
// coordinates), a hot white heart, and an aura of energy wisps that flicker and stream outward. Premultiplied alpha.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"

uniform float seed = 0.0;
uniform float fade = 1.0;

void vertex() {
	MODELVIEW_MATRIX = fx_billboard(VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX, 0.0, vec3(0.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float t = TIME;
	float sa = ang + (1.3 - r) * 4.0 - t * 3.2;                     // twisted: the middle turns faster
	vec2 q = vec2(cos(sa), sin(sa)) * r;
	float n = fx_fbm(q * 3.2 + seed);
	float arms = smoothstep(0.38, 0.66, n);
	float body = smoothstep(0.58, 0.34, r + (n - 0.5) * 0.22);
	// aura: wisps that stream outward, flickering
	vec2 dir = vec2(cos(ang), sin(ang));
	float w = fx_fbm(dir * 2.2 + vec2(r * 1.6 - t * 2.4, seed + t * 0.5));
	float aura = smoothstep(1.0, 0.3, r + (w - 0.5) * 0.9) * (1.0 - body) * (0.7 + 0.3 * sin(t * 23.0 + w * 9.0));
	vec3 violet = vec3(0.5, 0.22, 1.0);
	vec3 pink = vec3(0.85, 0.5, 1.0);
	vec3 c = mix(violet, pink, arms) * body;
	c = mix(c, vec3(1.0), smoothstep(0.3, 0.0, r) * 0.9 * body);
	c += vec3(0.5, 0.3, 1.0) * aura * 0.8;
	float a = clamp(body + aura * 0.75, 0.0, 1.0) * fade;
	float hot = smoothstep(0.25, 0.0, r);
	ALBEDO = c * fade * (1.0 + hot * 0.3);
	ALPHA = a * mix(0.9, 0.5, hot);
}
