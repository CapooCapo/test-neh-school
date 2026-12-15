shader_type canvas_item;
// An old monitor seen up close: curved glass, scanlines, a phosphor mask, a soft edge,
// and the bright line it collapses into when it is switched on or off.
// crt = 0 gives a clean flat panel; power runs 0 (off) to 1 (fully on).

uniform float power : hint_range(0.0, 1.0) = 1.0;
uniform float crt : hint_range(0.0, 1.0) = 1.0;
uniform float curve : hint_range(0.0, 0.2) = 0.045;
uniform float lines = 360.0;
uniform float split : hint_range(0.0, 0.004) = 0.0009;

vec2 bend(vec2 uv) {
	vec2 c = uv * 2.0 - 1.0;
	c *= 1.0 + curve * crt * dot(c, c);
	return c * 0.5 + 0.5;
}

void fragment() {
	vec2 uv = bend(UV);
	// Switching on: a dot widens to a line across the glass, then the line opens to the full picture.
	float wide = clamp(power / 0.3, 0.0, 1.0);
	float tall = clamp((power - 0.3) / 0.7, 0.006, 1.0);
	vec2 p = uv - 0.5;
	bool lit = abs(p.x) <= 0.5 * wide && abs(p.y) <= 0.5 * tall && power > 0.001;
	vec2 image = 0.5 + vec2(p.x / max(wide, 0.001), p.y / tall);
	vec3 colour = vec3(0.0);
	if (lit && uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
		// Each colour gun lands a hair apart, as on a tired tube.
		vec2 shift = vec2(split * crt, 0.0);
		colour = vec3(texture(TEXTURE, image + shift).r, texture(TEXTURE, image).g, texture(TEXTURE, image - shift).b);
		// The squeezed picture glows white while it is still a thin line.
		colour = mix(colour, vec3(0.92, 0.96, 1.0), (1.0 - tall) * 0.9);
		float scan = 0.5 + 0.5 * sin(image.y * lines * 3.14159265);
		colour *= mix(1.0, 0.76 + 0.24 * scan, crt * 0.7);
		int column = int(mod(FRAGCOORD.x, 3.0));
		vec3 mask = column == 0 ? vec3(1.0, 0.8, 0.8) : (column == 1 ? vec3(0.8, 1.0, 0.8) : vec3(0.8, 0.8, 1.0));
		colour *= mix(vec3(1.0), mask, crt * 0.45);
		colour *= 1.0 + 0.22 * crt;
		float edge = 16.0 * uv.x * uv.y * (1.0 - uv.x) * (1.0 - uv.y);
		colour *= mix(1.0, pow(clamp(edge, 0.0, 1.0), 0.2), crt);
		colour *= 1.0 - 0.012 * crt * sin(TIME * 120.0);
	}
	COLOR = vec4(colour, 1.0);
}
