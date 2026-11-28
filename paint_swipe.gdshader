shader_type canvas_item;

uniform vec4 base_color : source_color = vec4(0.09, 0.12, 0.20, 0.90);
uniform vec4 streak_color : source_color = vec4(0.96, 0.62, 0.04, 1.0);
uniform float hover_progress : hint_range(0.0, 1.0) = 0.0;
uniform bool keyboard_focus = false;
uniform float seed : hint_range(0.0, 100.0) = 1.0;

float brush_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float brush_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 offset = fract(p);
	vec2 weight = offset * offset * (3.0 - 2.0 * offset);
	return mix(
		mix(brush_hash(cell), brush_hash(cell + vec2(1.0, 0.0)), weight.x),
		mix(brush_hash(cell + vec2(0.0, 1.0)), brush_hash(cell + vec2(1.0)), weight.x),
		weight.y
	);
}

void fragment() {
	vec2 uv = UV;
	float bristle = brush_noise(vec2(uv.x * 4.0 + seed, uv.y * 38.0 + seed));
	float end_grain = brush_noise(vec2(uv.y * 14.0 + seed, seed));
	float left = uv.x - (end_grain * 0.065 + bristle * 0.035);
	float right = (1.0 - end_grain * 0.095 - bristle * 0.055) - uv.x;
	float top = uv.y - brush_noise(vec2(uv.x * 12.0, seed)) * 0.06;
	float bottom = (1.0 - brush_noise(vec2(uv.x * 12.0, seed + 5.0)) * 0.06) - uv.y;
	float edge = min(min(left, right), min(top, bottom));
	float soften = max(fwidth(edge), 0.001);
	float mask = smoothstep(-soften, soften, edge);

	float swipe_edge = hover_progress * 1.24 - bristle * 0.18;
	float paint = 1.0 - smoothstep(swipe_edge - 0.05, swipe_edge, uv.x);
	vec4 stroke = mix(base_color, streak_color, paint);
	stroke.rgb += bristle * mix(0.04, 0.08, paint);
	if (keyboard_focus) {
		float rim = 1.0 - smoothstep(soften, 2.0 * soften, edge);
		stroke.rgb = mix(stroke.rgb, vec3(1.0, 0.96, 0.82), rim);
	}
	COLOR = vec4(stroke.rgb, stroke.a * mask);
}
