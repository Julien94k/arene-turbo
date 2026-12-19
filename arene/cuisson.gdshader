shader_type spatial;
// Profondeur du stade vue du soleil, dessinée une seule fois par ombres.gd.
render_mode unshaded, cull_disabled;
#include "res://arene/commun.gdshaderinc"
#include "res://arene/soleil.gdshaderinc"

uniform bool arbres;
uniform sampler2D feuilles : source_color, filter_linear_mipmap, repeat_disable;
varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (arbres) {
		monde = panneau(MODEL_MATRIX, VERTEX, SOLEIL, 0.0);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(monde, 1.0)).xyz;
		UV = case_feuillage(UV, INSTANCE_CUSTOM);
	}
}

void fragment() {
	if (arbres && texture(feuilles, UV).a < 0.42) discard;
	ALBEDO = vec3(coder_profondeur((vers_soleil * vec4(monde, 1.0)).z), 0.5);
}
