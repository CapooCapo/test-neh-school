shader_type canvas_item;
// A dry-brush stroke drawn across the rect, in the rect's own color: ragged top and bottom,
// frayed ends, streaks along the stroke. `seed` makes each stroke differ.
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float wobble(float x) {
	float i = floor(x);
	return mix(hash(vec2(i, seed)), hash(vec2(i + 1.0, seed)), smoothstep(0.0, 1.0, fract(x)));
}

void fragment() {
	vec2 uv = UV;
	float top = 0.06 + 0.08 * wobble(uv.x * 38.0) + 0.04 * wobble(uv.x * 140.0 + 7.0);
	float bottom = 0.94 - 0.08 * wobble(uv.x * 34.0 + 11.0) - 0.04 * wobble(uv.x * 125.0 + 3.0);
	float left = 0.012 + 0.025 * wobble(uv.y * 26.0 + 5.0);
	float right = 0.988 - 0.03 * wobble(uv.y * 22.0 + 1.0);
	float inside = step(top, uv.y) * step(uv.y, bottom) * step(left, uv.x) * step(uv.x, right);
	// Bristle streaks run along the stroke; grain breaks up the flat fill.
	float streak = 0.72 + 0.28 * wobble(uv.y * 55.0 + floor(uv.x * 4.0) * 3.1);
	float grain = 0.85 + 0.15 * hash(floor(uv * vec2(320.0, 48.0)) + seed);
	COLOR = vec4(COLOR.rgb * streak * grain, COLOR.a * inside);
}
