shader_type spatial;
// The menu's bubbles, the ones that can be popped: the meadow's soap-film look (meadow_bubble)
// on single spheres. Per bubble: `pop` (swells and clears as it bursts), `gold` (a warm film and a
// glowing core: worth more), `seed` (its colours), `fade` (in when born, out at the top).
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;
instance uniform float pop = 0.0;
instance uniform float gold = 0.0;
instance uniform float seed = 0.0;
instance uniform float fade = 1.0;
instance uniform float hot = 0.0;

void vertex() {
	float wobble = sin(TIME * 3.1 + VERTEX.y * 5.0 + seed * 20.0) * 0.025 + sin(TIME * 2.3 + VERTEX.x * 4.0) * 0.02;
	VERTEX += NORMAL * wobble;
	VERTEX *= 1.0 + pop * 0.55 + hot * 0.08;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	vec3 film = 0.5 + 0.5 * cos(6.2831 * (facing * 1.6 + seed + TIME * 0.04 + vec3(0.0, 0.33, 0.67)));
	film = mix(film, vec3(1.0, 0.8, 0.35), gold * 0.7);
	ALBEDO = mix(vec3(1.0), film, 0.8);
	float core = pow(facing, 8.0) * gold;
	EMISSION = film * rim * (0.3 + gold * 0.9 + hot * 0.6) + vec3(1.0, 0.82, 0.4) * core * 1.4;
	ROUGHNESS = 0.02;
	METALLIC = 0.0;
	SPECULAR = 1.0;
	ALPHA = clamp(0.05 + rim * 0.6 + core * 0.5 + hot * 0.1, 0.0, 1.0) * (1.0 - pop) * fade;
}
