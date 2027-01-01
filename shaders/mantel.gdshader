// El mismo mantel con uso: dobleces, aureolas de vaso, vino volcado, aceite y migas.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/ruido.gdshaderinc"
uniform float tam_cuadro = 0.045;
uniform vec3 color_rojo : source_color = vec3(0.45, 0.055, 0.045);
uniform vec3 color_blanco : source_color = vec3(0.66, 0.62, 0.54);
varying vec3 pos_local; varying vec3 normal_local;
void vertex() { pos_local = VERTEX; normal_local = NORMAL; }
void fragment() {
	vec2 p = pos_local.xz; bool arriba = true;
	if (abs(normal_local.y) < 0.5 || pos_local.y < -0.01) { float ang = atan(pos_local.z, pos_local.x); p = vec2(ang * length(pos_local.xz), pos_local.y); arriba = false; }
	vec2 g = fract(p / (tam_cuadro * 2.0));
	float rojo = (step(0.5, g.x) + step(0.5, g.y)) * 0.5;
	vec3 col = mix(color_blanco, color_rojo, rojo);
	col *= 0.9 + 0.12 * (ruido(p * 900.0) * 0.5 + ruido(p.yx * 700.0) * 0.5);
	float lav = fbm(p * 4.0);
	col = mix(col, vec3(0.5, 0.36, 0.28), 0.1 + 0.14 * lav);
	if (arriba) {
		float dob = exp(-abs(p.x - 0.02) * 90.0) + exp(-abs(p.y + 0.03) * 90.0) + 0.7 * exp(-abs(p.x - 0.55) * 90.0) + 0.7 * exp(-abs(p.x + 0.52) * 90.0);
		col *= 1.0 - 0.16 * dob;
		for (int i = 0; i < 9; i++) {
			float fi = float(i);
			float a = fi * 2.4; float r = 0.3 + 0.42 * hash12(vec2(fi, 3.0));
			vec2 d = p - vec2(cos(a), sin(a)) * r;
			float w = 0.0035 + 0.002 * ruido(d * 60.0);
			float anillo = exp(-pow((length(d) - 0.034) / w, 2.0)) * smoothstep(0.25, 0.6, ruido(d * 25.0 + fi));
			col = mix(col, vec3(0.17, 0.025, 0.05), anillo * 0.75);
		}
		vec2 v = p - vec2(0.42, 0.3);
		float vino = smoothstep(0.15, 0.13, length(v) + (fbm(p * 9.0) - 0.5) * 0.13);
		float vborde = vino - smoothstep(0.135, 0.105, length(v) + (fbm(p * 9.0) - 0.5) * 0.13);
		col = mix(col, col * vec3(0.55, 0.22, 0.32), vino * 0.75); col *= 1.0 - vborde * 0.35;
		float aceite = smoothstep(0.24, 0.12, length(p - vec2(-0.42, -0.03)) + (fbm(p * 6.0 + 3.0) - 0.5) * 0.2);
		col *= 1.0 - aceite * vec3(0.18, 0.24, 0.42);
		// Migas: redonditas, cada una de su tamaño y corrida de lugar (en la grilla se veían como cuadraditos)
		vec2 cel = floor(p * 170.0); float h = hash12(cel);
		vec2 corr = vec2(hash12(cel + 7.3), hash12(cel + 31.7)) - 0.5;
		float lado = length((fract(p * 170.0) - 0.5 - corr * 0.45) * vec2(1.0, 0.75 + 0.6 * h));
		float miga = step(0.968, h) * smoothstep(0.5, 0.62, fbm(p * 5.0 + 11.0)) * (1.0 - smoothstep(0.10, 0.27, lado));
		col = mix(col, vec3(0.62, 0.42, 0.2), miga * 0.9);
	}
	ALBEDO = col; ROUGHNESS = 0.92;
}
