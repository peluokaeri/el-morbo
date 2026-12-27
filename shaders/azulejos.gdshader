shader_type spatial;
#include "res://shaders/ruido.gdshaderinc"
varying vec3 pl;
void vertex() { pl = VERTEX; }
void fragment() {
	vec2 p = pl.xy / 0.15;
	vec2 id = floor(p); vec2 f = abs(fract(p) - 0.5);
	float h = hash12(id + 3.0);
	float guarda = step(abs(id.y - 4.0), 0.5);
	vec3 col = mix(vec3(0.6, 0.62, 0.54), vec3(0.1, 0.27, 0.22), guarda);
	col *= 0.8 + 0.25 * h;
	float craq = 1.0 - smoothstep(0.0, 0.03, abs(ruido(pl.xy * 38.0) - 0.5));
	col *= 1.0 - craq * 0.16 * step(0.4, h);
	float junta = step(0.465, max(f.x, f.y));
	float rugoso = 0.18;
	if (h > 0.955) { col = vec3(0.3, 0.26, 0.21) * (0.7 + 0.5 * fbm(pl.xy * 30.0)); rugoso = 0.95; }
	col = mix(col, vec3(0.16, 0.13, 0.1), junta);
	float grasa = fbm(pl.xy * vec2(3.0, 1.2));
	col = mix(col, col * vec3(0.72, 0.55, 0.32), smoothstep(0.35, 0.75, grasa) * 0.8);
	ALBEDO = col;
	ROUGHNESS = rugoso + junta * 0.6 + 0.25 * grasa;
	SPECULAR = 0.6;
}
