shader_type spatial;
render_mode unshaded, cull_disabled, blend_premul_alpha, depth_draw_never;

void fragment() {
	float fondu = smoothstep(0.5, 1.55, -VERTEX.z);
	float opaque = 0.0; // 0 : lumière ajoutée, 1 : fumée qui couvre le décor
	if (UV.x >= 19.5) {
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
	ALBEDO *= COLOR.a * fondu;
	ALPHA = opaque * COLOR.a * fondu;
}
