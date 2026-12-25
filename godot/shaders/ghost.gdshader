// M4.7b, Mira: a pale blue, see-through child. Unshaded; the model's own texture only shades the blue, so the face still reads.
shader_type spatial;
render_mode unshaded, depth_draw_always, cull_back, blend_mix;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool use_tex = false;
uniform float fade = 1.0;

void fragment() {
	vec4 c = albedo;
	if (use_tex) {
		c *= texture(albedo_tex, UV);
	}
	if (c.a < 0.35) {
		discard;
	}
	float l = dot(c.rgb, vec3(0.3, 0.6, 0.1));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = mix(vec3(0.28, 0.48, 0.85), vec3(0.86, 0.95, 1.0), clamp(l * 1.15 + rim * 0.7, 0.0, 1.0));
	ALPHA = (0.62 + rim * 0.25) * fade;
}
