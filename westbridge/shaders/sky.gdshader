shader_type sky;
// Westbridge sky: gradient + haze, sun disc with glow, moving clouds (fbm), moon
// and stars at night. The sun/moon is the scene's DirectionalLight (LIGHT0).
render_mode use_half_res_pass;

uniform vec3 top_color : source_color = vec3(0.3, 0.52, 0.85);
uniform vec3 horizon_color : source_color = vec3(0.75, 0.82, 0.9);
uniform vec3 ground_color : source_color = vec3(0.35, 0.37, 0.4);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.3;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float dusk : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 5; k++) {
		v += noise(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon_color, top_color, pow(clamp(h, 0.0, 1.0), 0.42));
	if (h < 0.0) {
		col = mix(horizon_color * 0.92, ground_color, clamp(-h * 5.0, 0.0, 1.0));
	}
	// warm band near the horizon at dusk / dawn
	col += vec3(1.0, 0.45, 0.2) * dusk * pow(1.0 - abs(h), 8.0) * 0.45;
	vec3 sd = LIGHT0_DIRECTION;
	float sdot = dot(d, sd);
	if (LIGHT0_ENABLED) {
		if (night < 0.5) {
			float disc = smoothstep(0.99955, 0.99975, sdot);
			float glow = pow(max(sdot, 0.0), 80.0) * 0.6 + pow(max(sdot, 0.0), 8.0) * 0.16;
			col += LIGHT0_COLOR * (disc * 14.0 + glow) * (1.0 - cloud_cover * 0.75);
		} else {
			float moon = smoothstep(0.99965, 0.99985, sdot);
			col += vec3(0.85, 0.88, 0.95) * moon * 2.5 + vec3(0.25, 0.3, 0.45) * pow(max(sdot, 0.0), 60.0) * 0.3;
		}
	}
	// stars
	if (night > 0.02 && h > 0.0) {
		vec2 sc = vec2(atan(d.x, d.z), asin(clamp(d.y, -1.0, 1.0))) * 160.0;
		float st = step(0.9965, hash(floor(sc)));
		float tw = 0.6 + 0.4 * sin(TIME * 2.0 + hash(floor(sc) + 3.1) * 40.0);
		col += vec3(st * tw) * night * (1.0 - cloud_cover) * smoothstep(0.0, 0.25, h);
	}
	// clouds on a dome, drifting
	if (h > 0.0 && !AT_CUBEMAP_PASS) {
		vec2 cuv = d.xz / (h + 0.15) * 1.3 + vec2(TIME * 0.006, TIME * 0.002);
		float c = fbm(cuv);
		float cov = mix(0.62, 0.28, cloud_cover);
		float m = smoothstep(cov, cov + 0.25, c) * smoothstep(0.0, 0.18, h);
		float lit = clamp(dot(normalize(vec3(sd.x, 0.4, sd.z)), normalize(vec3(d.x, 0.4, d.z))) * 0.5 + 0.5, 0.0, 1.0);
		vec3 ccol = mix(vec3(0.62, 0.65, 0.7), vec3(1.0, 0.98, 0.95), lit * (1.0 - cloud_cover * 0.6));
		ccol = mix(ccol, vec3(1.0, 0.6, 0.4), dusk * 0.5 * lit);
		ccol *= mix(1.0, 0.12, night);
		col = mix(col, ccol, m * 0.92);
	}
	COLOR = col;
}
