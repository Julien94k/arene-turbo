shader_type spatial;
render_mode unshaded;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 n = normalize(local);
	float bord = 1.0 - clamp(dot(NORMAL,VIEW),0.0,1.0);
	float ruban = sin(atan(n.z,n.x)*3.0 + n.y*7.0);
	float eclat = pow(max(0.0,dot(NORMAL,normalize(vec3(-0.4,0.65,0.72)))),16.0);
	vec3 ambre = mix(vec3(0.76,0.2,0.01),vec3(1.0,0.76,0.05),0.47+0.44*n.y);
	ambre += vec3(1.0,0.55,0.05)*smoothstep(0.55,1.0,ruban)*0.45;
	ALBEDO = mix(ambre,vec3(1.0,0.92,0.52),smoothstep(0.22,0.72,bord)) + eclat;
}
