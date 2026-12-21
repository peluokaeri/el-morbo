// Piso de baldosas calcáreas gastadas (blanco y negro, con borde y mugre).
shader_type spatial;
#include "res://shaders/ruido.gdshaderinc"

uniform float tam_baldosa = 0.32;
uniform vec3 color_claro : source_color = vec3(0.78, 0.74, 0.66);
uniform vec3 color_oscuro : source_color = vec3(0.12, 0.1, 0.09);
uniform vec3 color_borde : source_color = vec3(0.45, 0.16, 0.1);

varying vec3 pos_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = pos_mundo.xz / tam_baldosa;
	vec2 celda = floor(p);
	vec2 f = fract(p);
	// Dibujo dentro de cada baldosa: rombo central + borde de color
	vec2 c = abs(f - 0.5);
	float rombo = step(c.x + c.y, 0.32);
	float borde = step(0.42, max(c.x, c.y)) * (1.0 - step(0.47, max(c.x, c.y)));
	float damero = mod(celda.x + celda.y, 2.0);
	vec3 col = mix(color_claro, color_oscuro, damero);
	col = mix(col, mix(color_oscuro, color_claro, damero), rombo);
	col = mix(col, color_borde, borde * 0.8);
	// Junta
	float junta = step(0.485, max(c.x, c.y));
	col = mix(col, vec3(0.2, 0.18, 0.15), junta);
	// Desgaste y mugre
	float mugre = fbm(pos_mundo.xz * 1.3);
	float manchas = smoothstep(0.55, 0.8, fbm(pos_mundo.xz * 0.4 + 3.0));
	col *= mix(0.75, 1.05, mugre);
	col = mix(col, col * vec3(0.55, 0.45, 0.35), manchas * 0.6);
	col *= 0.92 + 0.16 * hash12(celda);
	ALBEDO = col;
	ROUGHNESS = mix(0.35, 0.85, mugre + junta);
	SPECULAR = 0.4;
}
