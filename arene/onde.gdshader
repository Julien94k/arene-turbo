shader_type spatial;
// Onde de choc d'une explosion de but ou d'une démolition : sphère lumineuse à bord Fresnel et volutes.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add;

uniform vec3 couleur = vec3(0.20, 0.60, 1.0);
uniform float progres = 1.0; // 0 au départ, 1 à la fin
varying vec3 local;

void vertex() {
	local = normalize(VERTEX);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float bord = pow(1.0 - abs(dot(n, VIEW)), 2.2);
	float onde = 0.5 + 0.5 * sin(local.y * 14.0 - progres * 18.0 + sin(local.x * 9.0 + local.z * 9.0) * 1.4);
	float eclair = exp(-progres * 9.5);
	float vie = (1.0 - smoothstep(0.18, 1.0, progres)) * smoothstep(0.0, 0.04, progres);
	vec3 vif = mix(couleur, vec3(1.0), 0.35 + 0.65 * eclair);
	float force = (bord * (0.75 + 0.45 * onde) + 0.20 * eclair) * vie;
	ALBEDO = vif * force * 1.35;
}
