shader_type spatial;
render_mode cull_disabled;
varying vec3 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float ripples = sin(world_point.x * 4.0 + world_point.z * 2.3 + TIME * 1.1)
		* sin(world_point.z * 4.9 - TIME * 0.7);
	ALBEDO = mix(vec3(0.035, 0.15, 0.14), vec3(0.13, 0.32, 0.27), ripples * 0.2 + 0.5);
	ROUGHNESS = 0.31;
	SPECULAR = 0.55;
}
