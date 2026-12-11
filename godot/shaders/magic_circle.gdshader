// An isekai magic circle (FX.circle): drawn procedurally on a quad, additive and unshaded. Layers turn independently, as in
// anime: the outer double ring with a band of runes one way, the hexagram (two triangles, small circles at its points) the
// other, an inner ring and a seal in the middle. Every line has a soft glow behind it. `grow` 0..1 draws the circle on with a
// sweep (instant runes); `fade` fades it out.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 col : source_color = vec4(0.5, 0.8, 1.0, 1.0);
uniform float grow = 1.0;
uniform float fade = 1.0;
uniform float spin = 1.0;
uniform float seed = 0.0;
uniform float shade = 0.0;       // magic tiers: a dark glass disc behind the lines (0 = none: plain additive light), so the colours read on bright ground
uniform float detail = 0.0;       // magic tiers: 0 the plain circle; 1 adds a turning rune band and an eight-point star; 2 adds more rings and spokes

float hash(float n) { return fract(sin(n * 127.1 + seed * 311.7) * 43758.5453); }

// a line of width w at distance d, with a soft glow around it
float line(float d, float w) {
	return smoothstep(w, w * 0.35, d) + exp(-d * 55.0) * 0.35;
}

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

vec2 rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// a band of rune cells between radii r0 and r1, turned by `rt`
float runes(vec2 p, float r, float r0, float r1, float cells, float rt, float so) {
	if (r < r0 || r > r1) {
		return 0.0;
	}
	vec2 q0 = rot(p, rt);
	float a = atan(q0.y, q0.x);
	float ci = floor((a + PI) / TAU * cells) + so;
	vec2 q = vec2(fract((a + PI) / TAU * cells), (r - r0) / (r1 - r0));
	float h1 = hash(ci);
	float h2 = hash(ci + 17.0);
	float h3 = hash(ci + 41.0);
	float g = 1e3;
	if (h1 > 0.35) g = min(g, seg(q, vec2(0.5, 0.15), vec2(0.5, 0.85)));
	if (h2 > 0.4) g = min(g, seg(q, vec2(0.2, 0.2 + h3 * 0.5), vec2(0.8, 0.2 + h3 * 0.5)));
	if (h3 > 0.55) g = min(g, seg(q, vec2(0.2, 0.8), vec2(0.8, 0.2)));
	if (h1 < 0.3) g = min(g, abs(length(q - vec2(0.5)) - 0.22));
	return smoothstep(0.1, 0.03, g) * 0.85;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r > 1.02) {
		discard;
	}
	float t = TIME * spin;
	float ang = atan(p.y, p.x);                                         // -PI..PI
	float sweep = step(fract((ang + PI) / TAU), grow);                  // drawn on as `grow` goes 0 -> 1
	float v = 0.0;
	// outer double ring
	v += line(abs(r - 0.97), 0.012);
	v += line(abs(r - 0.865), 0.009);
	// rune band: 36 cells round the ring, each with a few strokes picked by hash (turning one way)
	vec2 po = rot(p, t * 0.35);
	float a2 = atan(po.y, po.x);
	float cells = 36.0;
	float ci = floor((a2 + PI) / TAU * cells);
	float cu = fract((a2 + PI) / TAU * cells);                          // 0..1 across the cell
	float cv = (r - 0.875) / 0.085;                                     // 0..1 across the band
	if (cv > 0.05 && cv < 0.95) {
		vec2 q = vec2(cu, cv);
		float g = 1e3;
		float h1 = hash(ci);
		float h2 = hash(ci + 17.0);
		float h3 = hash(ci + 41.0);
		if (h1 > 0.3) g = min(g, seg(q, vec2(0.5, 0.15), vec2(0.5, 0.85)));
		if (h2 > 0.4) g = min(g, seg(q, vec2(0.2, 0.3 + h3 * 0.4), vec2(0.8, 0.3 + h3 * 0.4)));
		if (h3 > 0.5) g = min(g, seg(q, vec2(0.2, 0.2), vec2(0.8, 0.8)));
		if (h1 < 0.3) g = min(g, abs(length(q - vec2(0.5)) - 0.25));
		if (h2 < 0.25) g = min(g, seg(q, vec2(0.25, 0.8), vec2(0.75, 0.8)));
		v += smoothstep(0.09, 0.03, g) * 0.9;
	}
	// hexagram turning the other way, with small circles at its points
	vec2 pi = rot(p, -t * 0.5);
	float R = 0.74;
	for (int k = 0; k < 2; k++) {
		float off = float(k) * PI / 3.0 + PI * 0.5;
		vec2 A = R * vec2(cos(off), sin(off));
		vec2 B = R * vec2(cos(off + TAU / 3.0), sin(off + TAU / 3.0));
		vec2 C = R * vec2(cos(off + 2.0 * TAU / 3.0), sin(off + 2.0 * TAU / 3.0));
		float d = min(seg(pi, A, B), min(seg(pi, B, C), seg(pi, C, A)));
		v += line(d, 0.01);
	}
	for (int k = 0; k < 6; k++) {
		float a = float(k) * PI / 3.0 + PI * 0.5;
		v += line(abs(length(pi - R * vec2(cos(a), sin(a))) - 0.07), 0.007);
	}
	v += line(abs(r - R), 0.008);
	// inner ring with ticks, and the seal in the middle
	v += line(abs(r - 0.42), 0.008);
	vec2 ps = rot(p, t * 0.8);
	float tick = abs(fract(atan(ps.y, ps.x) / TAU * 24.0) - 0.5);
	if (r > 0.36 && r < 0.42) v += smoothstep(0.08, 0.02, tick) * 0.7;
	v += line(abs(r - 0.16), 0.009);
	v += line(seg(ps, vec2(-0.16, 0.0), vec2(0.16, 0.0)), 0.006) * 0.8;
	v += line(seg(ps, vec2(0.0, -0.16), vec2(0.0, 0.16)), 0.006) * 0.8;
	if (detail > 0.5) {
		// a rune band turning against the hexagram, and an eight-point star
		v += line(abs(r - 0.52), 0.007) + line(abs(r - 0.6), 0.007);
		v += runes(p, r, 0.525, 0.595, 28.0, -t * 0.3, 7.0);
		for (int k = 0; k < 2; k++) {
			vec2 pq = rot(p, t * 0.6 + float(k) * PI * 0.25);
			vec2 d = abs(pq) - vec2(0.3);
			v += line(abs(max(d.x, d.y)), 0.008) * 0.8;
		}
	}
	if (detail > 1.5) {
		// the grand circles: a second rune band and a ring of small circles inside, twelve spokes, an outer ring of marks
		v += line(abs(r - 0.66), 0.006) + line(abs(r - 0.8), 0.006);
		v += runes(p, r, 0.805, 0.86, 44.0, t * 0.18, 31.0) * 0.9;
		v += runes(p, r, 0.665, 0.715, 36.0, t * 0.22, 59.0) * 0.8;
		float sp = abs(fract(atan(pi.y, pi.x) / TAU * 12.0) - 0.5);
		if (r > 0.17 && r < 0.36) v += smoothstep(0.03, 0.005, sp * r) * 0.55;
		vec2 po2 = rot(p, -t * 0.4);
		for (int k = 0; k < 12; k++) {
			float a2k = float(k) * TAU / 12.0;
			v += line(abs(length(po2 - 0.255 * vec2(cos(a2k), sin(a2k))) - 0.035), 0.005) * 0.7;
		}
	}
	// a faint disc of light behind it all
	v += smoothstep(1.0, 0.0, r) * 0.12;
	float a = clamp(v, 0.0, 1.6) * sweep * fade * (0.88 + 0.12 * sin(TIME * 8.0 + r * 5.0));      // the glow pulses
	ALBEDO = mix(col.rgb, vec3(1.0), clamp(v - 1.0, 0.0, 0.6)) * a;    // the brightest lines run white-hot
	ALPHA = clamp(smoothstep(1.0, 0.9, r) * shade * sweep * fade, 0.0, 1.0);      // premultiplied: the lines add light, the disc takes some away
}
