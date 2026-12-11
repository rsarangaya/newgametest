// A frost bloom on the ground (Ice Lance impact): crystal cracks and six feathery spokes spread out from the middle (`grow`
// 0..1), over a milky patch, then it fades. Flat on a quad lying on the ground. Premultiplied.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"

uniform float grow : hint_range(0.0, 1.0) = 1.0;
uniform float fade = 1.0;
uniform float seed = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float edge = fx_noise(vec2(cos(ang), sin(ang)) * 2.4 + seed) * 0.35;
	float reach = grow * 0.95;
	float inside = 1.0 - smoothstep(reach * 0.7, reach, r + edge * reach * 0.5);
	float c1 = pow(1.0 - abs(fx_noise(p * 6.5 + seed) * 2.0 - 1.0), 7.0);
	float c2 = pow(1.0 - abs(fx_noise(p * 14.0 + seed * 2.0) * 2.0 - 1.0), 9.0);
	float spoke = pow(abs(cos(ang * 3.0 + fx_noise(p * 4.0 + seed) * 2.2)), 22.0) * smoothstep(1.0, 0.05, r);
	float feather = pow(abs(sin(ang * 12.0 + r * 18.0)), 14.0) * spoke * 0.8;       // little barbs off each spoke
	float lines = max(max(c1, c2 * 0.7), max(spoke, feather));
	float fill = (0.22 + 0.3 * fx_noise(p * 5.0 + seed)) * smoothstep(0.95, 0.15, r);
	float a = clamp(lines * 0.95 + fill, 0.0, 1.0) * inside * fade;
	vec3 c = mix(vec3(0.45, 0.8, 1.0), vec3(1.0), lines);
	ALBEDO = c * a * (1.0 + lines * 0.3);
	ALPHA = a * 0.85;
}
