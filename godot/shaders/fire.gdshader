// A flame on a camera-facing quad (spell fire: the Fire Bolt head and tail, impact billows, lingering ground flames, trail
// tongues). Fractal noise scrolls upward through a teardrop (or round) mask so the edge licks and flickers; the heat runs
// white-yellow -> orange -> deep red -> clear. Premultiplied blending: the hot core adds light, the dark outer licks stay
// coloured on bright grass. `age` 0..1 burns it out (shrinks, goes red, then smoke grey).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"

uniform float seed = 0.0;
uniform float age : hint_range(0.0, 1.0) = 0.0;
uniform float roundness : hint_range(0.0, 1.0) = 0.0;   // 0 a tongue of flame, 1 a ball
uniform float heat = 1.0;
uniform float speed = 2.6;
uniform float upright : hint_range(0.0, 1.0) = 1.0;
uniform float smoky = 0.5;                              // how far the burnt-out end goes to grey smoke
uniform float fade = 1.0;
uniform vec3 axis = vec3(0.0);                          // stretch the flame along this world direction (0: use `upright`)
uniform sampler2D shape : source_color, filter_linear;  // a hand-drawn flame (assets/vfx): its outline replaces the teardrop
uniform float use_shape : hint_range(0.0, 1.0) = 0.0;   // how much of the outline comes from the drawing (0 none, 1 all)
uniform float zoom = 1.6;                               // the drawings sit small in their square: enlarge them
uniform float spin = 0.0;                               // turn the shape (round billows), radians per second

varying float vseed;

void vertex() {
	MODELVIEW_MATRIX = fx_billboard(VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX, upright, axis);
	vseed = seed + fx_pseed(MODEL_MATRIX[3].xyz) * 9.0;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;                                            // up is +y
	float t = TIME * speed + vseed * 3.7;
	float n = fx_fbm(vec2(p.x * 1.8 + vseed * 5.0, p.y * 1.5 - t));       // scrolls down the quad, so the flame climbs
	float n2 = fx_noise(vec2(p.x * 3.2 - vseed, p.y * 2.6 - t * 1.6));
	float up = clamp((p.y + 0.7) / 1.7, 0.0, 1.0);          // 0 at the base, 1 at the tip
	// teardrop: broad at the base, narrowing up; the ball is a plain disc
	float tear = 1.0 - length(vec2(p.x * mix(1.0, 1.0 + up * 1.9, 1.0 - roundness), (p.y + 0.25) * mix(0.62, 0.95, roundness)));
	float lick = (n - 0.5) * 1.15 + (n2 - 0.5) * 0.5 * up;
	float f = tear + lick * mix(0.6 + up * 0.7, 0.75, roundness) - age * 0.9;
	if (use_shape > 0.01) {
		// the drawn flame gives the outline (wobbled by the noise so it still licks); a shrunken copy of it is the hot core
		float ang = TIME * spin + vseed * 6.0 * step(0.001, abs(spin));
		vec2 q = vec2(p.x, -p.y + 0.15) / zoom;
		q = vec2(cos(ang) * q.x - sin(ang) * q.y, sin(ang) * q.x + cos(ang) * q.y);
		vec2 w = (vec2(n, n2) - 0.5) * (0.07 + 0.1 * up * (1.0 - roundness));
		vec2 uv = q * 0.5 + 0.5 + w;
		vec4 ts = texture(shape, uv);
		vec4 tc = texture(shape, (uv - 0.5) * 1.55 + 0.5);
		float m = ts.r * ts.a;
		float core = tc.r * tc.a;
		float ft = m * 0.75 + core * 0.55 - 0.12 + (n - 0.5) * 0.35 - up * 0.18 * (1.0 - roundness) - age * 0.9;
		f = mix(f, ft, use_shape);
	}
	// heat ramp
	vec3 deep = vec3(0.55, 0.03, 0.0);
	vec3 orange = vec3(1.0, 0.36, 0.03);
	vec3 yellow = vec3(1.0, 0.82, 0.22);
	vec3 white = vec3(1.0, 0.97, 0.78);
	float h = f * heat;
	vec3 c = mix(deep, orange, smoothstep(0.08, 0.38, h));
	c = mix(c, yellow, smoothstep(0.34, 0.62, h));
	c = mix(c, white, smoothstep(0.6, 0.88, h));
	float win = smoothstep(1.0, 0.6, abs(p.x)) * smoothstep(1.0, 0.65, abs(p.y));    // nothing reaches the quad's edge
	float a = smoothstep(0.0, 0.26, f) * win;
	// burnt out: grey-brown smoke
	vec3 smoke = vec3(0.16, 0.13, 0.12);
	float sm = smoothstep(0.35, 0.95, age) * smoky;
	c = mix(c, smoke, sm);
	a *= 1.0 - smoothstep(0.82, 1.0, age);
	a *= fade;
	float hot = smoothstep(0.45, 0.85, h) * (1.0 - sm);       // hot parts add light, cool parts just cover
	ALBEDO = c * a * (1.0 + hot * 0.5);
	ALPHA = a * mix(0.95, 0.4, hot);
}
