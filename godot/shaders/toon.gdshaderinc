// Cel shading: one hard light/shadow edge, shadows painted in a cool violet instead of darkened, a thin rim light and an optional
// two-tone painted pattern (grass patches, worn stone) in world space.

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_tex = false;            // VRoid characters: their own colour texture
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 shadow_tint = vec3(0.50, 0.47, 0.74);
uniform float rim = 0.45;
uniform float spec = 0.0;
uniform float spec_size = 0.985;          // lower: broader glossy highlights (hair)
uniform float pattern = 0.0;
uniform float pattern_scale = 0.12;
uniform vec4 pattern_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission = 0.0;
uniform float ripple = 0.0;            // rings spreading from the origin (the fountain), from the original game
uniform bool use_vcol = false;
uniform vec3 vcol_tint = vec3(1.0);            // vertex colours: the skin (vertex alpha 1) is multiplied by this, so one mesh gives goblins of several shades
uniform float soft_shade = 0.0;          // skin: a soft fall-off into the shadow colour toward the edges, for roundness          // merged scenery carries its colour in the vertices

// characters: an anime face painted on the head, and up to two flat panels in object space (a shirt under an open jacket, a back patch)
uniform bool face = false;
uniform float face_scale = 1.35;
uniform float face_drop = 0.14;           // moves the features down the head (radians of latitude)
uniform vec4 iris_color : source_color = vec4(0.45, 0.25, 0.12, 1.0);
uniform vec4 brow_color : source_color = vec4(0.23, 0.16, 0.14, 1.0);
uniform vec4 panel1_rect = vec4(0.0);      // x min, x max, y min, y max
uniform float panel1_side = 0.0;           // -1: on the front (-z), +1: on the back
uniform vec4 panel1_color : source_color = vec4(1.0);
uniform vec4 panel2_rect = vec4(0.0);
uniform float panel2_side = 0.0;
uniform vec4 panel2_color : source_color = vec4(1.0);

uniform float pattern_soft = 0.0;         // > 0: soft painted edges on the pattern instead of hard blotches
uniform bool use_tri = false;              // a texture mapped in world space (cobbles, stone blocks) on any shape
uniform sampler2D tri_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float tri_scale = 0.5;
uniform bool use_splat = false;            // the ground: roads, cobbles and ploughed soil painted from a texture over the world, plus a soft light/dark patchwork
uniform sampler2D splat : filter_linear, repeat_disable;         // r dirt road, g cobbles, b ploughed field; 0.5 is the edge
uniform sampler2D cobble_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 splat_rect = vec3(-240.0, -240.0, 480.0);           // x0, z0, size
uniform vec4 dirt_color : source_color = vec4(0.79, 0.66, 0.45, 1.0);
uniform vec4 soil_color : source_color = vec4(0.45, 0.31, 0.2, 1.0);
uniform float tex_gain = 1.8;              // with tex_gray: how bright the texture's grey makes the colour (armour: 1, so its flat colours show as picked)
uniform vec3 mail_col = vec3(0.0);           // chain mail: where the vertex colour is this, thin dark rows of rings are drawn (they fade out with distance)
uniform float mail_amt = 0.0;
uniform float mail_size = 0.0095;          // ring (or scale) size in metres
uniform float mail_scale = 0.0;            // 1: overlapping scales instead of rings
uniform float tex_gray = 0.0;              // 1: the texture gives only light and dark, the colour comes from albedo (pink blossom)

varying vec3 wpos;
varying vec3 opos;
varying vec3 wnrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p), u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
#ifdef CLOAK
	VERTEX = cloak_move(VERTEX);
#endif
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	opos = VERTEX;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 c = use_vcol ? COLOR.rgb * mix(vec3(1.0), vcol_tint, COLOR.a) : albedo.rgb;
	vec4 tx = use_tex ? texture(albedo_tex, UV) : vec4(1.0);
	c *= mix(tx.rgb, vec3(dot(tx.rgb, vec3(0.333)) * tex_gain), tex_gray);
#ifdef CUTOUT
	ALPHA = tx.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#endif
#ifdef BLEND
	ALPHA = tx.a * albedo.a;
#endif
	float mail_px = mail_amt > 0.0 ? max(fwidth(UV2.x), fwidth(UV2.y)) : 0.0;      // (derivatives outside the branch, which differs per pixel)
	if (mail_amt > 0.0 && length(COLOR.rgb - mail_col) < 0.02) {
		// mail from the rest-pose map UV2 (metres): rings in rows, each row shifted half a ring, as thin dark arcs; plain colour far away
		float fade = 1.0 - smoothstep(1.6, 4.0, length(VERTEX));
		float d = mail_size;
		fade *= 1.0 - smoothstep(0.22, 0.5, mail_px / d);       // the rings go plain before they are a pixel or two wide, so they cannot shimmer
		if (fade > 0.0) {
			float pitch = d * (mail_scale > 0.5 ? 0.62 : 0.56);
			float py = UV2.y / pitch;
			float row = floor(py);
			float edge = 0.0;
			float shade = 0.0;
			float cover = 0.0;
			for (int k = 0; k < 3; k++) {
				float rr = row + float(k) - 1.0;
				float off = 0.5 * mod(rr, 2.0);
				float px = UV2.x / d - off;
				float cx = (floor(px) + 0.5 + off) * d;
				float cy = (rr + 0.5) * pitch;
				vec2 q = vec2(UV2.x - cx, UV2.y - cy);
				float len = length(q);
				if (mail_scale > 0.5) {
					// scales: a disc each, lower rows lie over the upper ones; the first (lowest) disc that covers the point wins
					if (cover < 0.5 && len < d * 0.54 && q.y < d * 0.30) {
						cover = 1.0;
						edge = smoothstep(d * 0.40, d * 0.52, len) * (q.y < 0.0 ? 1.0 : 0.35);
						shade = smoothstep(-d * 0.1, d * 0.3, q.y) * 0.6;
					}
				} else {
					edge = max(edge, 1.0 - smoothstep(d * 0.035, d * 0.085, abs(len - d * 0.42)));
				}
			}
			float dark = (mail_scale > 0.5 ? edge * 0.9 + shade * 0.3 : edge) * mail_amt * fade;
			c *= 1.0 - dark;
		}
	}
	if (use_splat) {
		vec3 sp = texture(splat, (wpos.xz - splat_rect.xy) / splat_rect.z).rgb;
		float pn = vnoise(wpos.xz * 0.16) * 0.55 + vnoise(wpos.xz * 0.9) * 0.3 + vnoise(wpos.xz * 3.1) * 0.15;
		c *= 0.86 + 0.28 * pn;
		float rut = 0.93 + 0.07 * sin(wpos.x * 2.3 + wpos.z * 1.7) * sin(wpos.z * 0.9 - wpos.x * 1.9);
		c = mix(c, dirt_color.rgb * (0.88 + 0.24 * pn) * rut, smoothstep(0.43, 0.57, sp.r));
		vec3 cob = texture(cobble_tex, wpos.xz * 0.4).rgb * vec3(1.0, 0.95, 0.84);
		c = mix(c, cob, smoothstep(0.43, 0.57, sp.g));
		c = mix(c, soil_color.rgb * (0.85 + 0.3 * pn), smoothstep(0.43, 0.57, sp.b));
	}
	if (pattern > 0.0) {
		vec2 q = wpos.xz + wpos.y * 0.5;
		float n = vnoise(q * pattern_scale) * 0.65 + vnoise(q * pattern_scale * 3.7) * 0.35;
		c = mix(c, pattern_color.rgb, smoothstep(0.57 - pattern_soft, 0.57 + pattern_soft, n) * pattern);
	}
	if (use_tri) {
		vec3 an = abs(normalize(wnrm));
		vec2 tp = an.y > 0.6 ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
		c *= texture(tri_tex, tp * tri_scale).rgb;
	}
	if (panel1_side != 0.0 && opos.x > panel1_rect.x && opos.x < panel1_rect.y && opos.y > panel1_rect.z && opos.y < panel1_rect.w && opos.z * panel1_side > 0.0) c = panel1_color.rgb;
	if (panel2_side != 0.0 && opos.x > panel2_rect.x && opos.x < panel2_rect.y && opos.y > panel2_rect.z && opos.y < panel2_rect.w && opos.z * panel2_side > 0.0) c = panel2_color.rgb;
	if (face) {
		vec3 d = normalize(opos);
		if (d.z < 0.45) {
			float u = atan(d.x, -d.z);
			float v = asin(clamp(d.y, -1.0, 1.0));
			u /= face_scale;                                   // the features spread over more of the head
			v = (v + 0.1 + face_drop) / face_scale - 0.1;
			for (int i = 0; i < 2; i++) {
				float sd = i == 0 ? -1.0 : 1.0;
				float x = (u - sd * 0.36) / 0.19;              // across the eye, -1..1
				float y = (v + 0.03 - x * sd * 0.015) / 0.092;   // up the eye, outer corner a touch higher
				float lid = 1.0 - x * x;                        // almond: pointed at both corners
				if (abs(x) < 1.0 && y < lid * 0.85 && y > -lid * 0.75) {
					c = vec3(0.95, 0.94, 0.93);
					vec2 ir = vec2((u - sd * 0.35) / 0.085, (v + 0.045) / 0.1);
					if (length(ir) < 1.0) {
						c = mix(iris_color.rgb * 1.1, iris_color.rgb * 0.35, smoothstep(-0.6, 0.5, ir.y));
						if (length(ir) < 0.45) c = iris_color.rgb * 0.15;
						if (length(vec2((u - sd * 0.35 + 0.025) / 0.018, (v - 0.0) / 0.02)) < 1.0) c = vec3(0.95);
					}
				}
				if (abs(x) < 1.08 && y > lid * 0.55 && y < lid * 0.85 + 0.55) c = vec3(0.09, 0.06, 0.07);    // heavy upper lid
				if (abs(x) < 0.8 && abs(y + lid * 0.75 + 0.12) < 0.1) c = mix(c, vec3(0.45, 0.3, 0.3), 0.6);   // thin lower lid
				float bx = (u - sd * 0.37) / 0.15;              // brows: straight, low, angled down toward the nose
				float bv = 0.1 + bx * sd * 0.045;
				if (abs(bx) < 1.0 && abs(v - bv) < 0.02 - (bx * sd + 1.0) * 0.004) c = brow_color.rgb;
			}
			if (abs(u) < 0.075 && abs(v + 0.37 + u * u * 1.2) < 0.008) c = vec3(0.45, 0.24, 0.22);                    // a flat, set mouth
		}
	}
	if (ripple > 0.0) c += ripple * sin(length(wpos.xz) * 6.0 - TIME * 4.0);
	if (soft_shade > 0.0) c = mix(c, c * shadow_tint * 1.1, soft_shade * smoothstep(0.3, 0.95, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0)));
	ALBEDO = c;
	EMISSION = c * emission;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.0, 0.04, ndl) * smoothstep(0.3, 0.5, ATTENUATION);
	vec3 lc = LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += lc * mix(shadow_tint, vec3(1.0), lit);
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	DIFFUSE_LIGHT += lc * smoothstep(0.66, 0.7, fres) * rim * (0.35 + 0.65 * lit);
	vec3 h = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += lc * step(spec_size, dot(NORMAL, h)) * spec * lit;
}
