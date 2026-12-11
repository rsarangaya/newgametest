// The Fire Bolt's head and the impact fireball: ONE round ball of fire on a camera-facing quad. A radial falloff is torn by
// domain-warped fractal noise that drifts inward (two cross-faded layers, so it boils instead of sliding), which gives the
// billowy surface and the ragged edge; white core -> yellow -> orange -> red -> clear. `age` 0..1 burns it out into dark smoke.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"

uniform float seed = 0.0;
uniform float age : hint_range(0.0, 1.0) = 0.0;
uniform float heat = 1.0;
uniform float speed = 1.6;
uniform float fade = 1.0;
uniform float edge = 0.9;                               // how ragged the rim is

void vertex() {
	MODELVIEW_MATRIX = fx_billboard(VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX, 0.0, vec3(0.0));
}

float layer(vec2 p, float ph, float t) {
	vec2 q = p * 2.4 * (1.0 + ph * 0.7);                   // sampling further out as the phase runs = the pattern drifts inward
	vec2 w = vec2(fx_fbm(q * 0.8 + vec2(t * 0.5, seed)), fx_fbm(q * 0.8 + vec2(5.2 - t * 0.4, seed + 3.0))) - 0.5;
	return fx_fbm(q + w * 1.6 + vec2(seed * 2.0, t * 0.3));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float t = TIME * speed + seed * 3.7;
	float r = length(p);
	float ph1 = fract(t * 0.45);
	float ph2 = fract(t * 0.45 + 0.5);
	float w1 = 1.0 - abs(ph1 * 2.0 - 1.0);
	float n = layer(p, ph1, t) * w1 + layer(p, ph2, t + 7.0) * (1.0 - w1);
	float pulse = 1.0 + 0.05 * sin(TIME * 17.0 + seed);
	float f = (1.0 - r / pulse) * 1.2 + (n - 0.5) * edge * 1.5 - 0.1 - age * 0.95;
	float win = smoothstep(1.0, 0.78, r);
	float a = smoothstep(0.0, 0.22, f) * win;
	float h = f * heat;
	vec3 deep = vec3(0.5, 0.05, 0.0);
	vec3 red = vec3(0.95, 0.2, 0.02);
	vec3 orange = vec3(1.0, 0.48, 0.05);
	vec3 yellow = vec3(1.0, 0.85, 0.3);
	vec3 white = vec3(1.0, 0.97, 0.82);
	vec3 c = mix(deep, red, smoothstep(0.02, 0.2, h));
	c = mix(c, orange, smoothstep(0.18, 0.42, h));
	c = mix(c, yellow, smoothstep(0.4, 0.66, h));
	c = mix(c, white, smoothstep(0.7, 1.0, h));
	float sm = smoothstep(0.3, 0.9, age);
	c = mix(c, vec3(0.13, 0.11, 0.1), sm);
	a *= 1.0 - smoothstep(0.85, 1.0, age);
	a *= fade;
	float hot = smoothstep(0.4, 0.9, h) * (1.0 - sm);
	ALBEDO = c * a * (1.0 + hot * 0.45);
	ALPHA = a * mix(1.0, 0.45, hot);
}
