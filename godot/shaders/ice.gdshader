// Ice on a faceted mesh (the Ice Lance shard, impact spikes): pale cyan to white, a bright rim where it turns edge-on, glints
// that flash as the facets turn to the light, cloudy depth inside and a few bright cracks, slightly see-through. Premultiplied.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"

uniform float fade = 1.0;
uniform float seed = 0.0;

varying vec3 lpos;
varying vec3 lnrm;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) {
		n = -n;
	}
	float fres = pow(1.0 - clamp(abs(dot(n, VIEW)), 0.0, 1.0), 1.8);
	float lit = clamp(dot(n, normalize(vec3(-0.35, 0.65, 0.67))), 0.0, 1.0);
	float spec = pow(lit, 7.0);
	float fh = fx_hash(vec2(dot(normalize(lnrm), vec3(12.9, 78.2, 37.7)) + seed, 1.0));    // each face its own tone
	vec3 deep = vec3(0.14, 0.5, 0.88);
	vec3 pale = vec3(0.72, 0.94, 1.0);
	float cloud = fx_fbm(lpos.xy * 7.0 + lpos.z * 4.0 + seed);
	float crack = pow(1.0 - abs(fx_noise(lpos.xz * 9.0 + lpos.y * 5.0 + seed * 3.0) * 2.0 - 1.0), 9.0);
	vec3 c = mix(deep, pale, clamp(0.25 + lit * 0.5 + fh * 0.35 + cloud * 0.3, 0.0, 1.0));
	c = mix(c, vec3(1.0), fres * 0.75 + crack * 0.6);
	float a = mix(0.62, 1.0, clamp(fres + crack * 0.5 + cloud * 0.25, 0.0, 1.0)) * fade;
	ALBEDO = (c * a + vec3(spec * 0.9 * fade));
	ALPHA = a;
}
