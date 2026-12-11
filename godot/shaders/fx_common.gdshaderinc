// Shared bits for the spell shaders: cheap value noise (2-3 octaves at most) and the billboard vertex step.
float fx_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float fx_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(fx_hash(i), fx_hash(i + vec2(1.0, 0.0)), f.x), mix(fx_hash(i + vec2(0.0, 1.0)), fx_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fx_fbm(vec2 p) {
	return fx_noise(p) * 0.55 + fx_noise(p * 2.07 + vec2(3.1, 1.7)) * 0.3 + fx_noise(p * 4.3 + vec2(7.7, 2.3)) * 0.15;
}

// a per-position random number (so each particle or quad looks different without any per-instance data)
float fx_pseed(vec3 pos) {
	return fract(sin(dot(pos, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

// a billboard model-view: faces the camera, stays upright about the world's up axis (flames rise, whatever way you look), or
// lines its up along `axis` (a world direction, when it is not zero)
mat4 fx_billboard(mat4 view, mat4 inv_view, mat4 model, float upright, vec3 axis) {
	vec3 pos = model[3].xyz;
	vec3 sc = vec3(length(model[0].xyz), length(model[1].xyz), length(model[2].xyz));
	vec3 cam = inv_view[3].xyz - pos;
	vec3 up = normalize(mix(inv_view[1].xyz, vec3(0.0, 1.0, 0.0), upright));
	if (dot(axis, axis) > 0.01) {                          // or stretched along a world axis (a fireball's tail)
		vec3 camn = normalize(cam);
		vec3 a = axis - camn * dot(axis, camn);
		if (dot(a, a) > 0.0001) {
			up = normalize(a);
		}
	}
	vec3 right = normalize(cross(up, cam));
	vec3 fwd = cross(right, up);
	return view * mat4(vec4(right * sc.x, 0.0), vec4(up * sc.y, 0.0), vec4(fwd * sc.z, 0.0), vec4(pos, 1.0));
}
