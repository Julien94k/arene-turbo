shader_type spatial;
// Pièces de la voiture hors laque. COLOR : teinte et métal. UV : rugosité et part lumineuse.
render_mode cull_disabled;
#include "res://arene/soleil.gdshaderinc"
#include "res://arene/eclat_soleil.gdshaderinc"

uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 monde;
varying vec3 local;

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// Taches douces de quelques centimètres.
float usure(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x), mix(hasard(i + vec2(0.0, 1.0)), hasard(i + 1.0), f.x), f.y);
}

void vertex() {
	local = VERTEX;
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = COLOR.a;
	ROUGHNESS = UV.x;
	EMISSION = COLOR.rgb * UV.y;
	if (COLOR.a > 0.905) { // acier nu du dessous : il renvoie le ciel, les arbres ou l'herbe
		vec3 r = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, normalize(NORMAL));
		float el = degrees(asin(clamp(r.y, -1.0, 1.0)));
		vec3 ciel = textureLod(panorama, vec2(atan(r.x, -r.z) / TAU, clamp((85.0 - el) / 90.0, 0.0, 1.0)), 4.0).rgb;
		ciel = mix(ciel, vec3(0.17, 0.20, 0.14), smoothstep(2.0, -12.0, el));
		ciel = mix(vec3(dot(ciel, vec3(0.33))), ciel, 0.72);
		ciel *= 0.78 + 0.28 * usure(local.xz * vec2(34.0, 9.0)) + 0.16 * usure(local.xz * 95.0);
		EMISSION += ciel * COLOR.rgb * mix(0.5, 1.15, smoothstep(0.93, 1.0, COLOR.a));
	}
	brillance = 0.5;
	libre = soleil_recu(ombre_fixe(monde, SOLEIL), ombre_balle(monde));
}
