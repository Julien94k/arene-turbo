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
	float onde = 1.0 - smoothstep(0.05, 0.19, age);
	// Déplacement nul au bord pour se raccorder au décor.
	vec2 sens = n.xy / max(s, 0.001);
	float rayon = length(MODEL_MATRIX[0].xyz);
	vec2 echelle = 0.5 * rayon / max(-VERTEX.z, 0.1) * vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]);
	float pli = sin(PI * s) * (0.75 + 0.25 * sin(s * 9.0 - age * 60.0));
	vec3 fond = textureLod(ecran, SCREEN_UV - sens * pli * 0.46 * onde * echelle, 0.0).rgb;

	// Cœur jaune pendant deux centièmes de seconde, puis voile rouge orangé qui se vide.
	float feu = 1.0 - smoothstep(0.045, 0.105, age);
	float chaud = 1.0 - smoothstep(0.012, 0.055, age);
	float coeur = 1.0 - smoothstep(0.15, 0.95, length(n.xy + vec2(-0.15, 0.25)));
	vec3 teinte = mix(vec3(0.80, 0.36, 0.24), vec3(0.98, 0.56, 0.32), chaud);
	teinte = mix(teinte, vec3(1.0, 0.80, 0.50), coeur * chaud);
	float bord = 1.0 - smoothstep(0.80, 1.0, s);
	float densite = feu * bord * mix(0.70, 0.90, chaud);
	// Arcs clairs qui courent sur la sphère.
	float arc = smoothstep(0.035, 0.0, abs(s - 0.80 - 0.05 * sin(atan(local.y, local.x) * 3.0)));
	arc *= smoothstep(0.2, 0.9, sin(atan(n.y, n.x) * 2.0 + 1.1));
	ALBEDO = mix(fond, teinte, densite) + vec3(1.0, 0.86, 0.70) * arc * feu * 0.55;
	ALPHA = max(onde * smoothstep(1.0, 0.94, s), densite);
}
