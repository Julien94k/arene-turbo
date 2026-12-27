shader_type spatial;
// Onde d'un saut : une sphère orange qui gonfle sous la voiture et déforme l'image derrière elle.
render_mode unshaded, depth_draw_never, shadows_disabled;

uniform sampler2D ecran : hint_screen_texture, filter_linear, repeat_disable;
uniform float age = 1.0; // secondes depuis le saut
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float s = clamp(length(n.xy), 0.0, 1.0); // 0 au centre, 1 au bord
	float onde = 1.0 - smoothstep(0.05, 0.15, age);
	// Déplacement nul au bord pour se raccorder au décor.
	vec2 sens = n.xy / max(s, 0.001);
	float rayon = length(MODEL_MATRIX[0].xyz);
	vec2 echelle = 0.5 * rayon / max(-VERTEX.z, 0.1) * vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]);
	float pli = sin(PI * s) * (0.75 + 0.25 * sin(s * 9.0 - age * 60.0));
	vec3 fond = textureLod(ecran, SCREEN_UV - sens * pli * 0.30 * onde * echelle, 0.0).rgb;

	// Voile saumon pendant deux images à peine, fondu doucement vers l'extérieur pour éviter un disque dur.
	float feu = 1.0 - smoothstep(0.042, 0.062, age);
	float chaud = 1.0 - smoothstep(0.010, 0.045, age);
	vec3 teinte = mix(vec3(0.78, 0.47, 0.27), vec3(0.88, 0.50, 0.29), chaud);
	float angle = atan(local.z, local.x);
	float stries = 0.86 + 0.14 * sin(angle * 9.0 + 3.0 * local.y + sin(s * 12.0));
	float bord_doux = pow(1.0 - smoothstep(0.22, 1.0, s), 1.35);
	float densite = feu * bord_doux * 0.82 * stries;
	ALBEDO = mix(fond, teinte, densite);
	ALPHA = max(onde * smoothstep(1.0, 0.88, s), densite);
}
