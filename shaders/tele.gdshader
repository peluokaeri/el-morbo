// Tele vieja pasando un partido: cancha, jugadores que se mueven y líneas de barrido.
shader_type spatial;
#include "res://shaders/ruido.gdshaderinc"
void fragment() {
	vec2 uv = UV;
	float t = TIME;
	vec3 cancha = mix(vec3(0.15, 0.35, 0.15), vec3(0.2, 0.42, 0.18), step(0.5, fract(uv.x * 6.0 + t * 0.05)));
	float linea = step(abs(uv.x - 0.5), 0.004) + step(abs(length((uv - 0.5) * vec2(1.6, 1.0)) - 0.15), 0.004);
	vec3 col = mix(cancha, vec3(0.85), clamp(linea, 0.0, 1.0));
	for (int i = 0; i < 8; i++) {
		float fi = float(i);
		vec2 j = vec2(0.5 + 0.35 * sin(t * 0.3 + fi * 1.7), 0.5 + 0.3 * cos(t * 0.23 + fi * 2.3));
		float d = length((uv - j) * vec2(1.6, 1.0));
		col = mix(col, i < 4 ? vec3(0.7, 0.8, 1.0) : vec3(0.9, 0.3, 0.2), step(d, 0.018));
	}
	col *= 0.85 + 0.15 * sin(uv.y * 300.0 + t * 20.0);
	col += (hash12(uv * 200.0 + t) - 0.5) * 0.12;
	vec2 v = uv - 0.5;
	col *= 1.0 - dot(v, v) * 1.6;
	ALBEDO = vec3(0.0);
	EMISSION = col * 1.6;
}
