// Pared de revoque pintada, con manchas de humedad abajo y humo de cigarrillo arriba.
shader_type spatial;
#include "res://shaders/ruido.gdshaderinc"

uniform vec3 color_pintura : source_color = vec3(0.78, 0.62, 0.4);
uniform vec3 color_humedad : source_color = vec3(0.45, 0.36, 0.25);

varying vec3 pos_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(pos_mundo.x + pos_mundo.z, pos_mundo.y);
	float n = fbm(p * 2.5);
	float grano = ruido(p * 90.0);
	vec3 col = color_pintura * (0.88 + 0.18 * n) * (0.96 + 0.06 * grano);
	float humedad = smoothstep(0.35, 0.7, fbm(p * vec2(0.8, 1.6)) + (1.6 - pos_mundo.y) * 0.35);
	col = mix(col, color_humedad, humedad * 0.55);
	float humo = smoothstep(2.0, 3.2, pos_mundo.y) * (0.6 + 0.4 * n);
	col *= 1.0 - humo * 0.45;
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
