shader_type canvas_item;
// Ombres du stade sur la pelouse, vues de dessus. Adoucies puis réduites par mipmaps.
uniform sampler2D profondeur : filter_nearest, repeat_disable;
uniform mat4 vers_soleil;
uniform vec2 etendue;

void fragment() {
	vec2 p = (UV - 0.5) * etendue;
	vec3 q = (vers_soleil * vec4(p.x, 0.03, p.y, 1.0)).xyz;
	vec2 t = q.xy * vec2(textureSize(profondeur, 0)) - 0.5;
	ivec2 b = ivec2(floor(t));
	vec2 f = fract(t);
	float total = 0.0;
	for (int j = -1; j < 3; j++) {
		for (int i = -1; i < 3; i++) {
			vec2 c = (texelFetch(profondeur, b + ivec2(i, j), 0).rg - 0.3) / 0.6;
			vec2 w = max(vec2(0.0), 1.0 - abs(vec2(float(i), float(j)) - f) * 0.5);
			total += w.x * w.y * step(q.z - 0.0002, (floor(c.x * 64.0 + 0.5) + c.y) / 64.0);
		}
	}
	COLOR = vec4(vec3(total * 0.25), 1.0);
}
