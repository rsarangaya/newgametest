shader_type canvas_item;
// Shows the parchment map (a texture of the whole 1024 m) in a rect: the round minimap (turned by the camera yaw, with a circular mask) and the
// full-screen map (north up, with fog: the parts the player has not seen are blank parchment). center_w is the world (x, z) in the middle
// of the rect, scale the screen pixels per metre, view_px the rect size in pixels.
uniform sampler2D map_hi : filter_linear, repeat_disable;
uniform sampler2D map_lo : filter_linear, repeat_disable;
uniform sampler2D fog : filter_linear, repeat_disable;
uniform vec2 center_w = vec2(0.0);
uniform float yaw = 0.0;
uniform float scale = 1.0;
uniform vec2 view_px = vec2(100.0);
uniform bool circle = false;
uniform bool use_fog = false;
uniform bool use_lo = false;
uniform bool has_map = true;
uniform vec2 map_origin = vec2(-288.0, -512.0);
uniform float map_size = 1024.0;

const vec3 BLANK = vec3(0.86, 0.78, 0.60);
const vec3 BEYOND = vec3(0.20, 0.14, 0.09);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 sp = (UV - 0.5) * view_px;
	float c = cos(yaw);
	float s = sin(yaw);
	vec2 d = sp / scale;
	vec2 w = center_w + vec2(d.x * c + d.y * s, -d.x * s + d.y * c);     // the inverse of Vector2.rotated(yaw)
	vec2 uv = (w - map_origin) / map_size;
	vec3 col = BEYOND;
	if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
		vec3 m = has_map ? (use_lo ? texture(map_lo, uv).rgb : texture(map_hi, uv).rgb) : vec3(0.85, 0.78, 0.6);
		if (use_fog) {
			float f = texture(fog, uv).r + (vnoise(w * 0.22) - 0.5) * 0.45 + (vnoise(w * 0.9) - 0.5) * 0.12;
			float seen = smoothstep(0.42, 0.58, f);
			float edge = seen * (1.0 - seen) * 4.0;
			vec3 blank = BLANK * (0.93 + 0.10 * vnoise(w * 0.8) + 0.05 * vnoise(w * 0.07));
			m = mix(blank, m, seen);
			m = mix(m, vec3(0.30, 0.20, 0.11), edge * 0.28);               // the ink bleeds a little where the drawing stops
		}
		col = m;
	}
	float a = 1.0;
	if (circle) {
		float r = view_px.x * 0.5;
		float l = length(sp);
		a = 1.0 - smoothstep(r - 1.2, r, l);
		col *= mix(1.0, 0.72, smoothstep(0.78, 1.0, l / r));            // the paper darkens towards the rim
	}
	COLOR = vec4(col, a);
}
