shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float seed = 0.0;
uniform float opacity = 0.2;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0), MODEL_MATRIX[3]);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	vec4 r = fract(sin(dot(cell, vec2(127.1, 311.7)) + vec4(0.0, 127.1, 311.7, 438.8)) * 43758.5453);
	return mix(mix(r.x, r.y, t.x), mix(r.z, r.w, t.x), t.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 flow = vec2(seed, -TIME * 0.75);
	float detail = noise(p * 3.4 + flow) * 0.62 + noise(p * 9.0 + flow * 1.4) * 0.38;
	float density = (1.0 - smoothstep(0.12, 0.96, length(p))) * smoothstep(0.10, 0.70, detail);
	ALBEDO = mix(vec3(0.20, 0.205, 0.215), vec3(0.46, 0.46, 0.45), detail);
	ALPHA = density * opacity;
}
