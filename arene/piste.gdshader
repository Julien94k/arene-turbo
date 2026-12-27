shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://arene/commun.gdshaderinc"
#include "res://arene/soleil.gdshaderinc"
#include "res://arene/mat_soleil.gdshaderinc"

uniform sampler2D plan_sol : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D herbe : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D images : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 limites;
uniform bool masquer;
uniform sampler2D ombres_sol : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform vec2 auto_xz;
uniform vec2 axe_auto;
uniform int nombre_bots = 0;
uniform vec4 bots[5]; // position au sol, hauteur, cap
uniform vec2 balle_xz;
uniform float hauteur_auto;
uniform float hauteur_balle;
varying vec3 pos;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Pelouse : plan relevé en vue de dessus, bords rongés par les brins.
vec3 pelouse(vec2 p, vec3 camp, float loin) {
	float cote = p.y > 0.0 ? -1.0 : 1.0;
	vec2 q = vec2(p.x * cote, abs(p.y));
	if (q.y > 52.2) q.y -= 8.4; // les chevrons continuent dans la cage
	vec3 plan = texture(plan_sol, vec2((q.x + 42.0) / 84.0, (52.5 - q.y) / 52.5)).rgb;
	vec3 pres = texture(herbe, p / 2.6).rgb;
	vec3 large = texture(herbe, vec2(-p.y, p.x) / 9.7 + 0.31).rgb;
	vec3 brin = mix(pres, vec3(0.40, 0.5, 0.42), 0.75 * loin);
	float lum = 0.62 * brin.r + 0.38 * mix(large.r, 0.40, loin * 0.6);
	float grain = mix(0.72 * brin.g + 0.28 * large.g, 0.5, loin * 0.8);
	float flou = mix(0.08, 0.24, loin);
	float peinture = smoothstep(-flou, flou, plan.r - 0.15 - 0.66 * grain);
	float terre = smoothstep(-flou, flou, plan.g - 0.14 - 0.68 * grain);
	float craie = smoothstep(-flou, flou, plan.b - 0.18 - 0.50 * grain);
	// Bandes de tonte de 7,4 m centrées sur l'axe du terrain (x = 0 au milieu d'une bande claire).
	vec2 f = max(fwidth(p), vec2(0.05));
	vec2 t = vec2(p.x, q.y - 5.5) / 7.4;
	vec2 b = abs(fract(t * 0.5) - 0.5) * 2.0 - 0.5;
	vec2 tonte = smoothstep(-f / 7.4, f / 7.4, b) - 0.5;
	float bandes = 1.0 + 0.13 * tonte.x + 0.09 * tonte.y;
	vec3 vert = mix(vec3(0.195, 0.232, 0.142), vec3(0.495, 0.545, 0.338), clamp(lum * 1.46 - 0.13, 0.0, 1.0)) * bandes;
	vec3 couche = camp.b > camp.r ? vec3(0.285, 0.445, 0.725) : vec3(0.735, 0.395, 0.215);
	float voile = 0.86 - 0.30 * smoothstep(0.45, 0.8, large.g) * (1.0 - 0.4 * loin);
	vert = mix(vert, couche * (0.48 + 0.98 * lum) * mix(1.0, bandes, 0.60), voile * peinture);
	vert = mix(vert, vec3(0.445, 0.390, 0.308) * (0.52 + 0.88 * mix(0.55 * brin.b + 0.45 * pres.g, 0.45, loin * 0.6)), (0.80 + 0.14 * large.g) * terre);
	vert = mix(vert, vec3(0.80, 0.81, 0.70) * (0.68 + 0.50 * lum), 0.72 * craie * (1.0 - 0.52 * terre));
	return vert * mix(0.66, 0.80, loin);
}

// Rampe : u le long du mur, a l'angle depuis le sol. Bandes relevées à 0, 4, 20, 27, 54, 60 et 64 degrés.
vec3 rampe(vec2 uv, vec3 camp, out float lueur) {
	float u = uv.x;
	float a = uv.y * 90.0;
	float arc = uv.y * 4.02;
	vec3 tole = texture(metal, vec2(u, arc) / 4.7).rgb;
	vec3 fin = texture(metal, vec2(arc, u) / 1.3).rgb;
	float net = 1.0 - smoothstep(0.02, 0.10, length(fwidth(vec2(u, arc))));
	vec3 acier = srgb(182.0, 200.0, 206.0) * (0.60 + 0.42 * tole.r + 0.16 * (fin.b - 0.5) * net);
	vec3 fonce = srgb(44.0, 66.0, 96.0) * (0.7 + 0.5 * tole.r);
	lueur = 0.0;
	// Grille perforée du pied.
	vec2 trou = fract(vec2(u, arc) / vec2(0.11, 0.06) + vec2(0.5 * floor(arc / 0.06), 0.0)) - 0.5;
	float perce = mix(0.35, 1.0 - smoothstep(0.24, 0.40, length(trou)), net);
	vec3 c = mix(srgb(72.0, 106.0, 146.0), srgb(16.0, 28.0, 48.0), perce) * (0.75 + 0.4 * tole.r);
	// Logement des feux bas, dalles claires, puis logement des feux hauts.
	c = mix(c, fonce * 0.8, smoothstep(19.4, 20.0, a));
	c = mix(c, acier, smoothstep(26.4, 27.2, a));
	c = mix(c, fonce * 0.9, smoothstep(53.6, 54.2, a));
	c = mix(c, srgb(128.0, 146.0, 132.0) * (0.65 + 0.5 * tole.r), smoothstep(59.8, 60.4, a));
	c = mix(c, srgb(22.0, 28.0, 38.0), smoothstep(63.2, 63.5, a) * step(1.38, pos.y));
	// Joints des dalles, dont un biais, et ligne brisée de couleur.
	float m = mod(u, PAS);
	float dalles = smoothstep(27.0, 27.4, a) * (1.0 - smoothstep(53.4, 53.8, a));
	float biais = m - 1.28 - 0.012 * (a - 40.0) * step(40.0, a);
	float joint = max(trait(biais, 0.022), trait(m - 3.84 + 0.022 * max(0.0, 41.0 - a), 0.022));
	joint = max(joint, trait(arc - 1.80, 0.014) * step(3.84, m));
	c *= 1.0 - 0.72 * joint * dalles;
	float marche = 43.0 + 2.6 * (smoothstep(0.55, 0.80, m) - smoothstep(2.4, 2.75, m)) - 2.2 * (smoothstep(3.5, 3.7, m) - smoothstep(4.6, 5.0, m));
	vec3 vif = camp.b > camp.r ? srgb(72.0, 168.0, 246.0) : srgb(250.0, 132.0, 52.0);
	c = mix(c, vif * 0.92, trait((a - marche) / 22.4, 0.036) * 0.92 * step(0.22, texture(metal, vec2(u, 0.3) / 3.0).r));
	// Barrettes lumineuses de 1,6 m, deux rangs.
	float long = abs(m - 2.56) - 0.80;
	for (int i = 0; i < 2; i++) {
		float d = max(long, abs(a - (i == 0 ? 23.4 : 57.2)) / 22.4 - 0.062);
		float w = max(fwidth(d), 0.004);
		c = mix(c, vec3(0.07, 0.10, 0.14), 1.0 - smoothstep(0.035 - w, 0.035 + w, d));
		float plein = 1.0 - smoothstep(-w, w, d);
		c = mix(c, vif, plein);
		lueur = max(lueur, plein);
	}
	// Arêtes polies.
	c += srgb(150.0, 180.0, 196.0) * (trait((a - 20.0) / 22.4, 0.010) + trait((a - 27.0) / 22.4, 0.012) + trait((a - 54.0) / 22.4, 0.010) + trait((a - 60.2) / 22.4, 0.010)) * 0.75;
	if (pos.y > 1.45) c = affiche(images, u, (pos.y - 1.45) / 1.05);
	float pied = 1.0 - smoothstep(3.2, 4.0, a);
	c = mix(c, vif, pied);
	lueur = max(lueur, pied * 0.8);
	return c;
}

// Assombrit l'herbe sous une caisse. local : repère de la voiture, h : sa hauteur.
float contact_caisse(vec2 local, float h) {
	float contact = 1.0 - smoothstep(-0.12, 0.20 + 0.10 * h, length(max(abs(local) - vec2(0.24, 0.52), 0.0)) - 0.02);
	return 1.0 - contact * 0.74 * (1.0 - smoothstep(0.42, 1.5, h));
}

void fragment() {
	vec3 voiture = vec3(auto_xz.x, hauteur_auto, auto_xz.y);
	if (masquer && pos.y > 0.001 && distance(pos, CAMERA_POSITION_WORLD) < distance(voiture, CAMERA_POSITION_WORLD) + 0.7 &&
			dot(pos - voiture, normalize(CAMERA_POSITION_WORLD - voiture)) > -0.04) {
		// Seule la rampe vue de dos gêne ; son pied, vu de face, reste en place.
		vec3 dedans = mat3(INV_VIEW_MATRIX) * NORMAL;
		dedans *= sign(dot(dedans, vec3(0.0, 3.0, 0.0) - pos));
		if (dot(dedans, CAMERA_POSITION_WORLD - pos) < 0.0) discard;
	}
	vec2 p = pos.xz;
	float fondu = length(fwidth(p));
	vec3 camp = p.y < 0.0 ? ORANGE : BLEU;
	vec3 n = vec3(0.0, 1.0, 0.0);
	vec3 sol;
	float lueur = 0.0;
	vec3 reflet_rampe = vec3(0.0);
	vec3 oeil_dir = normalize(CAMERA_POSITION_WORLD - pos);
	if (UV.y > 0.0001) {
		sol = rampe(UV, camp, lueur);
		n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		if (dot(n, oeil_dir) < 0.0) n = -n;
		// Reflet du ciel et du soleil sur les panneaux métalliques de la rampe courbe (sous les affiches).
		if (pos.y <= 1.45) {
			vec3 r = reflect(-oeil_dir, n);
			vec3 ciel = mix(srgb(96.0, 118.0, 84.0), srgb(186.0, 224.0, 232.0), smoothstep(-0.10, 0.08, r.y));
			ciel = mix(ciel, srgb(56.0, 118.0, 152.0), smoothstep(0.14, 0.75, r.y));
			float fresnel = pow(1.0 - clamp(dot(n, oeil_dir), 0.0, 1.0), 2.8);
			float poli = mix(0.32, 0.72, smoothstep(26.0, 28.0, UV.y * 90.0) * (1.0 - smoothstep(53.5, 55.0, UV.y * 90.0)));
			reflet_rampe = ciel * poli * (0.14 + 0.38 * fresnel)
				+ vec3(1.0, 0.95, 0.82) * poli * 0.75 * pow(max(0.0, dot(r, SOLEIL)), 28.0);
		}
	} else {
		sol = pelouse(p, camp, smoothstep(0.010, 0.13, fondu));
		// L'herbe s'éclaircit et se réchauffe en lumière rasante vers le milieu de terrain.
		float rasant = 1.0 - abs(oeil_dir.y);
		float dos_soleil = clamp(dot(-oeil_dir, SOLEIL) * 0.5 + 0.5, 0.0, 1.0);
		vec3 teinte_soleil = mix(vec3(1.0, 1.01, 1.02), vec3(1.12, 1.08, 0.92), dos_soleil);
		sol *= 1.0 + (0.28 * smoothstep(0.84, 0.995, rasant) + 0.24 * smoothstep(0.94, 0.999, rasant)) * teinte_soleil;
		float seuil = limites.y - abs(p.y);
		if (abs(p.x) < 9.1) {
			vec3 barre = srgb(162.0, 188.0, 198.0) * (0.7 + 0.5 * texture(metal, p / 2.0).r);
			sol = mix(sol, barre, trait(seuil + 0.02, 0.13));
			sol = mix(sol, camp, trait(seuil + 0.02, 0.035));
		}
	}
	// Occlusion sous la caisse, en plus de l'ombre portée du soleil.
	vec2 axe = length(axe_auto) > 0.01 ? normalize(axe_auto) : vec2(0.0, 1.0);
	vec2 relatif = p - auto_xz;
	vec2 local = vec2(dot(relatif, vec2(axe.y, -axe.x)), dot(relatif, axe) + 0.03);
	float h_auto = max(0.0, hauteur_auto - pos.y);
	sol *= contact_caisse(local, h_auto);
	for (int i = 0; i < nombre_bots; i++) {
		vec2 r = p - bots[i].xy;
		if (dot(r, r) < 2.0) {
			vec2 a = vec2(sin(bots[i].w), cos(bots[i].w));
			sol *= contact_caisse(vec2(dot(r, vec2(a.y, -a.x)), dot(r, a) + 0.03), max(0.0, bots[i].z - pos.y));
		}
	}
	// Repère du ballon, à la verticale du centre. Le cercle intérieur coupé en quatre garde son rayon,
	// l'autre s'écarte quand le ballon monte (mesuré sur la vidéo de 1,2 à 7,9 m).
	float balle = length(p - balle_xz);
	float h = max(0.0, hauteur_balle - pos.y);
	sol *= 1.0 - (1.0 - smoothstep(0.30, 1.0, balle)) * 0.72 * (1.0 - smoothstep(0.92, 2.2, h));
	float tour = fract(atan(p.y - balle_xz.y, p.x - balle_xz.x) / TAU * 4.0);
	float coupe = smoothstep(0.015, 0.03, abs(tour - 0.5));
	float monte = min(h, 12.0);
	float ecarte = 0.84 * (1.08 + 0.05 * monte + 0.007 * monte * monte);
	float anneaux = clamp(trait(balle - 0.84, 0.028) * coupe + trait(balle - ecarte, 0.027), 0.0, 1.0);
	ALBEDO = sol * (1.0 - anneaux); // Le repère garde sa clarté dans l'ombre.
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	float decor = texture(ombres_sol, p / vec2(84.0, 120.0) + 0.5).r;
	if (UV.y > 0.0001) decor = ombre_fixe(pos, n);
	libre = soleil_recu(decor, ombre_balle(pos));
	EMISSION = ALBEDO * lueur * 0.85 + reflet_rampe * (0.35 + 0.65 * libre) + srgb(242.0, 240.0, 224.0) * anneaux;
}
