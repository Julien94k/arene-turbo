shader_type spatial;
// Cœur des dalles de turbo : disque, spirale ambrée et jauge de recharge.
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float delais[34];

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) discard;
	float a = atan(p.y, p.x) / TAU + 0.5;
	float delai = delais[int(UV2.x + 0.5)];
	float plein = mix(4.0, 10.0, UV2.y);
	float charge = 1.0 - delai / plein;
	float f = max(fwidth(r), 0.01);
	vec3 ambre = vec3(1.0, 0.60, 0.16);
	vec3 c = vec3(0.11, 0.13, 0.17);
	float anneau = 1.0 - smoothstep(0.035, 0.035 + f, abs(r - 0.86));
	if (delai <= 0.0) {
		float spire = 0.5 + 0.5 * cos(TAU * (a + 2.4 * r) - TIME * 2.2);
		c = mix(vec3(0.36, 0.22, 0.12), ambre, smoothstep(0.80, 0.15, r) * (0.35 + 0.65 * spire));
		c += vec3(1.0, 0.82, 0.50) * exp(-9.0 * r * r) * 0.40;
		c = mix(c, vec3(1.0, 0.80, 0.42), anneau);
		c *= 1.0 - 0.8 * smoothstep(0.91, 0.91 + f, r);
	} else {
		c += anneau * (a < charge ? ambre : vec3(0.22, 0.25, 0.30));
		c += ambre * (1.0 - smoothstep(0.0, 0.16, plein - delai));
	}
	ALBEDO = c;
}
