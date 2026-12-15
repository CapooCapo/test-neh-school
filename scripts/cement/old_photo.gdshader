shader_type canvas_item;
// An old print: sepia, faded, darker at the edges, film grain and a few vertical scratches.
uniform float seed = 3.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 sepia = vec3(l * 1.07 + 0.06, l * 0.88 + 0.04, l * 0.66 + 0.02);
	sepia = mix(sepia, vec3(0.78, 0.68, 0.52), 0.18);
	float vignette = smoothstep(0.95, 0.35, distance(UV, vec2(0.5)));
	sepia *= mix(0.55, 1.0, vignette);
	sepia += (hash(UV * vec2(640.0, 360.0) + seed) - 0.5) * 0.06;
	float scratch = step(0.997, hash(vec2(floor(UV.x * 420.0), seed))) * step(hash(vec2(seed, floor(UV.y * 6.0))), 0.6);
	sepia = mix(sepia, vec3(0.93, 0.86, 0.72), scratch * 0.5);
	COLOR = vec4(sepia, 1.0);
}
