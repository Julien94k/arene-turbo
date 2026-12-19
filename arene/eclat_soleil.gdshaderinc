// Lumière du soleil avec reflet, comme le rendu standard de Godot, filtrée par `libre`.
varying float brillance;

void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 h = normalize(VIEW + LIGHT);
	float nv = max(dot(NORMAL, VIEW), 0.0001);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	vec3 soleil = LIGHT_COLOR * ATTENUATION * libre * nl;
	float bord = 2.0 * lh * lh * ROUGHNESS - 0.5;
	DIFFUSE_LIGHT += soleil / PI * (1.0 + bord * pow(1.0 - nv, 5.0)) * (1.0 + bord * pow(1.0 - nl, 5.0));
	float a = ROUGHNESS * ROUGHNESS;
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float lobe = a * a / (PI * d * d) * 0.5 / max(mix(2.0 * nl * nv, nl + nv, a), 0.0001);
	vec3 f0 = mix(vec3(0.16 * brillance * brillance), ALBEDO, METALLIC);
	SPECULAR_LIGHT += soleil * lobe * (f0 + (clamp(50.0 * f0.g, METALLIC, 1.0) - f0) * pow(1.0 - lh, 5.0)) * SPECULAR_AMOUNT;
}
