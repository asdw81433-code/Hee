shader_type spatial;
// One material for (almost) all static city geometry. Vertex color = base color,
// UV.x = surface type, UV.y = per-object random (window lights, variation).
// Patterns are procedural in world space, so there are no texture fetches (mobile friendly).
//
// Surface types:
//  0 paint/plain  1 brick  2 wood siding  3 sidewalk tiles  4 asphalt  5 grass
//  6 window glass 7 roof shingles 8 emissive sign  9 road paint  10 concrete
//  11 dirt/sand   12 metal  13 water  14 foliage

render_mode diffuse_lambert_wrap, specular_schlick_ggx;

global uniform float night_factor;
global uniform float wetness;

varying vec3 world_pos;
varying vec3 world_nrm;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// 2D coordinates on the dominant plane of the surface.
vec2 plane_uv(vec3 p, vec3 n) {
	vec3 an = abs(n);
	if (an.y > an.x && an.y > an.z) return p.xz;
	if (an.x > an.z) return p.zy;
	return p.xy;
}

void fragment() {
	int kind = int(UV.x + 0.5);
	float rnd = UV.y;
	// Vertex colours are authored in sRGB.
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	vec3 col = base;
	float rough = 0.85;
	float metal = 0.0;
	vec3 emit = vec3(0.0);
	vec2 uv = plane_uv(world_pos, world_nrm);
	float n1 = vnoise(world_pos.xz * 0.35 + world_pos.y * 0.2);
	float n2 = vnoise(uv * 4.0);
	bool top = world_nrm.y > 0.6;
	// Pattern fade: 0 close up, 1 far away (prevents moire / shimmering "eye-burn" patterns)
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float fade = smoothstep(18.0, 70.0, dist);

	if (kind == 1) { // brick (anti-aliased, fades out where bricks get smaller than a few pixels)
		vec2 b = uv * vec2(4.0, 13.3);
		b.x += step(1.0, mod(b.y, 2.0)) * 0.5;
		vec2 f = fract(b);
		vec2 w = fwidth(b) * 1.5;
		float mortar = max(1.0 - smoothstep(0.06 - w.x, 0.06 + w.x, f.x), 1.0 - smoothstep(0.1 - w.y, 0.1 + w.y, f.y));
		float var = hash12(floor(b)) * 0.12 - 0.06;
		vec3 brick = mix(base * (1.0 + var), mix(base, vec3(0.72, 0.7, 0.66), 0.35), mortar * 0.75);
		col = mix(brick, mix(base, vec3(0.72, 0.7, 0.66), 0.1), fade);
	} else if (kind == 2) { // wood siding
		float plank = fract(uv.y * 5.0);
		float wp = fwidth(uv.y * 5.0) * 1.5;
		col = base * (0.94 + 0.06 * smoothstep(0.0, 0.15, plank)) * (0.96 + 0.06 * n2);
		col *= 1.0 - 0.14 * (1.0 - smoothstep(0.0, 0.07 + wp, plank)) * (1.0 - fade);
		rough = 0.8;
	} else if (kind == 3) { // sidewalk tiles
		vec2 f = fract(uv * 0.7);
		vec2 w2 = fwidth(uv * 0.7) * 1.5;
		float joint = max(1.0 - smoothstep(0.03 - w2.x, 0.03 + w2.x, f.x), 1.0 - smoothstep(0.03 - w2.y, 0.03 + w2.y, f.y));
		col = base * (0.95 + 0.07 * n2) * (1.0 - 0.12 * joint * (1.0 - fade));
		rough = mix(0.9, 0.35, wetness);
		col *= 1.0 - 0.25 * wetness;
	} else if (kind == 4) { // asphalt
		float speck = step(0.86, hash12(floor(world_pos.xz * 22.0))) * (1.0 - fade);
		col = base * (0.9 + 0.14 * n1) + speck * 0.025;
		rough = mix(0.92, 0.18, wetness);
		col *= 1.0 - 0.35 * wetness;
	} else if (kind == 5) { // grass
		float n3 = vnoise(world_pos.xz * 1.7);
		col = base * (0.84 + 0.24 * n1) * (0.94 + 0.12 * n3);
		rough = 0.95;
	} else if (kind == 6) { // window glass: real panes with frames, warm rooms at night
		vec2 wc = vec2(uv.x * 0.62, uv.y * 0.33);
		vec2 cell = floor(wc);
		vec2 f = fract(wc);
		vec2 ww = fwidth(wc) * 1.5;
		float pane = smoothstep(0.05 - ww.x, 0.05 + ww.x, f.x) * smoothstep(0.95 + ww.x, 0.95 - ww.x, f.x)
			* smoothstep(0.1 - ww.y, 0.1 + ww.y, f.y) * smoothstep(0.92 + ww.y, 0.92 - ww.y, f.y);
		pane = mix(pane, 0.82, fade);
		float hr = hash12(cell + vec2(rnd * 31.7, rnd * 17.3));
		float lit = step(0.58, hr);
		float room = 0.45 + 0.55 * hash12(cell * 1.7 + 4.3);
		vec3 glass = mix(base * 0.45, vec3(0.32, 0.4, 0.5), 0.35) * (0.85 + 0.3 * f.y);
		col = mix(base * 0.35, glass, pane);
		rough = mix(0.6, 0.1, pane);
		metal = 0.3 * pane;
		vec3 warm = mix(vec3(1.0, 0.78, 0.45), vec3(0.75, 0.85, 1.0), step(0.85, hash12(cell + 9.1)));
		float e_near = lit * room * pane;
		float e_far = 0.42 * 0.7;
		emit = warm * mix(e_near, e_far, fade) * night_factor * 0.85;
	} else if (kind == 7) { // roof shingles
		vec2 r = uv * vec2(3.0, 6.0);
		r.x += step(1.0, mod(r.y, 2.0)) * 0.5;
		vec2 f = fract(r);
		float wr = fwidth(r.y) * 1.5;
		col = base * (0.93 + 0.1 * hash12(floor(r)) * (1.0 - fade)) * (1.0 - 0.15 * (1.0 - smoothstep(0.12 - wr, 0.12 + wr, f.y)) * (1.0 - fade));
		rough = 0.9;
	} else if (kind == 8) { // emissive sign
		emit = base * (0.6 + 1.6 * night_factor);
		col = base;
		rough = 0.4;
	} else if (kind == 9) { // road paint
		col = base * (0.85 + 0.15 * n2);
		rough = mix(0.7, 0.3, wetness);
		emit = base * 0.06 * night_factor;
	} else if (kind == 10) { // concrete
		col = base * (0.9 + 0.16 * n1) * (0.95 + 0.08 * n2);
		rough = 0.9;
	} else if (kind == 11) { // dirt / sand
		col = base * (0.85 + 0.25 * n1);
		rough = 1.0;
	} else if (kind == 12) { // metal
		col = base;
		rough = 0.45;
		metal = 0.6;
	} else if (kind == 13) { // water: rolling wave normals, fresnel sky tint, sun glints
		vec2 q = world_pos.xz;
		vec2 m1 = vec2(TIME * 0.11, TIME * 0.07);
		vec2 m2 = vec2(-TIME * 0.19, TIME * 0.13);
		float e = 0.4;
		float h0 = vnoise(q * 0.16 + m1) + 0.5 * vnoise(q * 0.52 + m2);
		float hx = vnoise((q + vec2(e, 0.0)) * 0.16 + m1) + 0.5 * vnoise((q + vec2(e, 0.0)) * 0.52 + m2);
		float hz = vnoise((q + vec2(0.0, e)) * 0.16 + m1) + 0.5 * vnoise((q + vec2(0.0, e)) * 0.52 + m2);
		float amp = mix(0.75, 0.12, smoothstep(30.0, 320.0, dist));
		vec3 wn = normalize(vec3(-(hx - h0) / e * amp, 1.0, -(hz - h0) / e * amp));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		float fres = pow(1.0 - clamp(dot(normalize(CAMERA_POSITION_WORLD - world_pos), wn), 0.0, 1.0), 3.0);
		vec3 sky = mix(vec3(0.5, 0.64, 0.76), vec3(0.03, 0.05, 0.09), night_factor);
		col = mix(base * (0.82 + 0.25 * h0), sky, fres * 0.65);
		rough = 0.05;
		metal = 0.1;
	} else if (kind == 14) { // foliage
		col = base * (0.8 + 0.3 * n2);
		rough = 0.95;
	} else {
		col = base * (0.96 + 0.08 * n2);
	}
	// Ground dirt near the bottom of walls.
	if (!top && kind != 6 && kind != 8) {
		col *= 0.88 + 0.12 * smoothstep(0.0, 0.6, world_pos.y - floor(world_pos.y / 100.0) * 100.0);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = emit;
}
