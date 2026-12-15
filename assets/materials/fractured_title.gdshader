shader_type canvas_item;
// The menu's "DREAM SCHOOL": the lettering (rendered white with a dark outline into a texture) cut
// into glass shards. The shards breathe apart a little on their own, part further under the mouse
// with light along the cracks, and fly out and settle back when the title is clicked. The letters
// take a slow pastel shimmer, pink to lilac to sky to mint, with a sheen passing across.
uniform float shatter : hint_range(0.0, 1.0) = 0.0;
uniform float hover : hint_range(0.0, 1.0) = 0.0;
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform vec2 cells = vec2(16.0, 3.0);
uniform vec3 tint_a : source_color = vec3(1.0, 0.72, 0.86);
uniform vec3 tint_b : source_color = vec3(0.74, 0.7, 1.0);
uniform vec3 tint_c : source_color = vec3(0.6, 0.88, 1.0);
uniform vec3 tint_d : source_color = vec3(0.7, 1.0, 0.86);

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Nearest shard centre (in cell space) and how far this point is from the shard's edge.
void voronoi(vec2 p, out vec2 centre, out float edge) {
	vec2 base = floor(p);
	float best = 8.0;
	float second = 8.0;
	centre = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 cell = base + vec2(float(x), float(y));
			vec2 at = cell + 0.15 + 0.7 * hash2(cell);
			float d = length(p - at);
			if (d < best) {
				second = best;
				best = d;
				centre = at;
			} else if (d < second) {
				second = d;
			}
		}
	}
	edge = second - best;
}

vec3 shimmer(float t) {
	t = fract(t);
	vec3 a = mix(tint_a, tint_b, smoothstep(0.0, 0.25, t));
	a = mix(a, tint_c, smoothstep(0.25, 0.5, t));
	a = mix(a, tint_d, smoothstep(0.5, 0.75, t));
	return mix(a, tint_a, smoothstep(0.75, 1.0, t));
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv * cells;
	vec2 centre;
	float edge;
	voronoi(p, centre, edge);
	vec2 h = hash2(centre * 1.7 + 3.1);
	float spin = (h.x - 0.5) * (shatter * 1.4 + hover * 0.05);
	vec2 drift = (h - 0.5) * (0.004 + hover * 0.012) * vec2(sin(TIME * 0.7 + h.x * 9.0), cos(TIME * 0.6 + h.y * 7.0));
	vec2 fly = (h - 0.5) * vec2(0.35, 1.2) * shatter;
	fly.y -= shatter * shatter * 0.4 * h.y;
	// Turn the shard about its own centre, then slide it; sample where this pixel came from.
	vec2 rel = p - centre;
	rel = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * rel;
	vec2 from = (centre + rel) / cells - drift - fly;
	vec4 src = texture(TEXTURE, from);
	if (from.x < 0.0 || from.x > 1.0 || from.y < 0.0 || from.y > 1.0) {
		src = vec4(0.0);
	}
	float fill = smoothstep(0.55, 0.9, max(src.r, max(src.g, src.b)));
	float t = from.x * 0.8 + from.y * 0.25 - TIME * 0.06 + h.x * 0.06;
	vec3 letters = shimmer(t);
	float sheen = smoothstep(0.06, 0.0, abs(fract(from.x * 0.6 - from.y * 0.35 - TIME * 0.11) - 0.5));
	letters += sheen * 0.45;
	// Each shard a touch lighter or darker, like facets of glass.
	letters *= 0.92 + 0.16 * h.y;
	vec3 colour = mix(src.rgb, letters, fill);
	float crack = (1.0 - smoothstep(0.0, 0.05, edge)) * (0.25 + hover * 0.9) * fill;
	colour += vec3(1.0, 0.97, 1.0) * crack;
	float alpha = src.a * (1.0 - shatter * (0.4 + 0.6 * h.x));
	// The first appearance: shards come in from the left, one by one.
	alpha *= smoothstep(h.y * 0.35, h.y * 0.35 + 0.3, reveal * 1.3 - uv.x * 0.3);
	COLOR = vec4(colour, alpha * COLOR.a);
}
