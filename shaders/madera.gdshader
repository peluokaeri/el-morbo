// Madera con veta. Usa coordenadas del objeto para que la veta siga la pieza.
shader_type spatial;
#include "res://shaders/ruido.gdshaderinc"

uniform vec3 color_base : source_color = vec3(0.36, 0.19, 0.09);
uniform vec3 color_veta : source_color = vec3(0.2, 0.09, 0.04);
uniform float escala = 1.0;
uniform float brillo = 0.45; // menos = más lustrada
uniform int eje = 0;         // 0: veta a lo largo de X, 1: Y, 2: Z
uniform float semilla = 0.0;
uniform bool juntada = false; // varias piezas en una malla (Geo.juntar): la posición de cada una viene en CUSTOM0

varying vec3 pos_local;

void vertex() {
	pos_local = (juntada ? CUSTOM0.xyz : VERTEX) * escala + semilla;
}

void fragment() {
	vec3 p = pos_local;
	vec2 q = eje == 0 ? p.yz : (eje == 1 ? p.xz : p.xy);
	float largo = eje == 0 ? p.x : (eje == 1 ? p.y : p.z);
	float anillos = q.x * 18.0 + q.y * 6.0 + fbm(vec2(largo * 0.6, q.x * 4.0)) * 4.0;
	float veta = smoothstep(0.2, 0.9, abs(sin(anillos)));
	float fibras = fbm(vec2(largo * 1.5, q.x * 60.0 + q.y * 30.0));
	vec3 col = mix(color_veta, color_base, veta * 0.7 + fibras * 0.3);
	col *= 0.85 + 0.25 * fbm(p.xz * 3.0 + p.y);
	ALBEDO = col;
	ROUGHNESS = brillo + fibras * 0.2;
	SPECULAR = 0.35;
}
