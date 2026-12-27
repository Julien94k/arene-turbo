shader_type spatial;
render_mode unshaded, cull_disabled, blend_premul_alpha, depth_draw_never;

// Huit volutes calculées par tools/construire_volutes.py : densité, grain fin, relief des lobes.
uniform sampler2D volutes : filter_linear_mipmap, repeat_disable;
varying float hauteur_monde;

void vertex() {
	hauteur_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

vec3 volute(vec2 uv, float graine) {
	return texture(volutes, (vec2(mod(graine, 4.0), floor(graine * 0.25)) + clamp(uv, 0.005, 0.995)) * vec2(0.25, 0.5), 1.0).rgb; // un cran plus flou
}

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float fondu = smoothstep(0.5, 1.55, -VERTEX.z);
	float opaque = 0.0; // 0 : lumière ajoutée, 1 : fumée qui couvre le décor
	float force = COLOR.a;
	if (UV.x >= 103.5) {
		// Anneau d'onde de choc (franchissement supersonique, explosion de but ou démolition).
		vec2 p = vec2(UV.x - 104.0, UV.y) * 2.0 - 1.0;
		float r = length(p);
		float anneau = exp(-pow((r - 0.82) / 0.065, 2.0));
		float voile = exp(-pow((r - 0.72) / 0.20, 2.0)) * 0.14;
		float masque = (anneau + voile) * (1.0 - smoothstep(0.92, 1.0, r)) * smoothstep(0.02, 0.30, hauteur_monde);
		vec3 vif = mix(COLOR.rgb, vec3(1.0), 0.50 * anneau);
		ALBEDO = vif * masque;
		opaque = 0.0;
	} else if (UV.x >= 99.5) {
		// Feu du turbo (100) et bout d'échappement (102) : pièces de la voiture qui s'allument.
		bool feu = UV.x < 101.5;
		vec2 p = vec2(UV.x - (feu ? 100.0 : 102.0), UV.y) * 2.0 - 1.0;
		float r = length(p);
		vec3 teinte = mix(pow(COLOR.rgb, vec3(2.2)), vec3(1.0), 0.09);
		vec3 clair = mix(COLOR.rgb, vec3(1.0), 0.45);
		float arc = smoothstep(0.42, 0.54, r) * (1.0 - smoothstep(0.62, 0.74, r)) * smoothstep(0.15, 0.55, p.y);
		ALBEDO = mix(teinte * 0.92, clair, feu ? 0.25 + 0.65 * smoothstep(0.95, 0.15, length(p - vec2(0.05, -0.18))) : 0.8) * (feu ? 1.0 - 0.45 * arc : 1.0);
		opaque = 1.0 - smoothstep(0.84, 1.0, feu ? r : pow(p.x * p.x * p.x * p.x + p.y * p.y, 0.5));
		ALBEDO *= opaque;
	} else if (UV.x >= 59.5) {
		// Fumée brune (60 à 76) ou flammèche lumineuse (80 à 96) taillée dans une volute.
		bool flammeche = UV.x >= 79.5;
		float base = flammeche ? 80.0 : 60.0;
		float graine = floor((UV.x - base) * 0.5);
		vec3 v = volute(vec2(UV.x - base - graine * 2.0, UV.y), graine);
		if (flammeche) {
			float d = smoothstep(0.10, 0.62, v.r - 0.35 * v.g);
			ALBEDO = COLOR.rgb * d * (0.65 + 0.7 * v.b);
			opaque = 0.35 * d;
		} else {
			// L'alpha pâlit la fumée et la ronge par les bords.
			float d = v.r - (1.0 - COLOR.a) * (0.04 + 0.42 * v.g);
			opaque = smoothstep(0.0, 0.85, d);
			ALBEDO = COLOR.rgb * (0.62 + 0.62 * v.b + 0.30 * (v.g - 0.5)) * opaque;
			force = min(1.0, COLOR.a * 1.35);
		}
	} else if (UV.x >= 29.5) {
		// Bouffée de turbo : cœur pâle, bords verts et flous. COLOR.a porte l'usure : elle pâlit pendant que le grain la troue.
		float graine = floor((UV.x - 30.0) * 0.5);
		vec2 uv = vec2(UV.x - 30.0 - graine * 2.0, UV.y);
		vec3 v = volute(uv, graine);
		float usure = COLOR.a;
		// Rien n'assombrit le bord : la bouffée se fond dans le décor, bords cotonneux façon Rocket League.
		float d = v.r * (0.54 + 0.92 * v.g) - usure * (0.04 + 0.62 * v.g);
		opaque = pow(smoothstep(0.0, 1.18, d), 1.40) * (1.0 - 0.38 * usure);
		vec3 moyen = mix(pow(COLOR.rgb, vec3(2.1)), vec3(1.0), 0.11);
		vec3 pale = mix(COLOR.rgb, vec3(1.0), 0.34);
		float coeur = smoothstep(0.38, 0.96, v.r * (0.58 + 0.72 * v.b)) * (1.0 - 0.75 * usure);
		ALBEDO = mix(moyen, pale, coeur) * opaque;
		opaque *= 0.88;
		// Paillettes d'un pixel, dedans et tout autour.
		vec2 g = uv * 8.0 + graine * 3.7;
		vec2 c = floor(g);
		vec2 centre = 0.2 + 0.6 * vec2(hasard(c + 1.3), hasard(c + 7.9));
		float pas = max(length(vec2(dFdx(g.x), dFdy(g.x))), 1e-4);
		float point = smoothstep(1.15, 0.35, length(fract(g) - centre) / pas) * step(0.70, hasard(c + 3.1)) * step(length(uv * 2.0 - 1.0), 0.86);
		point *= smoothstep(0.30, 0.12, pas) * (1.0 - smoothstep(0.75, 1.0, usure));
		ALBEDO = mix(ALBEDO, mix(COLOR.rgb, vec3(1.0), 0.72), 0.75 * point);
		opaque = max(opaque, 0.75 * point);
		force = 1.0;
	} else if (UV.x >= 19.5) {
		// Disque du flip reset : COLOR.r porte l'âge, de 0 à 1.
		vec2 p = vec2(UV.x - 20.0, UV.y) * 2.0 - 1.0;
		float r = length(p);
		float age = COLOR.r * 0.18;
		float bord = 0.87 * pow(min(age / 0.13, 1.0), 0.75);
		float fin = smoothstep(0.128, 0.140, age);
		bord = mix(bord, 0.56, fin);
		// Aux premières images, le bord n'est fait que d'éclats séparés.
		float tour = atan(p.y, p.x);
		float entier = smoothstep(0.035, 0.075, age);
		float eclats = mix(smoothstep(0.1, 0.7, sin(tour * 5.0 + 1.0) + 0.6 * sin(tour * 11.0)), 1.0, entier);
		float plein = (1.0 - smoothstep(bord - 0.015, bord + 0.01, r)) * (1.0 - fin);
		float anneau = smoothstep(bord - mix(0.07, 0.05, fin), bord - 0.01, r) * (1.0 - smoothstep(bord, bord + 0.03, r));
		float coeur = (1.0 - smoothstep(bord * 0.46, bord * 0.56, r)) * (1.0 - fin);
		float voile = (plein * mix(0.42, 0.85, pow(r / max(bord, 0.01), 2.5)) + 0.80 * coeur) * mix(0.5, 1.0, entier) + (anneau * 0.95 + 0.22 * fin * (1.0 - smoothstep(bord - 0.02, bord, r))) * eclats;
		opaque = clamp(voile, 0.0, 1.0) * (1.0 - smoothstep(0.155, 0.18, age));
		ALBEDO = vec3(0.90, 0.92, 1.0) * opaque;
	} else if (UV.x >= 13.5) {
		// Braise d'un contact avec le ballon : une boule floue presque pleine, 32 cm à mi-hauteur, sans pointe ni étoile.
		vec2 p = vec2(UV.x - 14.0, UV.y) * 2.0 - 1.0;
		float boule = 1.0 - smoothstep(0.12, 0.82, length(p + 0.05 * sin(p.yx * 5.0 + 0.7)));
		opaque = 0.78 * boule;
		ALBEDO = COLOR.rgb * boule;
	} else if (UV.x >= 3.5) {
		// Motte : une forme déchirée différente par graine, nette et sans lumière propre.
		float graine = floor(UV.x * 0.5);
		vec2 p = vec2(UV.x - graine * 2.0, UV.y) * 2.0 - 1.0;
		vec2 q = p * 3.1 + graine * 7.3;
		float bord = sin(q.x * 1.9 + cos(q.y * 2.3)) + 0.7 * sin(q.y * 3.7 + cos(q.x * 4.1)) + 0.5 * sin(dot(q, vec2(6.1, 5.3)));
		opaque = step(length(p * vec2(1.0, 1.35)), 0.62 + 0.17 * bord);
		ALBEDO = COLOR.rgb * (1.0 + 0.22 * sin(q.x * 3.1 + 1.7 * sin(q.y * 2.6)) * sin(q.y * 4.3 + 1.3 * sin(q.x * 2.2))) * opaque;
	} else if (UV.x >= 1.5) {
		vec2 p = vec2(UV.x - 2.0, UV.y) * 2.0 - 1.0;
		vec2 vague = sin(p.yx * 9.0 + cos(p * 6.0)) + 0.6 * sin(p * 21.0 + cos(p.yx * 15.0));
		opaque = 1.0 - smoothstep(0.15, 0.95, length(p + 0.09 * vague));
		ALBEDO = COLOR.rgb * (0.85 + 0.12 * vague.x) * opaque;
	} else if (UV.y < -1.7) {
		// Filet de vent d'un flip : 3 pixels de large, à peine plus clair que le décor.
		float x = UV.x * 2.0 - 1.0;
		ALBEDO = COLOR.rgb * exp(-5.0 * x * x);
	} else if (UV.y < -1.2) {
		// Trait d'une roue en supersonique : la couleur du turbo, sans cœur blanc.
		float x = UV.x * 2.0 - 1.0;
		ALBEDO = mix(pow(COLOR.rgb, vec3(1.6)), COLOR.rgb, COLOR.a) * exp(-4.5 * x * x);
	} else if (UV.y < 0.0) {
		// Filet fin à cœur clair, indépendant du turbo.
		float x = abs(UV.x * 2.0 - 1.0);
		ALBEDO = COLOR.rgb * exp(-4.0*x*x) + vec3(0.72) * exp(-18.0*x*x);
	} else {
		// Plusieurs lobes doux dans chaque bouffée tournée vers la caméra.
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		vec2 vague = sin(p.yx * 12.0 + cos(p * 7.0)) + 0.6*sin(p*28.0 + cos(p.yx*19.0));
		float contour = length(p + 0.08 * vague);
		float brume = 1.0 - smoothstep(0.29, 0.79, contour);
		float coeur = exp(-10.0 * r*r);
		ALBEDO = COLOR.rgb * (0.78*brume + 0.24*exp(-3.5*r*r)) + (0.373 + 0.377 * COLOR.rgb) * coeur; // menthe : 0,41 ; 0,75 ; 0,63
	}
	ALBEDO *= force * fondu;
	ALPHA = opaque * force * fondu;
}
