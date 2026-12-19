shader_type canvas_item;
// Vignette d'un sticker dans le garage : le capot vu de dessus, nez vers le bas, aux couleurs choisies.
#include "res://arene/stickers.gdshaderinc"
uniform int sticker_id = 0;
uniform vec3 principal : source_color;
uniform vec3 accent : source_color;

void fragment() {
	vec4 s = sticker(sticker_id, vec3((UV.x - 0.5) * 0.60, -0.03, mix(0.06, -0.64, UV.y)), vec3(0.0, 1.0, 0.0), principal, accent, TIME);
	vec3 c = s.rgb * (1.0 + s.a);
	c *= 1.12 - 0.35 * length(UV - vec2(0.45, 0.25));
	COLOR = vec4(clamp(c, 0.0, 1.0), COLOR.a);
}
