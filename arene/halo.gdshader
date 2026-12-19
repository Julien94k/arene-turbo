shader_type spatial;
// Voile ambré qui monte des dalles pleines.
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;

uniform float delais[34];

void fragment() {
	float haut = 1.0 - UV.y;
	float lame = 0.55 + 0.45 * sin(UV.x * TAU * 3.0 + TIME * 1.7 + UV2.x);
	float force = delais[int(UV2.x + 0.5)] <= 0.0 ? 1.0 : 0.0;
	ALBEDO = vec3(1.0, 0.55, 0.22) * force * haut * haut * lame * 0.26;
}
