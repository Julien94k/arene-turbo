shader_type spatial;
// Lueur basse qui tremble au-dessus des plateaux allumés. UV : longueur en mètres et hauteur (0 à 1).
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;

uniform float pleins[34];
uniform float temps;

void fragment() {
	float haut = 1.0 - UV.y;
	float n = UV2.x * 3.7;
	float lame = 0.55 + 0.24 * sin(UV.x * 19.0 + temps * 5.1 + n) + 0.14 * sin(UV.x * 47.0 - temps * 8.3 + 2.0 * n) + 0.05 * sin(UV.x * 151.0 + temps * 3.0);
	float force = pleins[int(UV2.x + 0.5)] * UV2.y;
	ALBEDO = vec3(0.92, 0.50, 0.16) * force * pow(haut, 2.6 - 1.6 * lame) * (0.12 + 0.42 * lame);
}
