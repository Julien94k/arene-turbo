// Lumière du soleil sans reflet, filtrée par `libre`.
void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * libre * LIGHT_COLOR / PI;
}
