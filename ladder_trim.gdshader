shader_type spatial;

uniform float top_height;
uniform vec4 steel : source_color;
varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	if (height > top_height) {
		discard;
	}
	ALBEDO = steel.rgb;
	ROUGHNESS = 0.5;
	METALLIC = 0.6;
}
