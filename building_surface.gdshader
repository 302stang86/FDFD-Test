shader_type spatial;
render_mode cull_disabled;

uniform int surface_style = 0;
uniform vec4 surface_color : source_color = vec4(1.0);

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 normal = normalize(world_normal);
	vec3 axis = abs(normal);
	// Give perpendicular walls distinct values even under flat ambient light.
	float face = 1.0 - 0.22 * axis.x - 0.16 * max(-normal.y, 0.0);
	vec2 panel_uv = axis.y > 0.65 ? world_position.xz
		: vec2(dot(world_position.xz, normalize(vec2(-normal.z, normal.x))), world_position.y);
	vec2 panel_size = axis.y > 0.65 ? vec2(1.6) : vec2(1.8, 0.62);
	if (surface_style == 1) { panel_size = vec2(.32,.13); panel_uv.x += mod(floor(panel_uv.y/.13),2.0)*.16; }
	if (surface_style == 2) { panel_size = vec2(8.0); }
	if (surface_style == 3) { panel_size = vec2(.18,4.0); }
	if (surface_style == 4) { panel_size = vec2(.30); }
	vec2 tile = panel_uv / panel_size;
	vec2 edge = min(fract(tile), 1.0 - fract(tile)) * panel_size;
	float seam = smoothstep(0.007, 0.025 + length(fwidth(panel_uv)), min(edge.x, edge.y));
	float variation = fract(sin(dot(floor(tile), vec2(12.9898, 78.233))) * 43758.5453);
	float surface_detail = mix(0.77, 0.96 + 0.08 * variation, seam);
	if (surface_style == 1) { surface_detail = mix(1.25, .86 + .18*variation, seam); }
	if (surface_style == 2) { surface_detail = .98; }
	if (surface_style == 3) { surface_detail *= .92 + .08*sin(panel_uv.x*145.0 + sin(panel_uv.y*4.0)); }
	// Original world-space weathering adds mottling and subtle plaster grain.
	float mottling = sin(panel_uv.x * 3.7 + sin(panel_uv.y * 2.9)) * sin(panel_uv.y * 4.1 + panel_uv.x * 0.7);
	float grain = fract(sin(dot(floor(panel_uv * 105.0), vec2(127.1, 311.7))) * 43758.5453);
	float dust = mix(0.91, 1.05, grain) * (0.96 + mottling * 0.045);
	ALBEDO = surface_color.rgb * face * surface_detail * dust;
	ROUGHNESS = 0.91;
}
