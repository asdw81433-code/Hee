shader_type spatial;
// Characters: vertex-coloured skinned mesh (same look as before: lambert wrap, soft
// rim) plus printed / woven clothing patterns. The mesh is untouched: a piece of
// clothing is recognised by its exact vertex colour (top / jacket / pants colours are
// passed as uniforms), and the pattern is drawn in model space.
//
// Patterns: 0 plain  1 stripes  2 vertical stripes  3 pinstripes  4 plaid  5 polka dots
//  6 gingham  7 camo  8 fade  9 diagonal  10 colour block  11 side bands  12 floral
//  13 denim  14 houndstooth  15 zigzag  16 tie-dye  17 leopard  18 chest logo  19 jersey number

render_mode diffuse_lambert_wrap, specular_schlick_ggx;

uniform vec3 top_col = vec3(-1.0);
uniform vec3 top_col2 = vec3(1.0);
uniform int top_pat = 0;
uniform vec3 jacket_col = vec3(-1.0);
uniform vec3 jacket_col2 = vec3(1.0);
uniform int jacket_pat = 0;
uniform vec3 pants_col = vec3(-1.0);
uniform vec3 pants_col2 = vec3(1.0);
uniform int pants_pat = 0;
uniform float pat_scale = 1.0;

varying vec3 mpos;

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

// anti-aliased band: 1 inside [0, w) of each period-1 cell
float band(float x, float w) {
	float f = fract(x);
	float aa = fwidth(x) * 1.2 + 0.001;
	return smoothstep(0.0, aa, f) * (1.0 - smoothstep(w - aa, w, f));
}

void vertex() {
	mpos = VERTEX;
}

// mix factor (0 = base colour, 1 = second colour) for pattern p at model position q
float pattern(int p, vec3 q) {
	float s = pat_scale;
	vec2 front = vec2(q.x, q.y);
	float around = atan(q.x, q.z) * 0.32;   // wraps around the body
	if (p == 1) return band(q.y * 9.0 * s, 0.5);
	if (p == 2) return band(around * 10.0 * s, 0.5);
	if (p == 3) return band(around * 22.0 * s, 0.12);
	if (p == 4) return clamp(band(q.y * 6.0 * s, 0.3) * 0.6 + band(around * 6.0 * s, 0.3) * 0.6 + band(q.y * 24.0 * s, 0.1) * 0.25, 0.0, 1.0);
	if (p == 5) {
		vec2 g = vec2(around * 14.0, q.y * 14.0) * s;
		vec2 c = fract(g) - 0.5;
		float r = length(c);
		return 1.0 - smoothstep(0.22, 0.22 + fwidth(g.x) * 1.5 + 0.01, r);
	}
	if (p == 6) return band(q.y * 10.0 * s, 0.5) * 0.5 + band(around * 10.0 * s, 0.5) * 0.5;
	if (p == 7) {
		float n = vn(vec2(around, q.y) * 7.0 * s) + 0.5 * vn(vec2(around, q.y) * 15.0 * s);
		return n > 0.95 ? 1.0 : (n > 0.7 ? 0.5 : 0.0);
	}
	if (p == 8) return clamp((1.45 - q.y) * 1.6, 0.0, 1.0);
	if (p == 9) return band((q.y + around) * 7.0 * s, 0.45);
	if (p == 10) return step(0.0, q.x);
	if (p == 11) return 1.0 - smoothstep(0.035, 0.05, abs(abs(q.x) - 0.2 * (q.y < 1.0 ? 0.55 : 1.0)));
	if (p == 12) {
		float n = vn(vec2(around, q.y) * 11.0 * s);
		return smoothstep(0.62, 0.7, n);
	}
	if (p == 13) return vn(vec2(around * 90.0, q.y * 120.0)) * 0.35 + band((q.y + around) * 60.0, 0.5) * 0.15;
	if (p == 14) {
		vec2 g = vec2(around, q.y) * 16.0 * s;
		vec2 c = fract(g);
		return step(c.x + c.y, 1.0) * step(0.5, fract(g.x * 0.5)) + step(1.0, c.x + c.y) * (1.0 - step(0.5, fract(g.x * 0.5)));
	}
	if (p == 15) return band(q.y * 8.0 * s + abs(fract(around * 8.0 * s) - 0.5), 0.45);
	if (p == 16) {
		float r = length(vec2(q.x, q.y - 1.25));
		return 0.5 + 0.5 * sin(r * 40.0 * s + vn(vec2(around, q.y) * 6.0) * 6.0);
	}
	if (p == 17) {
		float n = vn(vec2(around, q.y) * 18.0 * s);
		return smoothstep(0.66, 0.7, n) - smoothstep(0.76, 0.8, n) * 0.6;
	}
	if (p == 18) {
		float front_side = step(0.0, -q.z);
		return front_side * (1.0 - smoothstep(0.045, 0.05, length(vec2(q.x - 0.07, q.y - 1.3))));
	}
	if (p == 19) {
		float back = step(0.0, q.z);
		vec2 d = abs(vec2(q.x, q.y - 1.2));
		float digit = step(d.x, 0.07) * step(d.y, 0.1) * (1.0 - step(d.x, 0.035) * step(d.y, 0.065));
		return back * digit + band(q.y * 3.0, 0.08) * 0.6;
	}
	return 0.0;
}

void fragment() {
	vec3 c = COLOR.rgb;
	float k = 0.0;
	vec3 second = c;
	if (top_pat > 0 && distance(c, top_col) < 0.011) { k = pattern(top_pat, mpos); second = top_col2; }
	else if (jacket_pat > 0 && distance(c, jacket_col) < 0.011) { k = pattern(jacket_pat, mpos); second = jacket_col2; }
	else if (pants_pat > 0 && distance(c, pants_col) < 0.011) { k = pattern(pants_pat, mpos); second = pants_col2; }
	c = mix(c, second, clamp(k, 0.0, 1.0));
	ALBEDO = pow(c, vec3(2.2));
	ROUGHNESS = 0.78;
	SPECULAR = 0.35;
	RIM = 0.18;
	RIM_TINT = 0.6;
}
