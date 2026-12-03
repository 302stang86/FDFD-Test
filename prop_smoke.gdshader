shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform float seed = 0.0;
uniform float opacity = 0.2;
uniform float age = 0.0;
uniform vec3 tint : source_color = vec3(0.46, 0.46, 0.45);
uniform vec3 shade : source_color = vec3(0.16, 0.16, 0.17);
uniform vec3 glow : source_color = vec3(1.0, 0.4, 0.1);
uniform float glow_strength = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0), MODEL_MATRIX[3]);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), t.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), t.x), t.y);
}

float fbm(vec2 p) {
	float total = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 4; i++) {
		total += noise(p) * amplitude;
		p = p * 2.07 + vec2(11.3, 5.7);
		amplitude *= 0.5;
	}
	return total;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// slow spin so stacked puffs never look alike
	float angle = seed + age * 1.4;
	p = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * p;
	vec2 flow = vec2(seed * 0.37, -TIME * 0.35 - age * 2.0);
	vec2 warp = vec2(fbm(p * 1.6 + flow), fbm(p * 1.6 + flow + 7.1)) - 0.5;
	float billow = fbm(p * 2.2 + warp * 1.7 + flow);
	// billowy edge: the cloud boundary is pushed in and out by the noise
	float edge = length(p) + (billow - 0.5) * 0.95;
	float density = 1.0 - smoothstep(0.18, 1.0, edge);
	density *= 0.55 + 0.75 * billow;
	// lit top-left, shadowed bottom-right, plus light from the fire below
	float lit = clamp(0.5 + dot(normalize(p + 1e-4), normalize(vec2(-0.45, -0.85))) * 0.5 * (1.0 - density * 0.35), 0.0, 1.0);
	vec3 color = mix(shade, tint, clamp(lit * 0.75 + billow * 0.45, 0.0, 1.0));
	float below = clamp(p.y * 0.5 + 0.5, 0.0, 1.0);
	color += glow * glow_strength * (1.0 - age) * below * (0.35 + billow * 0.65);
	ALBEDO = color;
	ALPHA = clamp(density * opacity, 0.0, 1.0);
}
