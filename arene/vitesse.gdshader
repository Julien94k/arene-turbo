shader_type canvas_item;

uniform float intensite;
uniform float passage;
uniform vec2 direction;
uniform float temps;

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.51)) * 2.0;
	float bord = smoothstep(0.70, 1.12, length(p));
	vec2 rayon = p - direction * vec2(0.85, 1.15);
	float angle = atan(rayon.y, rayon.x + 0.00001);
	float case_angle = (angle / TAU + 0.5) * 92.0;
	float alea = fract(sin(floor(case_angle) * 127.1) * 43758.5);
	float phase = fract(length(rayon) * 0.83 - temps * (1.4 + alea) + alea * 8.0);
	float fuseau = smoothstep(0.70, 0.93, phase) * (1.0 - smoothstep(0.93, 1.0, phase));
	float trait = 1.0 - smoothstep(0.01, 0.08, abs(fract(case_angle) - 0.5));
	float impulsion = sin(passage * PI) * passage;
	float vent = trait * fuseau * step(0.50, alea) * (0.085 * intensite + 0.38 * impulsion);
	COLOR = vec4(0.72, 0.91, 1.0, bord * (vent + 0.045 * impulsion));
}
