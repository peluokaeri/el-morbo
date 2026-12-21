// Pizarrón de tiza con restos de borrado.
shader_type spatial;
#include "res://shaders/ruido.gdshaderinc"
void fragment() {
	float n = fbm(UV * vec2(12.0, 6.0));
	ALBEDO = vec3(0.09, 0.11, 0.1) + vec3(0.1) * smoothstep(0.5, 0.9, n);
	ROUGHNESS = 0.95;
}
