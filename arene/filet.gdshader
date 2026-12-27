shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec3 voiture;
uniform vec3 balle;
uniform bool masquer;
uniform vec2 centre_fond;
varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float ligne(float d, float rayon) {
	float flou = max(fwidth(d) * 0.6, 0.001);
	return 1.0 - smoothstep(rayon - flou, rayon + flou, d);
}

void fragment() {
	vec3 axe = normalize(CAMERA_POSITION_WORLD - voiture);
	float oeil = distance(monde, CAMERA_POSITION_WORLD);
	float masque = 1.0 - smoothstep(-0.15, 0.04, dot(monde - voiture, axe))
		* (1.0-smoothstep(0.0,1.5,oeil-distance(CAMERA_POSITION_WORLD,voiture)));
	bool cage = UV.x > 1.5;
	if (cage && !masquer) masque = 1.0;
	bool toit = UV.x > 0.5 && !cage;
	vec2 p = vec2(abs(monde.x) - abs(monde.z), monde.y);
	if (toit) {
		p = monde.xz;
	} else if (cage) {
		// Choisir le plan de projection d'après l'orientation de chaque pan.
		vec3 n = abs(normalize(cross(dFdx(monde), dFdy(monde))));
		vec2 coupe = vec2(abs(monde.z),monde.y) - centre_fond;
		float arc = centre_fond.y*atan(coupe.y,max(0.0001,coupe.x)) + sign(coupe.y)*max(0.0,-coupe.x);
		p = n.x > 0.76 ? monde.zy : vec2(monde.x,arc);
	}
	vec2 pas = vec2(1.0, 1.73205);
	// Murs et toit : mailles de 16 cm à bords horizontaux, un peu étirées, fil d'un centimètre
	// (mesuré sur la vidéo redressée dans le plan du filet, docs/camera.md).
	vec2 uv = cage ? p * 2.45 : p.yx * vec2(6.3, 5.28);
	vec2 a = mod(uv, pas) - 0.5 * pas;
	vec2 b = mod(uv + 0.5 * pas, pas) - 0.5 * pas;
	vec2 q = abs(dot(a,a) < dot(b,b) ? a : b);
	float d = 0.5 - max(q.x, dot(q, vec2(0.5, 0.866025)));
	float maille = ligne(d, cage ? 0.018 : 0.030) * (1.0 - smoothstep(0.07, 0.34, fwidth(d)));
	float proximite = 1.0 - smoothstep(3.0, 22.0, oeil);
	float ecart_auto = distance(monde, voiture);
	float ecart_balle = distance(monde, balle);
	float pression = max(1.0-smoothstep(0.3, 3.6, ecart_auto), 1.0-smoothstep(0.9, 4.0, ecart_balle));
	vec3 camp = mix(vec3(1.0,0.52,0.14),vec3(0.16,0.66,1.0),smoothstep(-2.0,2.0,monde.z));
	vec3 fond = cage ? vec3(0.22,0.30,0.30) + camp*0.08 : vec3(0.08,0.16,0.24);
	vec3 corde = mix(vec3(0.08,0.12,0.14), vec3(0.42,0.48,0.46), proximite);
	ALBEDO = mix(mix(fond, corde, maille), camp * 1.15 + 0.25, pression * (0.26+0.74*maille));
	float verre = cage ? 0.08 : (toit ? 0.036 : 0.015);
	float densite = (toit ? 0.20 : 0.09) + proximite * 0.58 + pression*0.65;
	float opacite = clamp(verre + 0.10*proximite + 0.20*pression + maille*densite, 0.0, 0.96);
	if (cage) {
		// Socle métallique mouluré au bas des parois de cage, avec doubles filets lumineux du camp.
		float pied = 1.0-smoothstep(0.96,1.01,monde.y);
		float pan_u = abs(monde.x) - abs(monde.z);
		float joint_v = smoothstep(0.0, 0.025, abs(fract(pan_u / 2.56) - 0.5));
		float degrade = 0.84 + 0.30 * smoothstep(0.34, 0.90, monde.y);
		vec3 bas = mix(vec3(0.12,0.19,0.30), vec3(0.50,0.62,0.68) * degrade, smoothstep(0.28,0.33,monde.y));
		// Nervure horizontale sombre et arête supérieure claire.
		bas *= 1.0 - 0.32 * ligne(abs(monde.y - 0.62), 0.018);
		bas += vec3(0.16, 0.20, 0.22) * ligne(abs(monde.y - 0.90), 0.016);
		bas *= 0.80 + 0.20 * joint_v;
		float neons = max(ligne(abs(monde.y-0.05),0.042), ligne(abs(monde.y-0.96),0.030));
		bas = mix(bas, camp * 1.25 + 0.12, neons);
		ALBEDO = mix(ALBEDO, bas, pied);
		opacite = mix(opacite*0.65,1.0,pied);
	}
	ALPHA = masque * opacite;
	if (!cage) {
		// Caméra passée derrière un mur ou le toit : dans Rocket League les mailles grises restent
		// nettes devant la voiture. Seuls la vitre et l'éclat du camp s'effacent.
		float devant = (1.0 - masque) * maille * 0.50 * smoothstep(0.10, 0.45, oeil);
		ALBEDO = mix(ALBEDO, vec3(0.27,0.28,0.27), devant / max(devant + ALPHA, 0.001));
		ALPHA = max(ALPHA, devant);
	}
}
