// Réglages partagés par le sol, les parois et les objets du stade.
// Le rendu Compatibility écrit les couleurs telles quelles : toutes les valeurs sont en sRGB.
const vec3 ORANGE = vec3(0.95, 0.48, 0.20);
const vec3 BLEU = vec3(0.20, 0.50, 0.93);
const float PAS = 5.12; // longueur d'un panneau publicitaire et de son module de rampe

vec3 srgb(float r, float g, float b) {
	return vec3(r, g, b) / 255.0;
}

// Arbre plat tourné vers `vers`, avec le souffle du vent.
vec3 panneau(mat4 modele, vec3 sommet, vec3 vers, float souffle) {
	vec3 droite = normalize(cross(vec3(0.0, 1.0, 0.0), vec3(vers.x, 0.0, vers.z)));
	return modele[3].xyz + droite * (sommet.x + souffle) * length(modele[0].xyz) + vec3(0.0, sommet.y * length(modele[1].xyz), 0.0);
}

// Image de l'arbre dans la planche. Réglage : image, teinte, retournement.
vec2 case_feuillage(vec2 uv, vec4 reglage) {
	float i = floor(reglage.x + 0.5);
	float u = reglage.z > 0.5 ? 1.0 - uv.x : uv.x;
	return vec2((mod(i, 4.0) + u) * 0.25, i < 4.0 ? uv.y * 0.75 : 0.75 + uv.y * 0.25);
}

// Trait d'épaisseur réelle, adouci quand il devient plus fin qu'un pixel.
float trait(float d, float demi) {
	float f = max(fwidth(d), 0.0006);
	return clamp((demi - abs(d)) / f + 0.5, 0.0, 1.0) * clamp(2.0 * demi / f, 0.0, 1.0);
}

// Panneaux du pourtour : u suit le mur en mètres, v va du bas (0) au haut (1).
vec3 affiche(sampler2D images, float u, float v) {
	float n = floor(u / PAS);
	float i = floor(mod(n * 3.0 + floor(n / 10.0), 10.0));
	vec2 c = vec2(fract(u / PAS), 1.0 - v);
	vec2 uv = vec2((mod(i, 2.0) + mix(0.003, 0.997, c.x)) * 0.5, (floor(i * 0.5) + mix(0.015, 0.985, c.y)) * 204.0 / 2048.0);
	vec2 k = vec2(0.5 / PAS, 204.0 / 2048.0);
	vec3 t = textureGrad(images, uv, vec2(dFdx(u), dFdx(v)) * k, vec2(dFdy(u), dFdy(v)) * k).rgb;
	return t * (1.0 - 0.85 * trait((0.5 - abs(c.x - 0.5)) * PAS, 0.035));
}
