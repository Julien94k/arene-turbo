shader_type spatial;
// Cœurs des recharges : plateaux qui se soulèvent et s'allument quand la recharge est là.
// UV : place en mètres dans le socle. UV2 : numéro et genre (voir recharges.gd).
// COLOR.r : course du plateau (cinquièmes de mètre), COLOR.g : 1 dessus, 0 flanc.
render_mode unshaded, cull_disabled;
#include "res://arene/commun.gdshaderinc"

uniform float pleins[34];
uniform float prises[34];
uniform float temps;
const float BATTEMENT = 0.52; // secondes entre deux anneaux
varying flat float plein;
varying flat float prise;
varying flat float genre;

void vertex() {
	int i = int(UV2.x + 0.5);
	plein = pleins[i];
	prise = prises[i];
	genre = UV2.y;
	VERTEX.y += COLOR.r * 0.2 * step(0.01, plein);
}

float bosse(float x, float l) {
	return exp(-x * x / (l * l));
}

void fragment() {
	float r = length(UV);
	float a = atan(UV.y, UV.x);
	float f = max(fwidth(r), 0.002);
	float tic = temps / BATTEMENT;
	vec3 c;
	if (genre < 0.5) {
		// Verre sombre, encore tiède juste après la prise.
		vec3 eteint = mix(srgb(84.0, 79.0, 82.0), srgb(116.0, 88.0, 70.0), bosse(r, 0.13) * (0.45 + 0.55 * exp(-max(prise, 0.0) * 1.6)));
		eteint *= 0.80 + 0.35 * smoothstep(0.24, 0.0, r);
		vec3 allume = mix(srgb(92.0, 60.0, 42.0), srgb(128.0, 78.0, 46.0), bosse(r, 0.15));
		allume = mix(allume, srgb(248.0, 186.0, 78.0), 0.80 * bosse(r, 0.070));
		// Un anneau naît au centre à chaque battement et ralentit vers le bord.
		for (int k = 0; k < 2; k++) {
			float u = fract(tic) + float(k);
			float age = u / 1.25;
			if (age > 1.0) continue;
			float rayon = 0.035 + 0.185 * (1.0 - pow(1.0 - age, 1.6));
			float vif = 1.0 - smoothstep(0.72, 1.0, age);
			allume = mix(allume, mix(srgb(255.0, 214.0, 84.0), srgb(238.0, 138.0, 52.0), smoothstep(0.13, 0.21, rayon)),
					vif * (1.0 - smoothstep(0.005, 0.009 + f, abs(r - rayon))));
			allume = mix(allume, srgb(240.0, 178.0, 74.0), 0.62 * vif * smoothstep(0.20, 0.13, rayon) * step(r, rayon));
		}
		c = mix(eteint, allume, plein);
		c = mix(c, srgb(14.0, 14.0, 18.0), COLOR.g < 0.5 ? 1.0 : smoothstep(0.222, 0.222 + f, r));
	} else {
		// Rouge et jaune se relaient dans les panneaux, de la pointe vers le cœur.
		float x = genre < 1.5 ? 0.15 : r;
		float vague = fract(tic + x * 0.75);
		float jaune = smoothstep(0.0, 0.16, vague) * (1.0 - smoothstep(0.55, 0.74, vague));
		vec3 rouge = srgb(196.0, 66.0, 18.0);
		vec3 or = srgb(238.0, 172.0, 40.0);
		if (genre < 1.5) {
			c = mix(rouge, srgb(226.0, 132.0, 34.0), jaune);
			c *= 0.95 + 0.07 * sin(UV.x * 60.0 + 3.0 * sin(UV.y * 23.0 + temps * 3.0)) * sin(UV.y * 41.0);
			c = mix(c, srgb(252.0, 226.0, 98.0), smoothstep(0.182 - f, 0.182 + f, r));
			if (prise >= 0.0) {
				// La boule partie, le cœur montre une fleur d'or à huit pétales.
				float petale = abs(fract(a / TAU * 8.0) - 0.5) * 2.0;
				float coeur = smoothstep(0.062 + 0.030 * petale, 0.054 + 0.030 * petale, r);
				float fente = smoothstep(0.30, 0.16, petale) * smoothstep(0.135, 0.165, r);
				c = mix(srgb(250.0, 206.0, 58.0), srgb(196.0, 124.0, 26.0), max(coeur, fente));
				c = mix(c, srgb(214.0, 150.0, 36.0), smoothstep(0.186, 0.190 + f, r));
			}
		} else if (genre < 2.5) {
			c = mix(rouge, or, jaune) * (prise >= 0.0 ? mix(1.0, 0.45, smoothstep(0.02, 0.10, prise)) : 1.0);
		} else if (genre < 3.5) {
			c = mix(srgb(222.0, 112.0, 26.0), srgb(252.0, 216.0, 50.0), 0.35 + 0.65 * jaune);
		} else {
			c = mix(srgb(84.0, 62.0, 48.0), srgb(192.0, 126.0, 60.0), smoothstep(0.37, 0.50, r) * (0.55 + 0.45 * jaune));
		}
		if (COLOR.g < 0.5) c = srgb(16.0, 18.0, 26.0);
		if (plein < 0.01) discard;
		if (genre > 3.5) c = mix(srgb(60.0, 54.0, 52.0), c, plein);
	}
	ALBEDO = c;
}
