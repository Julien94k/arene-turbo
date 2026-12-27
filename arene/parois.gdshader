shader_type spatial;
// Pièces du stade : couleur par sommet, patine, reflet du ciel. COLOR.a règle le poli.
// UV.x : 0 métal, 1 lumineux, 2 bannière, 3 dalles et prairie.
render_mode cull_disabled, specular_disabled;
#include "res://arene/commun.gdshaderinc"
#include "res://arene/soleil.gdshaderinc"
#include "res://arene/mat_soleil.gdshaderinc"

uniform sampler2D metal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D herbe : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D images : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 voiture;
uniform bool masquer;
varying vec3 monde;
varying flat float genre;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	genre = UV.x;
}

void fragment() {
	float vue = distance(monde, CAMERA_POSITION_WORLD);
	if (masquer && dot(monde - voiture, normalize(CAMERA_POSITION_WORLD - voiture)) > -0.06
			&& vue < distance(voiture, CAMERA_POSITION_WORLD) + 0.7) {
		discard;
	}
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 oeil = (CAMERA_POSITION_WORLD - monde) / vue;
	if (dot(n, oeil) < 0.0) n = -n;
	vec3 m = abs(n);
	vec2 plan = m.y > 0.6 ? monde.xz : vec2(m.x > m.z ? monde.z : monde.x, monde.y);
	vec3 base = COLOR.rgb;
	float poli = COLOR.a;
	vec3 lumiere = vec3(0.0);
	if (genre < 0.5) {
		vec3 t = texture(metal, plan / 2.9).rgb;
		base *= 0.80 + 0.24 * t.r + 0.14 * (t.b - 0.5);
		vec3 r = reflect(-oeil, n);
		vec3 ciel = mix(srgb(84.0, 108.0, 72.0), srgb(184.0, 224.0, 232.0), smoothstep(-0.10, 0.08, r.y));
		ciel = mix(ciel, srgb(50.0, 110.0, 146.0), smoothstep(0.12, 0.75, r.y));
		float f = pow(1.0 - clamp(dot(n, oeil), 0.0, 1.0), 2.8);
		lumiere = ciel * poli * (0.18 + 0.38 * f) + vec3(1.0, 0.94, 0.80) * poli * pow(max(0.0, dot(r, normalize(vec3(0.57, 0.77, -0.30)))), 24.0);
	} else if (genre < 1.5) {
		lumiere = base * 0.70;
		base *= 0.55;
	} else if (genre < 2.5) {
		base = texture(images, UV2).rgb * 1.02;
		lumiere = base * 0.22;
	} else {
		// Dalles hexagonales au pied du mur, puis prairie.
		vec3 t = texture(metal, monde.xz / 11.0).rgb;
		vec3 g = texture(herbe, monde.xz / 5.3).rgb;
		vec3 g2 = texture(metal, monde.xz / 61.0).rgb;
		vec3 pierre = srgb(206.0, 214.0, 210.0) * (0.48 + 0.62 * t.r) * mix(0.38, 1.0, t.g);
		vec3 pre = mix(srgb(68.0, 88.0, 42.0), srgb(144.0, 154.0, 82.0), clamp(0.6 * g.r + 0.9 * g2.r - 0.2, 0.0, 1.0));
		base = mix(pierre, pre, smoothstep(0.35, 0.65, COLOR.r + 0.5 * (g.g - 0.5)));
	}
	float brume = 0.52 * smoothstep(52.0, 240.0, vue);
	ALBEDO = base * (1.0 - brume);
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	// Les faces à l'ombre d'elles-mêmes n'ont rien à lire.
	libre = dot(n, SOLEIL) > 0.0 ? soleil_recu(ombre_fixe(monde, n), ombre_balle(monde)) : 0.0;
	EMISSION = lumiere * (1.0 - brume) + srgb(174.0, 214.0, 222.0) * brume * 0.85;
}
