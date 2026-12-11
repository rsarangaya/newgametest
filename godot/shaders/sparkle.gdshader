// A twinkling four-point star on a camera-facing quad (ice glitter, holy motes). Additive. Each one twinkles on its own beat.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.9, 0.5, 1.0);
uniform float seed = 0.0;
uniform float rate = 9.0;
uniform float fade = 1.0;

varying float vseed;

void vertex() {
	MODELVIEW_MATRIX = fx_billboard(VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX, 0.0, vec3(0.0));
	vseed = seed + fx_pseed(MODEL_MATRIX[3].xyz);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float tw = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(TIME * rate + vseed * 40.0), 2.0);
	float cross_ = exp(-abs(p.x) * 14.0) * exp(-abs(p.y) * 2.6) + exp(-abs(p.y) * 14.0) * exp(-abs(p.x) * 2.6);
	float core = exp(-dot(p, p) * 22.0);
	float a = (cross_ * 0.9 + core * 1.1) * tw * fade;
	ALBEDO = mix(col.rgb, vec3(1.0), core * 0.7) * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
