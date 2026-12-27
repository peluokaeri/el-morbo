// Revoque con humedad que sube, chorreaduras y pedazos caídos que dejan ver el ladrillo.
shader_type spatial;
#include "res://shaders/ruido.gdshaderinc"
uniform vec3 color_pintura : source_color = vec3(0.7, 0.62, 0.47);
uniform vec3 color_humedad : source_color = vec3(0.34, 0.31, 0.22);
varying vec3 pos_mundo;
void vertex() { pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = vec2(pos_mundo.x + pos_mundo.z, pos_mundo.y);
	float n = fbm(p * 2.5);
	vec3 col = color_pintura * (0.84 + 0.26 * n) * (0.95 + 0.08 * ruido(p * 90.0));
	float sube = smoothstep(0.42, 0.62, fbm(p * vec2(0.9, 1.3) + 4.0) + (1.45 - p.y) * 0.3);
	col = mix(col, color_humedad, sube * 0.6);
	float filo = smoothstep(0.42, 0.47, fbm(p * vec2(0.9, 1.3) + 4.0) + (1.45 - p.y) * 0.3) - smoothstep(0.47, 0.54, fbm(p * vec2(0.9, 1.3) + 4.0) + (1.45 - p.y) * 0.3);
	col *= 1.0 - 0.28 * filo;
	float chorro = smoothstep(0.62, 0.8, ruido(vec2(p.x * 7.0, p.y * 0.35))) * smoothstep(1.6, 3.2, p.y);
	col = mix(col, vec3(0.24, 0.17, 0.09), chorro * 0.4);
	col *= 1.0 - smoothstep(2.1, 3.3, p.y) * (0.35 + 0.35 * n);
	// Revoque caído
	float falta = fbm(p * vec2(1.1, 1.5) + 41.0) + 0.08 * ruido(p * 22.0);
	float hueco = smoothstep(0.735, 0.745, falta + smoothstep(2.0, 1.2, p.y) * 0.09);
	float orilla = smoothstep(0.71, 0.74, falta + smoothstep(2.0, 1.2, p.y) * 0.09);
	vec2 l = p / vec2(0.24, 0.075);
	l.x += 0.5 * mod(floor(l.y), 2.0);
	vec2 fl = abs(fract(l) - 0.5);
	float junta = max(step(0.47, fl.x), step(0.42, fl.y));
	vec3 ladrillo = mix(vec3(0.33, 0.13, 0.075) * (0.7 + 0.6 * hash12(floor(l))), vec3(0.32, 0.28, 0.23), junta) * (0.75 + 0.4 * ruido(p * 50.0));
	col = mix(col, vec3(0.62, 0.57, 0.48), orilla * 0.55);
	col = mix(col, ladrillo, hueco);
	ALBEDO = col;
	ROUGHNESS = 0.92 - sube * 0.25;
}
