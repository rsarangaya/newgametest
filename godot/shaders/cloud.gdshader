// A soft curling puff on a camera-facing quad: smoke, cold vapour, mist. Noise swirls inside a round mask and drifts up.
// Premultiplied alpha: `glow` > 0 makes it add a little light (frost vapour); 0 keeps it a plain coloured cover (smoke).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"

uniform vec4 col : source_color = vec4(0.16, 0.13, 0.12, 1.0);
uniform float alpha = 0.6;
uniform float glow = 0.0;
uniform float seed = 0.0;
uniform float speed = 0.8;
uniform float fade = 1.0;

varying float vseed;

void vertex() {
	MODELVIEW_MATRIX = fx_billboard(VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX, 0.0, vec3(0.0));
	vseed = seed + fx_pseed(MODEL_MATRIX[3].xyz) * 9.0;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float t = TIME * speed + vseed * 4.0;
	// curl: warp the lookup by a slower noise so the wisps twist rather than slide
	vec2 w = vec2(fx_noise(p * 1.6 + vec2(t * 0.7, vseed)), fx_noise(p * 1.6 + vec2(vseed * 2.0, -t * 0.6))) - 0.5;
	float n = fx_fbm(p * 2.0 + w * 1.6 + vec2(0.0, -t));
	float d = smoothstep(1.0, 0.15, length(p) + (n - 0.5) * 0.85);
	float a = d * alpha * fade;
	vec3 c = col.rgb * (0.75 + n * 0.5);
	ALBEDO = c * a * (1.0 + glow);
	ALPHA = a * (1.0 - glow * 0.5);
}
