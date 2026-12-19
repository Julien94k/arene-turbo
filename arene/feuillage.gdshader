shader_type spatial;
// Arbres et buissons tournés vers l'œil. INSTANCE_CUSTOM : image, teinte, inclinaison.
render_mode unshaded, cull_disabled;
#include "res://arene/commun.gdshaderinc"

uniform sampler2D feuilles : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 voiture;
uniform bool masquer;
varying vec3 monde;
varying flat vec4 reglage;

void vertex() {
	vec3 pied = MODEL_MATRIX[3].xyz;
	float souffle = 0.012 * sin(TIME * 0.9 + pied.x * 0.7 + pied.z) * VERTEX.y * VERTEX.y;
	monde = panneau(MODEL_MATRIX, VERTEX, INV_VIEW_MATRIX[3].xyz - pied, souffle);
	reglage = INSTANCE_CUSTOM;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(monde, 1.0)).xyz;
	UV = case_feuillage(UV, reglage);
}

void fragment() {
	float vue = distance(monde, CAMERA_POSITION_WORLD);
	if (masquer && dot(monde - voiture, normalize(CAMERA_POSITION_WORLD - voiture)) > -0.06
			&& vue < distance(voiture, CAMERA_POSITION_WORLD) + 0.7) {
		discard;
	}
	vec4 t = texture(feuilles, UV);
	// Compenser l'amincissement des feuilles dans les réductions.
	float a = (t.a - 0.42) / max(fwidth(t.a), 0.0001) + 0.5;
	if (a < 0.5) discard;
	float brume = 0.45 * smoothstep(50.0, 230.0, vue);
	ALBEDO = mix(t.rgb * mix(vec3(0.92, 0.98, 0.84), vec3(1.16, 1.06, 0.92), reglage.y), srgb(168.0, 200.0, 190.0), brume);
}
