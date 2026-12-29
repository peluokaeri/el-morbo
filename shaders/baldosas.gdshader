// Las mismas baldosas, gastadas de verdad: menos contraste, camino pisado, rotas, y mojado en la puerta.
shader_type spatial;
#include "res://shaders/ruido.gdshaderinc"
uniform float tam_baldosa = 0.32;
uniform vec3 color_claro : source_color = vec3(0.56, 0.51, 0.43);
uniform vec3 color_oscuro : source_color = vec3(0.23, 0.2, 0.18);
uniform vec3 color_borde : source_color = vec3(0.4, 0.2, 0.14);
uniform float mojado = 1.0;   // 0 = noche seca
uniform vec3 color_base : source_color = vec3(0.37, 0.33, 0.28);
varying vec3 pos_mundo;
void vertex() { pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float seg(vec2 p, vec2 a, vec2 b) { vec2 d = b - a; return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0)); }
void fragment() {
	vec2 w = pos_mundo.xz;
	vec2 p = w / tam_baldosa;
	vec2 celda = floor(p);
	vec2 f = fract(p);
	float h = hash12(celda + 7.0);
	float h2 = hash12(celda * 1.7 + 31.0);
	vec2 c = abs(f - 0.5);
	float rombo = step(c.x + c.y, 0.32);
	float borde = step(0.42, max(c.x, c.y)) * (1.0 - step(0.47, max(c.x, c.y)));
	float damero = mod(celda.x + celda.y, 2.0);
	vec3 col = mix(color_claro, color_oscuro, damero);
	col = mix(col, mix(color_oscuro, color_claro, damero), rombo);
	col = mix(col, color_borde, borde * 0.7);
	// Por donde se camina: vuelta a la mesa, puerta -> mesa, mesa -> barra
	float n = fbm(w * 2.2);
	float r = length(w);
	float camino = 1.0 - smoothstep(0.25, 0.75, abs(r - 1.95) + (n - 0.5) * 0.5);
	camino = max(camino, 1.0 - smoothstep(0.2, 0.7, seg(w, vec2(4.4, 1.7), vec2(1.6, 0.9)) + (n - 0.5) * 0.5));
	camino = max(camino, 1.0 - smoothstep(0.2, 0.65, abs(w.y + 1.75) + (n - 0.5) * 0.5 + step(2.4, abs(w.x + 1.0)) ));
	float gasto = clamp(camino * 0.6 + smoothstep(0.45, 0.75, fbm(w * 0.9 + 5.0)) * 0.35, 0.0, 0.78);
	col = mix(col, color_base * (0.85 + 0.3 * n), gasto);
	float junta = step(0.485, max(c.x, c.y));
	col = mix(col, vec3(0.1, 0.085, 0.07), junta * 0.8);
	// Baldosas cambiadas, faltantes y rajadas
	if (h > 0.972) { col = vec3(0.24, 0.23, 0.21) * (0.7 + 0.5 * fbm(w * 14.0)); }
	else if (h > 0.945) { col = mix(vec3(0.33, 0.18, 0.12), vec3(0.3, 0.27, 0.22), n) ; }
	float raja = abs((f.x - 0.5) * cos(h2 * 6.28) + (f.y - 0.5) * sin(h2 * 6.28) + (fbm(p * 3.0) - 0.5) * 0.35);
	col *= 1.0 - 0.65 * step(0.86, h2) * (1.0 - smoothstep(0.004, 0.016, raja));
	float mugre = fbm(w * 1.3);
	col *= mix(0.6, 1.08, mugre);
	col = mix(col, vec3(0.1, 0.075, 0.05), smoothstep(0.55, 0.8, fbm(w * 0.6 + 3.0)) * 0.45);
	col *= 0.88 + 0.22 * hash12(celda);
	// Aserrín cerca de la barra
	float aserrin = smoothstep(0.57, 0.72, fbm(w * 3.1 + 20.0)) * (1.0 - smoothstep(0.3, 1.3, abs(w.y + 2.1)));
	col = mix(col, vec3(0.42, 0.3, 0.16) * (0.7 + 0.6 * ruido(w * 160.0)), aserrin * 0.6);
	// Mojado que entra con la gente
	float agua = 1.0 - smoothstep(0.35, 1.25, length((w - vec2(4.0, 1.7)) * vec2(0.6, 1.0)) + (fbm(w * 2.6 + 9.0) - 0.5) * 1.3);
	agua *= mojado;
	col *= 1.0 - 0.45 * agua;
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.42, 0.85, mugre) - gasto * 0.12, 0.05, agua);
	SPECULAR = 0.45;
}
