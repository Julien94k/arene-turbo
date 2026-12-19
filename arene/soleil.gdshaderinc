// Ombres du stade calculées une seule fois par ombres.gd, et ombre exacte du ballon.
// Chaque shader éclairé remplit `libre` dans fragment() : part de soleil reçue, de 0 à 1.
const vec3 SOLEIL = vec3(0.56779, 0.76701, -0.29884); // direction vers le soleil
const float OPACITE = 0.96;
const float RAYON_BALLON = 0.9125;

uniform sampler2D profondeur : filter_nearest, repeat_disable;
uniform mat4 vers_soleil; // terrain -> image du soleil et profondeur
uniform bool ombres_pretes = false;
uniform vec3 balle_soleil;
varying float libre;

// Profondeur sur deux canaux, loin des valeurs que la sortie du rendu déforme.
vec2 coder_profondeur(float d) {
	float h = clamp(d, 0.0, 0.9999) * 64.0;
	return 0.3 + 0.6 * vec2(floor(h) / 64.0, fract(h));
}

float lire_profondeur(vec2 c) {
	c = (c - 0.3) / 0.6;
	return (floor(c.x * 64.0 + 0.5) + c.y) / 64.0;
}

float ombre_fixe(vec3 p, vec3 n) {
	vec3 q = (vers_soleil * vec4(p + n * 0.07, 1.0)).xyz;
	vec2 taille = vec2(textureSize(profondeur, 0));
	vec2 t = q.xy * taille - 0.5;
	vec2 grain = fwidth(t);
	if (!ombres_pretes || any(lessThan(q.xy, vec2(0.004))) || any(greaterThan(q.xy, vec2(0.996)))) return 1.0;
	// Au loin, les prises s'écartent avec la taille du pixel.
	int pas = int(clamp(max(grain.x, grain.y) * 0.5, 1.0, 8.0));
	ivec2 b = ivec2(floor(t));
	vec2 f = fract(t);
	float total = 0.0;
	for (int j = -1; j < 2; j++) {
		for (int i = -1; i < 2; i++) {
			vec2 poids = vec2(i < 0 ? 1.0 - f.x : (i > 0 ? f.x : 1.0), j < 0 ? 1.0 - f.y : (j > 0 ? f.y : 1.0));
			total += poids.x * poids.y * step(q.z - 0.0002, lire_profondeur(texelFetch(profondeur, b + ivec2(i, j) * pas, 0).rg));
		}
	}
	return total * 0.25;
}

float ombre_balle(vec3 p) {
	vec3 v = balle_soleil - p;
	float t = dot(v, SOLEIL);
	float flou = 0.015 + 0.006 * max(t, 0.0);
	return t < 0.0 ? 1.0 : smoothstep(RAYON_BALLON - flou, RAYON_BALLON + flou, length(v - t * SOLEIL));
}

float soleil_recu(float decor, float balle) {
	return 1.0 - OPACITE * (1.0 - decor * balle);
}
