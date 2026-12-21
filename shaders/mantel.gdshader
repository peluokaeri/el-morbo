// Mantel cuadrillé rojo y blanco, con trama de tela.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/ruido.gdshaderinc"

uniform float tam_cuadro = 0.045;
uniform vec3 color_rojo : source_color = vec3(0.55, 0.05, 0.04);
uniform vec3 color_blanco : source_color = vec3(0.82, 0.78, 0.7);

varying vec3 pos_local;
varying vec3 normal_local;

void vertex() {
	pos_local = VERTEX;
	normal_local = NORMAL;
}

void fragment() {
	// Arriba usa XZ (según la normal del modelo, no la de la cámara); la caída del mantel usa el contorno + altura.
	vec2 p = pos_local.xz;
	if (abs(normal_local.y) < 0.5 || pos_local.y < -0.01) {
		float ang = atan(pos_local.z, pos_local.x);
		p = vec2(ang * length(pos_local.xz), pos_local.y);
	}
	vec2 g = fract(p / (tam_cuadro * 2.0));
	float a = step(0.5, g.x);
	float b = step(0.5, g.y);
	float rojo = (a + b) * 0.5;  // 0 blanco, 0.5 rosado, 1 rojo
	vec3 col = mix(color_blanco, color_rojo, rojo);
	float trama = ruido(p * 900.0) * 0.5 + ruido(p.yx * 700.0) * 0.5;
	col *= 0.9 + 0.12 * trama;
	col *= 0.9 + 0.12 * fbm(p * 4.0);
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
