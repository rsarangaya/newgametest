shader_type canvas_item;
// The ground of the parchment map, painted once into a texture (mapdraw.gd): paper, a green-ochre wash by height, ink hachures on the
// slopes that face away from the light, painted water with an inked shore and ripple lines, and the burnt edge of the sheet.
// hmap is the 513 x 513 height grid: R height, G water (0.5 at the shore), B beach, A hill shade (0.5 flat).
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform float world_size = 1024.0;
uniform vec2 origin = vec2(-288.0, -512.0);
uniform float grid_n = 513.0;
uniform float hmin = -8.0;
uniform float hmax = 30.0;

const vec3 PAPER = vec3(0.90, 0.84, 0.66);
const vec3 LAND_LOW = vec3(0.66, 0.76, 0.48);
const vec3 LAND_HIGH = vec3(0.74, 0.64, 0.45);
const vec3 SAND = vec3(0.90, 0.82, 0.58);
const vec3 SEA_SHALLOW = vec3(0.66, 0.78, 0.76);
const vec3 SEA_DEEP = vec3(0.50, 0.65, 0.70);
const vec3 INK = vec3(0.22, 0.15, 0.10);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 wp = origin + UV * world_size;                                 // world metres (x east, z south)
	vec2 huv = ((wp - origin) / 2.0 + 0.5) / grid_n;                     // texel i sits at x = 2 i + origin.x
	vec4 m = texture(hmap, huv);
	float h = mix(hmin, hmax, m.r);
	float g = m.g;
	float fw = fwidth(g);
	float grain = vnoise(wp * 1.1) * 0.5 + vnoise(wp * 3.7) * 0.3 + vnoise(wp * 0.06) * 0.6;
	float fibre = vnoise(vec2(wp.x * 0.3, wp.y * 4.0)) * 0.5 + vnoise(vec2(wp.x * 4.0, wp.y * 0.3)) * 0.5;
	// land: a wash that goes from green to ochre with height, sand on the beaches
	vec3 land = mix(LAND_LOW, LAND_HIGH, smoothstep(2.0, 15.0, h));
	land = mix(land, PAPER, 0.08 + 0.12 * vnoise(wp * 0.04));
	float stip = step(0.82, hash(floor(wp * 0.9)));
	land = mix(land, SAND, clamp(m.b * (0.8 + 0.2 * stip), 0.0, 1.0));
	// hachures: short ink strokes across the slopes that face away from the light
	float dark = clamp((0.5 - m.a) * 5.0, 0.0, 1.0);
	float hp = abs(fract((wp.x - wp.y) * 0.30 + hash(floor(wp * 0.05)) * 0.3) - 0.5) * 2.0;
	float hatch = (1.0 - smoothstep(0.05, 0.05 + 0.5 * dark, hp)) * smoothstep(0.1, 0.35, dark);
	land = mix(land, INK, hatch * 0.55);
	land *= 1.0 + clamp((m.a - 0.5) * 0.9, 0.0, 0.14);                  // the lit side is a touch lighter
	// water: a wash that deepens away from the shore, ripple lines parallel to it, an inked shoreline
	vec3 sea = mix(SEA_SHALLOW, SEA_DEEP, smoothstep(0.5, 1.0, g));
	float rip = 0.0;
	for (int i = 0; i < 2; i++) {
		float lv = 0.66 + float(i) * 0.17;
		rip = max(rip, 1.0 - smoothstep(fw * 0.5, fw * 1.4, abs(g - lv)));
	}
	sea = mix(sea, vec3(0.86, 0.92, 0.88), rip * 0.55);
	float wet = smoothstep(0.46, 0.54, g);
	vec3 col = mix(land, sea, wet);
	float shore = 1.0 - smoothstep(fw * 0.6, fw * 1.7 + 0.002, abs(g - 0.5));
	col = mix(col, INK, shore * 0.8);
	// paper: grain, fibres, stains
	col = mix(col, PAPER, 0.10);
	col *= 0.90 + 0.12 * grain + 0.04 * fibre;
	// the burnt edge of the sheet
	float e = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y)) * world_size / 480.0;   // the edge's width in metres as on the first map
	float burn = 1.0 - smoothstep(0.0, 0.05 + 0.02 * vnoise(wp * 0.15), e);
	col = mix(col, vec3(0.30, 0.20, 0.11), burn * 0.9);
	float rule = 1.0 - smoothstep(0.0015, 0.004, abs(e - 0.028));         // a thin ink rule inside the edge
	col = mix(col, INK, rule * 0.7);
	COLOR = vec4(col, 1.0);
}
