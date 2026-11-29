shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform bool flare = false;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	float h = 1.0 - UV.y;
	float sway = sin(h * 8.0 + TIME * 7.5) * h * 0.13;
	float x = UV.x - 0.5 + sway;
	float tongues = sin(UV.x * 30.0 + TIME * 9.0 - h * 19.0) * 0.09;
	float edge = abs(x) / max(0.08, 0.5 - h * 0.46);
	float mask = 1.0 - smoothstep(0.30, 1.0, edge + h * 0.25 + tongues);
	float envelope = smoothstep(0.0, 0.09, h) * (1.0 - smoothstep(0.42, 1.0, h + tongues));
	vec3 glow = flare ? vec3(1.0, 0.032, 0.009) : vec3(1.0, 0.21, 0.023);
	vec3 core = flare ? vec3(1.0, 0.79, 0.59) : vec3(1.0, 0.89, 0.56);
	float heat = clamp(mask * (1.0 - h) * 1.3, 0.0, 1.0);
	ALBEDO = mix(glow, core, heat);
	ALPHA = mask * envelope * (0.83 + 0.13 * sin(TIME * 15.0 + h * 4.0));
}
