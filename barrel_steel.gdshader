shader_type spatial;
render_mode cull_disabled;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX + vec3(0.0, MODEL_MATRIX[3].y, 0.0);
}

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(36.1, 63.7, 84.4))) * 43758.54);
}

void fragment() {
	vec3 p = local_position * vec3(38.0, 78.0, 38.0);
	float grain = hash(floor(p));
	float pit = hash(floor(p * 0.27)) * 0.72 + grain * 0.28;
	float rust = smoothstep(0.48, 0.82, pit + 0.09 * sin(p.x * 0.6 + p.z));
	vec3 paint = mix(vec3(0.13, 0.17, 0.17), vec3(0.25, 0.105, 0.043), rust);
	float soot = smoothstep(0.40, 0.88, local_position.y);
	ALBEDO = mix(paint * mix(0.76, 1.15, grain), vec3(0.042, 0.033, 0.027), soot * 0.82);
	METALLIC = mix(0.63, 0.18, rust);
	ROUGHNESS = mix(0.46, 0.91, max(rust, soot));
}
