// Stickers de la Fennec, dessinés à partir de la position sur la caisse : nets de près, sans raccord et animés.
// Motifs originaux, calculés ici : aucune image et aucun dessin d'un autre jeu.
// L'ordre suit Garage.STICKERS (garage.gd). Les bots portent le 1 aux couleurs de leur équipe.
float _h(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float _bruit(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(_h(i), _h(i + vec3(1, 0, 0)), f.x), mix(_h(i + vec3(0, 1, 0)), _h(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(_h(i + vec3(0, 0, 1)), _h(i + vec3(1, 0, 1)), f.x), mix(_h(i + vec3(0, 1, 1)), _h(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float _nuee(vec3 p) {
	return 0.5 * _bruit(p) + 0.27 * _bruit(p * 2.07 + 11.0) + 0.15 * _bruit(p * 4.3 + 5.0) + 0.08 * _bruit(p * 8.9);
}

vec3 _teinte(float h) {
	vec3 c = clamp(abs(fract(h + vec3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return c * c;
}

/// p : position sur la caisse (m), n : normale, a : peinture, b : accent. Alpha : part de lumière propre.
vec4 sticker(int id, vec3 p, vec3 n, vec3 a, vec3 b, float t) {
	// Caisse dépliée : u de l'avant vers l'arrière, v de l'axe du capot vers le bas des portes.
	float bout = smoothstep(0.55, 0.85, abs(n.z));
	float u = p.z + (n.z < 0.0 ? p.y : -p.y) * bout;
	float v = abs(p.x) - p.y;
	float course = (p.z + 0.66) / 1.39;
	vec3 clair = mix(b, vec3(1.0), 0.45);
	if (id == 1) { // Éclats
		// Pointes couchées vers l'arrière : chaque rangée a sa longueur, sa cadence et son liseré.
		float rangee = floor(v * 9.0);
		float e = _h(vec3(rangee, 5.0, 2.0));
		float bord = abs(fract(v * 9.0) - 0.5) * 2.0;
		float x = fract(u * (1.1 + 0.7 * e) + e * 7.0);
		float lame = (0.62 - 0.30 * course) * (1.0 - bord) + 0.10 * (1.0 - bord) - x * 0.55;
		float px = fwidth(lame) + 0.004;
		float plein = smoothstep(-px, px, lame);
		float filet = smoothstep(px, 0.0, abs(lame + 0.09) - 0.012);
		return vec4(mix(a * (0.75 + 0.5 * _bruit(p * 5.0)), b, max(plein, filet * 0.7)), 0.0);
	}
	if (id == 2) { // Brasier
		float w = _nuee(vec3(u * 2.4 - t * 0.9, v * 12.0 + 0.6 * sin(u * 9.0 - t * 2.0), t * 0.35));
		float f = w * 1.35 + 0.20 - course * 0.85;
		vec3 c = mix(a, b * 0.45, smoothstep(0.36, 0.40, f));
		c = mix(c, b, smoothstep(0.49, 0.53, f));
		c = mix(c, mix(b, vec3(1.0, 0.85, 0.45), 0.55), smoothstep(0.80, 0.84, f));
		return vec4(c, 0.30 * smoothstep(0.45, 0.9, f));
	}
	if (id == 3) { // Nébuleuse
		vec3 q = p * 3.4 + vec3(0.0, 0.0, t * 0.05);
		float w = _nuee(q + 2.2 * _nuee(q * 1.3 + vec3(t * 0.04, 3.0, 0.0)));
		float gaz = smoothstep(0.38, 0.72, w);
		vec3 c = a * (0.25 + 0.6 * w) + b * gaz * gaz * 1.1 + clair * 0.35 * smoothstep(0.62, 0.80, w);
		vec3 g = p * 46.0;
		vec3 i = floor(g);
		float e = _h(i);
		float astre = smoothstep(0.34, 0.05, length(fract(g) - 0.5)) * step(0.972, e);
		astre *= 0.55 + 0.45 * sin(t * (1.0 + 3.0 * fract(e * 91.0)) + e * 400.0);
		return vec4(c + astre * 1.4, 0.22 * gaz + astre);
	}
	if (id == 4) { // Circuit
		vec2 g = vec2(u, v) * 17.0;
		vec2 i = floor(g);
		vec2 f = fract(g) - 0.5;
		float e = _h(vec3(i, 3.0));
		if (fract(e * 17.0) > 0.5) f.x = -f.x;
		float d = e < 0.62 ? abs(abs(f.x + f.y) - 0.5) * 0.707 : min(abs(f.y), e > 0.85 ? abs(f.x) : 1.0);
		float l = smoothstep(0.085, 0.045, d);
		float r = length(f);
		float puce = e > 0.90 ? smoothstep(0.30, 0.25, r) - 0.8 * smoothstep(0.16, 0.12, r) : 0.0;
		float onde = fract(t * 0.32 - u * 0.75 + 0.15 * _h(vec3(i.y, 9.0, 1.0)));
		float vif = pow(onde, 7.0);
		float trait = max(l, puce);
		return vec4(mix(a, mix(b * 0.40, clair, vif), trait) + b * 0.10 * vif, trait * vif);
	}
	if (id == 5) { // Dissolution
		vec3 i = floor(p * 44.0);
		float e = 0.55 * _h(i) + 0.45 * _bruit(p * 7.0);
		float bord = course * 0.9 + (e - 0.5) * 0.85 - (0.42 + 0.30 * sin(t * 0.45));
		float reste = smoothstep(-0.015, 0.015, bord);
		float braise = exp(-pow(bord * 9.0, 2.0));
		return vec4(mix(b, a, reste) + clair * braise * 0.5, braise * 0.8);
	}
	if (id == 6) { // Vertige
		float w = _nuee(vec3(u * 2.1 + t * 0.06, v * 2.6, t * 0.09)) * 9.0 + v * 2.0;
		float s = abs(fract(w - t * 0.12) - 0.5) * 2.0;
		float px = fwidth(w) * 2.0 + 0.02;
		return vec4(mix(a, b, smoothstep(0.5 - px, 0.5 + px, s)), 0.0);
	}
	if (id == 7) { // Ruche
		vec2 g = vec2(v, u) * 13.0;
		vec2 pas = vec2(1.0, 1.7320508);
		vec2 q1 = mod(g, pas) - pas * 0.5;
		vec2 q2 = mod(g - pas * 0.5, pas) - pas * 0.5;
		vec2 q = dot(q1, q1) < dot(q2, q2) ? q1 : q2;
		vec2 i = g - q;
		q = abs(q);
		float d = 0.5 - max(q.x, dot(q, pas * 0.5));
		float onde = 0.5 + 0.5 * sin(i.y * 0.62 - t * 1.8 + 1.6 * _h(vec3(i, 1.0)));
		onde *= onde * onde;
		float plein = smoothstep(0.05, 0.08, d);
		return vec4(mix(b * 0.55, mix(a, b, 0.08 + 0.85 * onde), plein), 0.25 * onde * plein);
	}
	if (id == 8) { // Décalage
		float rang = floor(v * 24.0);
		float tic = floor(t * 5.0 + 3.0 * _h(vec3(rang, 2.0, 7.0)));
		float saut = step(0.72, _h(vec3(rang, tic, 4.0))) * (_h(vec3(tic, rang, 8.0)) - 0.5) * 0.35;
		vec3 m = vec3(0.0);
		for (int k = 0; k < 3; k++) {
			float x = u + saut + (float(k) - 1.0) * 0.022;
			m[k] = step(0.60, 0.5 * _h(vec3(floor(x * 7.0), rang, 5.0)) + 0.5 * _h(vec3(floor(x * 3.0), floor(rang / 3.0), 6.0)));
		}
		vec3 c = mix(a, b, m.y);
		c = mix(c, b.gbr, m.x * (1.0 - m.y) * 0.85);
		c = mix(c, b.brg, m.z * (1.0 - m.y) * 0.85);
		return vec4(c, 0.12 * m.y);
	}
	if (id == 9) { // Bandes
		float x = abs(p.x);
		float dessus = smoothstep(0.35, 0.5, abs(n.y) + bout);
		float l = smoothstep(0.003, 0.0, abs(x - 0.078) - 0.034) + smoothstep(0.002, 0.0, abs(x - 0.128) - 0.004);
		float c = smoothstep(0.002, 0.0, abs(p.y + 0.205) - 0.018) + smoothstep(0.0015, 0.0, abs(p.y + 0.168) - 0.004);
		return vec4(mix(a, b, clamp(mix(c, l, dessus), 0.0, 1.0)), 0.0);
	}
	if (id == 10) { // Spectre
		vec2 g = vec2(u + v * 0.577, v * 1.1547) * 8.0;
		vec2 i = floor(g);
		float e = _h(vec3(i, fract(g.x) + fract(g.y) > 1.0 ? 1.0 : 2.0));
		vec3 c = _teinte(t * 0.07 + u * 0.38 + v * 0.30 + e * 0.10);
		return vec4(mix(c, vec3(1.0), 0.06) * (0.55 + 0.5 * e), 0.10);
	}
	if (id == 11) { // Aurore
		float w = _nuee(vec3(u * 3.0, v * 1.2, t * 0.16));
		float r1 = pow(1.0 - abs(sin(u * 8.0 + 7.0 * w)), 1.8);
		float r2 = pow(1.0 - abs(sin(u * 5.0 - 6.0 * w + 1.3 + t * 0.1)), 5.0);
		float voile = 0.55 + 0.45 * _bruit(vec3(u * 28.0, v * 2.0, t * 0.5));
		vec3 c = a * (0.75 + 0.5 * w) + mix(b, b.brg, 0.35 + 0.3 * sin(u * 3.0)) * r1 * voile + clair * r2 * 0.8 * voile;
		return vec4(c, 0.35 * max(r1, r2) * voile);
	}
	return vec4(a, 0.0); // Uni
}
