// A column of light (FX.pillar: Heal, Holy Smite): additive, soft at the sides (brighter where you look along the surface),
// fading out towards the top, with bright streaks rising through it.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 col : source_color = vec4(1.0, 0.85, 0.45, 1.0);
uniform float fade = 1.0;

void fragment() {
	float edge = 1.0 - abs(dot(NORMAL, VIEW));                 // the sides glow, the middle stays clear
	float up = 1.0 - UV.y;                                      // UV.y runs top (0) to bottom (1) on a cylinder: fade upwards
	float vfade = smoothstep(0.0, 0.25, 1.0 - up) * smoothstep(1.0, 0.55, 1.0 - up);
	float streak = pow(0.5 + 0.5 * sin(UV.x * 40.0 + UV.y * 6.0 - TIME * 9.0), 6.0);
	float a = (0.25 + edge * 0.75) * (0.55 + streak * 0.8) * (1.0 - UV.y * 0.0) * fade;
	a *= smoothstep(0.0, 0.35, UV.y);                           // soft top
	ALBEDO = mix(col.rgb, vec3(1.0), streak * 0.5) * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
