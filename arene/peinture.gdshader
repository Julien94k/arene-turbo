shader_type spatial;
// Laque et vitres : lumière du soleil, ombres reçues et reflet du panorama.
render_mode cull_disabled;
#include "res://arene/soleil.gdshaderinc"
#include "res://arene/eclat_soleil.gdshaderinc"
#include "res://arene/stickers.gdshaderinc"

uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_enable;
uniform bool est_vitre = false;
uniform vec4 equipe : source_color = vec4(0.0); // alpha 1 : voiture d'un bot, peinte à la couleur de son camp
// Personnalisation du garage (garage.gd).
uniform int sticker_id = 1;
uniform vec3 principal : source_color = vec3(0.0);
uniform vec3 accent : source_color = vec3(1.0);
varying vec3 local;
varying vec3 normale;
varying float dessous;
varying vec3 monde;

void vertex() {
	local = VERTEX;
	normale = NORMAL;
	dessous = smoothstep(-0.35, -0.8, NORMAL.y);
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float face = clamp(dot(n, VIEW), 0.0, 1.0);
	float f = pow(1.0 - face, 4.0);
	vec3 r = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n);
	float el = degrees(asin(clamp(r.y, -1.0, 1.0)));
	vec3 ciel = textureLod(panorama, vec2(atan(r.x, -r.z) / TAU, clamp((85.0 - el) / 90.0, 0.0, 1.0)), est_vitre ? 3.0 : 4.5).rgb;
	ciel = mix(ciel, vec3(0.26, 0.30, 0.19), smoothstep(2.0, -5.0, el));
	vec3 ton = vec3(0.055, 0.055, 0.075);
	float lueur = 0.0;
	if (!est_vitre) {
		bool bot = equipe.a > 0.5;
		vec4 s = sticker(bot ? 1 : sticker_id, local, normalize(normale), bot ? vec3(0.90) : principal, bot ? equipe.rgb : accent, TIME);
		ton = s.rgb;
		lueur = s.a;
	}
	// Les creux du bas de caisse reçoivent peu de ciel.
	float abri = 0.55 + 0.45 * smoothstep(-0.34, -0.12, local.y);
	abri *= 1.0 - 0.75 * dessous;
	ALBEDO = ton * abri;
	METALLIC = 0.0;
	SPECULAR = 0.5;
	brillance = 0.5;
	libre = soleil_recu(ombre_fixe(monde, SOLEIL), ombre_balle(monde));
	ROUGHNESS = est_vitre ? 0.06 : 0.28;
	EMISSION = ciel * abri * (est_vitre ? 0.06 + 0.45 * f : 0.020 + 0.26 * f) + ton * lueur * 0.8;
}
