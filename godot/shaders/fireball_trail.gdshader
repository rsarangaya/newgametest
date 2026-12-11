// The Fire Bolt's tail: ONE ribbon that starts inside the ball and thins to a wisp. The quad runs from the ball (UV.y = 1) back
// along the flight (UV.y = 0) and turns about that line to face the camera. Noise scrolls toward the tail, the width and alpha
// taper away, and the colour goes from the ball's white-yellow to cooler, thinner orange.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"

uniform float seed = 0.0;
uniform float speed = 1.0;
uniform float fade = 1.0;

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec3 axis = normalize(MODEL_MATRIX[2].xyz);            // +Z of the projectile = back along the flight
	vec3 camn = normalize(INV_VIEW_MATRIX[3].xyz - pos);
	vec3 up = axis - camn * dot(axis, camn);
	up = dot(up, up) > 0.0001 ? normalize(up) : INV_VIEW_MATRIX[1].xyz;
	vec3 right = normalize(cross(up, camn));
	vec3 fwd = cross(right, up);
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * sc.x, 0.0), vec4(up * sc.y, 0.0), vec4(fwd, 0.0), vec4(pos, 1.0));
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float tau = 1.0 - UV.y;                                // 0 at the ball, 1 at the tail's end
	float t = TIME * speed + seed * 3.0;
	float len = 3.6;
	vec2 q = vec2(x * 1.4 + seed, tau * len * 0.9 - t * 3.5);   // scrolls toward the tail
	float n = fx_fbm(q + (vec2(fx_noise(q * 0.7 + 3.0), fx_noise(q * 0.7 + 9.0)) - 0.5) * 1.2);
	float hw = 0.62 * pow(max(1.0 - tau, 0.0), 1.25) + 0.015;     // half width, as a share of the quad's half width
	float dens = 1.0 - abs(x) / hw;
	float f = dens * 1.2 + (n - 0.5) * (1.5 + tau * 0.8) - tau * 0.3 + 0.1;
	float a = smoothstep(0.0, 0.4, f);
	a *= 1.0 - smoothstep(0.55, 1.0, tau);
	a *= smoothstep(0.0, 0.14, tau);   // eases in out of the ball: no hard front edge
	a *= fade;
	float h = f * (0.72 - 0.5 * tau);
	vec3 deep = vec3(0.5, 0.05, 0.0);
	vec3 red = vec3(0.95, 0.2, 0.02);
	vec3 orange = vec3(1.0, 0.48, 0.05);
	vec3 yellow = vec3(1.0, 0.85, 0.3);
	vec3 white = vec3(1.0, 0.97, 0.82);
	vec3 c = mix(deep, red, smoothstep(0.02, 0.2, h));
	c = mix(c, orange, smoothstep(0.18, 0.42, h));
	c = mix(c, yellow, smoothstep(0.4, 0.66, h));
	c = mix(c, white, smoothstep(0.7, 1.0, h));
	float hot = smoothstep(0.4, 0.9, h);
	ALBEDO = c * a * (1.0 + hot * 0.4);
	ALPHA = a * mix(1.0, 0.5, hot);
}
