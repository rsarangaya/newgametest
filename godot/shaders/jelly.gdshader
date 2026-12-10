// Slime jelly (monster.gd builds the slime from a sphere): a translucent, glossy body that is clearer in the middle and denser
// and brighter at the edges (fresnel), a flat-ish wider base where it sits, a soft wobble, and a wet highlight.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_always, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(0.35, 0.85, 0.6, 1.0);
uniform float phase = 0.0;          // per slime, so they don't wobble in step
uniform float clarity = 0.5;        // how see-through the middle is (0 = solid)

void vertex() {
	vec3 v = VERTEX;
	float low = smoothstep(0.05, -0.3, v.y);                 // the lower half spreads out and sits flat
	v.xz *= 1.0 + low * 0.18;
	v.y = max(v.y, -0.22);
	v += NORMAL * sin(TIME * 3.1 + v.y * 7.0 + v.x * 3.0 + phase) * 0.016;
	VERTEX = v;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - facing, 2.2);
	ALBEDO = mix(tint.rgb * 0.9, tint.rgb * 1.2, fres);
	ALPHA = clamp(1.0 - clarity + fres * 0.5, 0.0, 1.0);
	// a wet highlight: the sky reflected off the top, sharp, whatever the scene's lights do
	vec3 up_v = normalize((VIEW_MATRIX * vec4(0.3, 1.0, 0.2, 0.0)).xyz);
	float spec = pow(max(dot(reflect(-VIEW, NORMAL), up_v), 0.0), 60.0);
	EMISSION = tint.rgb * (0.25 + fres * 0.55) + vec3(1.0) * spec * 1.4;     // a glow at the rim, like light through jelly
	ALPHA = max(ALPHA, spec);
	ROUGHNESS = 0.06;
	SPECULAR = 0.9;
	METALLIC = 0.0;
}
