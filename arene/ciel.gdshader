shader_type sky;

uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_enable;

void sky() {
	vec3 d = EYEDIR;
	float az = atan(d.x, -d.z) / TAU;
	float el = degrees(asin(clamp(d.y, -1.0, 1.0)));
	// Niveau fixe : la couture de l'azimut ne laisse pas de trait.
	COLOR = textureLod(panorama, vec2(az, clamp((85.0 - el) / 90.0, 0.001, 0.999)), AT_CUBEMAP_PASS ? 3.0 : 0.35).rgb;
}
