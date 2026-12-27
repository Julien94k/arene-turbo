shader_type spatial;
// Boule d'or, éclat de prise et retour des recharges. Chaque forme est un carré tourné vers l'œil.
// UV : place dans le carré (-1 à 1). UV2 : genre et numéro (voir recharges.gd).
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_premul_alpha;
#include "res://arene/commun.gdshaderinc"

uniform float prise = -1.0;  // secondes depuis la prise, négatif sinon
uniform float retour = -1.0; // secondes depuis le retour, négatif sinon
uniform float hauteur;       // centre de la boule, zéro sur un petit socle
uniform float graine;
uniform float temps;
const float RAYON = 0.198;
varying flat float genre;
varying flat float age;
varying flat float hasard;
varying flat float force;
varying vec2 place;

float tirage(float n) {
	return fract(sin(n * 12.9898 + graine * 4.1414) * 43758.5453);
}

void vertex() {
	genre = UV2.x;
	float k = UV2.y;
	hasard = tirage(k + 1.0);
	float h2 = tirage(k + 31.0);
	float h3 = tirage(k + 67.0);
	age = max(prise, retour);
	force = 1.0;
	place = UV;
	vec3 centre = vec3(0.0);
	vec2 demi = vec2(0.0);
	if (genre < 0.5) {
		// Grande lueur : 0,1 s, au-dessus de la recharge.
		if (age >= 0.0) {
			force = hauteur > 0.0 ? (retour >= 0.0 ? 0.65 : 1.0) * exp(-max(0.0, age - 0.020) * 27.0) * (1.0 - smoothstep(0.09, 0.14, age))
					: 1.0 - smoothstep(0.015, 0.125, age);
			centre.y = hauteur > 0.0 ? 1.38 : 0.70;
			demi = hauteur > 0.0 ? vec2(1.92) : vec2(1.10, 0.95);
			if (hauteur == 0.0 && retour >= 0.0) force = 0.0;
		}
	} else if (genre < 1.5) {
		if (prise >= 0.0 && hauteur == 0.0) {
			force = 1.0;
			centre.y = 0.72;
			demi = vec2(0.29 + 0.85 * age, 0.68);
		}
	} else if (genre < 2.5) {
		// Gouttes d'or : projetées d'un coup, puis elles retombent.
		if (prise >= 0.0 && hauteur == 0.0) {
			float d = TAU * h2;
			float loin = 0.80 * sqrt(h3);
			float parti = 1.0 - exp(-age / 0.012);
			centre = vec3(cos(d) * loin, 0.15 + (0.55 + 2.5 * hasard) * parti - 18.0 * age * age, sin(d) * loin);
			demi = vec2(0.026 + 0.018 * h3) * step(0.02, centre.y);
			force = 1.0 - smoothstep(0.20, 0.34, age);
		}
	} else if (genre < 3.5) {
		float d = TAU * (k / 6.0 + 0.12 * h2);
		vec3 ecart = vec3(cos(d), 0.0, sin(d)) * (0.20 + 0.20 * h3);
		if (prise >= 0.0) {
			// La boule éclate en billes qui retombent dans le socle en s'étirant.
			float vie = 0.130 + 0.070 * hasard;
			float chute = max(0.0, age - 0.022);
			float ouvre = smoothstep(0.0, 0.02, age);
			centre = ecart * ouvre * (1.0 - 0.25 * age / vie);
			centre.y = mix(hauteur, 0.56 + 0.52 * tirage(k + 90.0), ouvre) - 27.0 * chute * chute;
			float mince = 1.0 - smoothstep(0.35, 1.0, age / vie);
			demi = vec2(RAYON * 0.92 * mix(0.10, 1.0, mince), RAYON * mix(0.85, 1.12, mince)) * step(age, vie) * step(0.03, centre.y);
		} else if (retour >= 0.0) {
			// Au retour, elles montent du socle et se fondent dans la boule.
			float u = (age - 0.055 - 0.05 * hasard) / 0.130;
			centre = ecart * (1.0 - pow(max(u, 0.0), 6.0));
			centre.y = mix(0.12, hauteur, u * (2.0 - u));
			demi = vec2(RAYON * mix(0.35, 0.92, u)) * step(0.0, u) * step(u, 1.0);
		}
	} else if (prise < 0.0) {
		centre.y = hauteur;
		demi = vec2(RAYON * 1.6);
	}
	vec3 droite = INV_VIEW_MATRIX[0].xyz;
	vec3 dessus = INV_VIEW_MATRIX[1].xyz;
	vec3 socle = MODEL_MATRIX[3].xyz;
	if (genre > 0.5 && genre < 1.5) {
		dessus = vec3(0.0, 1.0, 0.0);
		vec3 vers = CAMERA_POSITION_WORLD - socle;
		droite = normalize(cross(dessus, vec3(vers.x, 0.0, vers.z)));
	}
	VERTEX = centre + droite * UV.x * demi.x + dessus * UV.y * demi.y;
}

float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 k = vec4(0.0, 157.0, 113.0, 270.0) + dot(i, vec3(1.0, 157.0, 113.0));
	vec4 g = mix(fract(sin(k) * 43758.5), fract(sin(k + 1.0) * 43758.5), f.x);
	vec2 h = mix(g.xz, g.yw, f.y);
	return mix(h.x, h.y, f.z);
}

// Verre doré : cuivre sombre, reflets d'or et un bord éclairé (en bas pour la boule, en haut pour les billes).
vec3 verre(vec2 p, float n, float bas) {
	float z = sqrt(max(0.0, 1.0 - dot(p, p)));
	vec3 q = vec3(p, z);
	float t = temps * 0.9 + n * 17.0;
	q.xz = mat2(vec2(cos(t), sin(t)), vec2(-sin(t), cos(t))) * q.xz;
	q += n;
	float tache = grain(q * 2.3 + 1.4 * grain(q * 3.1));
	tache += 0.42 * (grain(q * vec3(6.0, 9.0, 6.0) + 3.0 * tache) - 0.5);
	float sens = bas > 0.5 ? -p.y : p.y;
	vec3 c = mix(srgb(112.0, 60.0, 28.0), srgb(192.0, 110.0, 32.0), smoothstep(-0.65, 0.60, sens));
	c = mix(c, srgb(176.0, 116.0, 66.0), 0.7 * smoothstep(0.50, 1.0, -sens));
	c = mix(c, srgb(238.0, 176.0, 50.0), 0.9 * smoothstep(0.56, 0.72, tache));
	c = mix(c, srgb(255.0, 236.0, 150.0), smoothstep(0.76, 0.90, tache));
	c = mix(c, srgb(252.0, 190.0, 30.0), smoothstep(-0.08, 0.62, sens - 0.30 * z + 0.45 * (tache - 0.5)));
	c = mix(c, srgb(255.0, 242.0, 84.0), 0.95 * smoothstep(0.42, 0.86, sens - 0.15 * z));
	if (bas < 0.5) c = mix(c, srgb(222.0, 178.0, 150.0), 0.8 * smoothstep(-0.45, -0.95, p.y));
	return c;
}

void fragment() {
	vec3 c = vec3(0.0);
	float alpha = 0.0;
	float r = length(place);
	if (genre < 0.5) {
		float carre = pow(pow(abs(place.x), 2.6) + pow(abs(place.y), 2.6), 1.0 / 2.6);
		float loin = hauteur > 0.0 ? r : carre;
		alpha = hauteur > 0.0 ? 1.75 * pow(max(0.0, 1.0 - loin), 1.35) : 1.30 * pow(max(0.0, 1.0 - loin), 1.25);
		alpha = min(alpha, 0.94) * force;
		c = mix(srgb(236.0, 122.0, 10.0), srgb(255.0, 200.0, 24.0), hauteur > 0.0 ? exp(-r * r * 9.0) : 0.12 * exp(-r * r * 6.0));
	} else if (genre < 1.5) {
		float v = place.y * 0.5 + 0.5;
		// Volutes organiques ascendantes de plasma/fumée dorée (bruit 3D au lieu de franges géométriques).
		vec3 p3 = vec3(place.x * 2.4, v * 3.8 - age * 5.2, graine * 0.7 + age * 1.4);
		float n1 = grain(p3);
		float n2 = grain(p3 * 2.3 + vec3(n1 * 1.8, -age * 3.0, n1 * 1.4));
		float volute = smoothstep(0.28, 0.78, 0.58 * n1 + 0.42 * n2);
		float coeur = exp(-place.x * place.x * mix(7.5, 4.0, smoothstep(0.0, 0.14, age)));
		float bord = smoothstep(1.0, mix(0.28, 0.48, smoothstep(0.03, 0.12, age)), abs(place.x))
			* smoothstep(1.0, 0.30, v) * smoothstep(0.0, 0.06, v);
		float fort = age < 0.04 ? 1.0 : 0.64 * exp(-(age - 0.04) * 6.0) + 0.36 * exp(-(age - 0.04) * 26.0);
		fort *= 1.0 - smoothstep(0.20, 0.29, age);
		alpha = bord * fort * mix(0.95, 0.35 + 0.75 * volute + 0.28 * coeur, smoothstep(0.02, 0.10, age));
		alpha = min(alpha, 0.96);
		c = mix(srgb(248.0, 152.0, 26.0), srgb(255.0, 224.0, 92.0), clamp(0.45 * volute + 0.65 * coeur * (1.0 - smoothstep(0.04, 0.18, age)), 0.0, 1.0));
		c = mix(c, srgb(212.0, 138.0, 62.0), smoothstep(0.08, 0.24, age) * (1.0 - 0.5 * volute));
	} else if (genre < 2.5) {
		float coeur = 1.0 - smoothstep(0.34, 0.50, r);
		alpha = max(coeur, 0.55 * pow(max(0.0, 1.0 - r), 2.0)) * force;
		c = mix(srgb(236.0, 128.0, 16.0), srgb(255.0, 212.0, 54.0), coeur * (0.6 + 0.4 * hasard));
	} else {
		bool boule = genre > 3.5;
		float s = boule ? r * 1.6 : r;
		float f = max(fwidth(s), 0.004);
		float dedans = 1.0 - smoothstep(1.0 - f, 1.0, s);
		vec2 p = boule ? place * 1.6 : place;
		if (s < 1.0) c = verre(p, hasard + graine, boule ? 1.0 : 0.0);
		alpha = dedans;
		if (boule) {
			float lueur = 0.55 * pow(max(0.0, 1.0 - (s - 1.0) / 0.42), 2.4) * step(1.0 - f, s);
			alpha = dedans + lueur * (1.0 - dedans);
			c = mix(srgb(255.0, 158.0, 34.0) * lueur, c, dedans) / max(alpha, 0.001);
			if (retour >= 0.0) alpha *= smoothstep(0.0, 0.02, retour);
		}
	}
	ALBEDO = c * alpha;
	ALPHA = alpha;
}
