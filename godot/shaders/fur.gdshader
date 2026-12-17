// A furred animal (the wolf), cel shaded like toon.gdshader but with three light bands and a coat painted from the surface direction:
// darker on the back, mid on the flanks, pale on the belly and the muzzle, with a soft grain of fur. The mesh has no UVs, no vertex
// colours and no texture, so everything here comes from the normal and the position (in the model's own space, `muzzle_x` and up).
shader_type spatial;
render_mode cull_back;

uniform vec3 back_col : source_color = vec3(0.27, 0.22, 0.19);
uniform vec3 mid_col : source_color = vec3(0.47, 0.40, 0.34);
uniform vec3 belly_col : source_color = vec3(0.80, 0.74, 0.66);
uniform vec3 shadow_tint = vec3(0.56, 0.52, 0.70);
uniform float rim = 0.4;
uniform float muzzle_x = 3.55;          // model space: from here to the nose the coat goes pale
uniform float muzzle_y = 4.75;          // ... below this height (not the brow)
uniform float grain = 0.18;

varying vec3 wnrm;
varying vec3 opos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p), u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	opos = VERTEX;
}

void fragment() {
	float up = normalize(wnrm).y;
	vec3 c = mix(belly_col, mid_col, smoothstep(-0.6, -0.05, up));
	c = mix(c, back_col, smoothstep(0.2, 0.8, up));
	float mz = smoothstep(muzzle_x, muzzle_x + 0.35, opos.x) * (1.0 - smoothstep(muzzle_y - 0.3, muzzle_y, opos.y));
	c = mix(c, belly_col, mz * 0.85);
	float g = vnoise(opos.xy * 6.0 + vec2(opos.z * 3.0)) * 0.6 + vnoise(opos.xz * 13.0) * 0.4;     // fur in streaks along the body
	c *= 1.0 - grain + grain * 2.0 * g;
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.0, 0.04, ndl) * smoothstep(0.3, 0.5, ATTENUATION);
	float hi = smoothstep(0.55, 0.6, ndl) * lit;                       // a third band: the part facing the sun
	vec3 lc = LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += lc * mix(shadow_tint, vec3(1.0), lit) * (0.88 + 0.22 * hi);
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	DIFFUSE_LIGHT += lc * smoothstep(0.66, 0.7, fres) * rim * (0.35 + 0.65 * lit);
}
