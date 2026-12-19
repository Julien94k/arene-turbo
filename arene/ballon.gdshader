shader_type spatial;
#include "res://arene/soleil.gdshaderinc"
#include "res://arene/eclat_soleil.gdshaderinc"
// Ballon relevé sur la vidéo : six losanges alvéolés portant un feu, huit coussins clairs cousus.
uniform float eclat;
varying vec3 point;
varying vec3 monde;

void vertex() {
	point = VERTEX;
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float couture(float x, float demi) {
	float f = fwidth(x);
	return (1.0 - smoothstep(demi, demi + max(f, 0.004), abs(x))) * clamp(demi * 3.0 / max(f, 0.001), 0.0, 1.0);
}

void fragment() {
	vec3 q = normalize(point);
	vec3 p = abs(q);
	float grand = max(p.x, max(p.y, p.z));
	// Positif dans un losange, négatif dans un coussin, nul sur leur frontière.
	float bord = grand * 1.41421 - (p.x + p.y + p.z) * 0.70711;
	vec2 uv = grand == p.x ? q.yz : (grand == p.y ? q.zx : q.xy);
	float f = max(fwidth(bord), 0.002);
	float losange = smoothstep(0.050 - f, 0.050 + f, bord);
	float coussin = 1.0 - smoothstep(-0.040 - f, -0.040 + f, bord);

	// Toile alvéolée du losange.
	vec2 pas = vec2(1.0, 1.73205);
	vec2 h = uv * 22.0;
	vec2 a = mod(h, pas) - 0.5 * pas;
	vec2 b = mod(h + 0.5 * pas, pas) - 0.5 * pas;
	vec2 c = abs(dot(a, a) < dot(b, b) ? a : b);
	float alveole = 0.5 - max(c.x, dot(c, vec2(0.5, 0.866025)));
	float net = 1.0 - smoothstep(0.10, 0.45, length(fwidth(h)));
	vec3 toile = mix(vec3(0.235, 0.235, 0.205), mix(vec3(0.40, 0.39, 0.32), vec3(0.17, 0.17, 0.15), smoothstep(0.03, 0.13, alveole)), net);

	// Coussin clair : rangs cousus et pointe commune aux trois secteurs.
	vec2 r = abs(uv);
	float rang = (r.x - r.y) / max(r.x + r.y, 0.01) * 2.6;
	float milieu = max(r.x, r.y);
	float fils = max(couture(fract(rang) - 0.5, 0.045), couture(grand - milieu, 0.010));
	fils = max(fils, couture(bord + 0.20, 0.006));
	vec3 cuir = vec3(0.80, 0.80, 0.69) * (1.0 - 0.42 * fils);
	cuir *= 0.94 + 0.06 * sin(q.x * 31.0) * sin(q.y * 27.0 + q.z * 22.0);

	vec3 bande = vec3(0.40, 0.40, 0.385) * (1.0 - 0.45 * couture(bord, 0.004));
	vec3 couleur = mix(mix(bande, toile, losange), cuir, coussin);
	couleur *= 1.0 - 0.60 * max(couture(bord - 0.050, 0.007), couture(bord + 0.040, 0.007));

	// Feu rond dans son logement noir.
	float rayon = length(uv);
	float w = max(fwidth(rayon), 0.002);
	float logement = losange * (1.0 - smoothstep(0.175 - w, 0.175 + w, rayon));
	float feu = losange * (1.0 - smoothstep(0.105 - w, 0.105 + w, rayon));
	couleur = mix(couleur, vec3(0.05, 0.05, 0.055) + 0.16 * couture(rayon - 0.150, 0.008), logement);

	vec3 n = normalize(NORMAL);
	vec3 reflet = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n);
	// Le dessous reprend le vert de la pelouse.
	couleur *= mix(vec3(0.62, 0.72, 0.46), vec3(1.0), smoothstep(-0.7, 0.25, reflet.y));
	ALBEDO = couleur;
	ROUGHNESS = mix(0.62, 0.34, coussin);
	SPECULAR = 0.45;
	brillance = 0.45;
	libre = soleil_recu(ombre_fixe(monde, SOLEIL), 1.0);
	EMISSION = couleur * 0.34 + vec3(1.0, 0.84, 0.46) * feu;
	EMISSION += eclat * vec3(1.0, 0.60, 0.18) * (0.5 * feu + 0.45 * (1.0 - losange) * (1.0 - coussin)
			+ 0.35 * pow(1.0 - max(0.0, dot(n, VIEW)), 2.0));
}
