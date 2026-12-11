// A hand-drawn particle texture (assets/vfx, Kenney's Particle Pack) tinted by `col` on a camera-facing quad (or lying flat when
// `billboard` is 0): sparks, glints, flares, rings, swirls, scorch marks. Premultiplied alpha: `glow` 1 adds light, 0 covers
// like normal blending. The turn comes from the quad's position (so every particle sits at its own angle) plus `spin`.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"

uniform sampler2D shape : source_color, filter_linear;
uniform vec4 col : source_color = vec4(1.0);
uniform float glow = 1.0;
uniform float spin = 0.0;                               // radians per second
uniform float turn = 0.0;                               // how far each quad's own angle varies (0 none, 1 anything)
uniform float twinkle = 0.0;                            // 0 steady, 1 blinks on and off
uniform float rate = 9.0;
uniform float seed = 0.0;
uniform float fade = 1.0;
uniform float billboard = 1.0;

varying float vseed;

void vertex() {
	if (billboard > 0.5) {
		MODELVIEW_MATRIX = fx_billboard(VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX, 0.0, vec3(0.0));
	}
	vseed = seed + fx_pseed(MODEL_MATRIX[3].xyz);
}

void fragment() {
	vec2 p = UV - 0.5;
	float ang = vseed * 6.2832 * turn + TIME * spin * (1.0 + 0.4 * sin(vseed * 31.0));
	float cs = cos(ang);
	float sn = sin(ang);
	p = vec2(cs * p.x - sn * p.y, sn * p.x + cs * p.y) + 0.5;
	vec4 t = texture(shape, p);
	float inside = step(0.0, p.x) * step(p.x, 1.0) * step(0.0, p.y) * step(p.y, 1.0);
	float m = t.r * t.a * inside;
	float tw = 1.0 - twinkle + twinkle * (0.25 + 0.75 * pow(0.5 + 0.5 * sin(TIME * rate + vseed * 40.0), 2.0));
	float a = m * col.a * fade * tw;
	ALBEDO = col.rgb * a;
	ALPHA = a * (1.0 - glow);
}
