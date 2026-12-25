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
	float maille = ligne(d, cage ? 0.016 : 0.028) * (1.0 - smoothstep(0.07, 0.32, fwidth(d)));
	float proximite = 1.0 - smoothstep(3.0, 21.0, oeil);
	float ecart_auto = distance(monde, voiture);
	float ecart_balle = distance(monde, balle);
	float pression = max(1.0-smoothstep(0.3, 3.2, ecart_auto), 1.0-smoothstep(0.9, 3.6, ecart_balle));
	vec3 camp = mix(vec3(1.0,0.51,0.13),vec3(0.12,0.64,1.0),smoothstep(-2.0,2.0,monde.z));
	vec3 fond = cage ? vec3(0.20,0.27,0.26) + camp*0.06 : vec3(0.05,0.11,0.18);
	vec3 corde = mix(vec3(0.05,0.07,0.08), vec3(0.26,0.29,0.23), proximite);
	ALBEDO = mix(mix(fond, corde, maille), camp + 0.25, pression * (0.18+0.82*maille));
	float verre = cage ? 0.07 : (toit ? 0.036 : 0.012);
	float densite = (toit ? 0.18 : 0.07) + proximite * 0.52 + pression*0.6;
	float opacite = clamp(verre + 0.09*proximite + 0.16*pression + maille*densite, 0.0, 0.96);
	if (cage) {
		// Socle de tôle claire au bas des parois, la vitre du dessus reste presque invisible.
		float pied = 1.0-smoothstep(0.95,1.0,monde.y);
		vec3 bas = mix(vec3(0.10,0.17,0.28), vec3(0.44,0.55,0.60), smoothstep(0.30,0.34,monde.y));
		bas = mix(bas, camp, ligne(abs(monde.y-0.04),0.035));
		bas = mix(bas, camp, ligne(abs(monde.y-0.95),0.025));
		bas *= 0.80 + 0.20*smoothstep(0.0,0.03,abs(fract((abs(monde.x)-abs(monde.z))/2.56)-0.5));
		ALBEDO = mix(ALBEDO, bas, pied);
		opacite = mix(opacite*0.6,1.0,pied);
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
