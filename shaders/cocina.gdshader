// Pasaplatos: la cocina del otro lado, con una sombra que va y viene. No hay nadie modelado.
shader_type spatial;
render_mode unshaded;
#include "res://shaders/ruido.gdshaderinc"
uniform float t = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.1, -0.72);
	vec2 a = fract(p / 0.09); float j = step(0.93, max(a.x, a.y));
	vec3 col = mix(vec3(0.62, 0.7, 0.6), vec3(0.4, 0.45, 0.38), j) * (0.75 + 0.35 * fbm(p * 5.0));
	col *= 0.55 + 0.7 * exp(-3.0 * length(p - vec2(0.1, 0.35)));
	// campana y ollas
	col = mix(col, vec3(0.17, 0.18, 0.17), step(0.2, p.y) * step(abs(p.x + 0.2), 0.24 + (0.36 - p.y)));
	col = mix(col, vec3(0.13, 0.12, 0.11), step(abs(p.x + 0.3), 0.1) * step(p.y, -0.12));
	col = mix(col, vec3(0.2, 0.16, 0.12), step(abs(p.x + 0.08), 0.075) * step(p.y, -0.18));
	// sombra que pasa
	float sx = 0.75 * sin(t * 0.55) + 0.1 * sin(t * 1.7);
	vec2 q = p - vec2(sx, -0.05 + 0.012 * sin(t * 4.0));
	float s = 1.0 - smoothstep(0.1, 0.2, min(length(q * vec2(1.0, 0.95) - vec2(0.0, 0.15)) + 0.03, length((q + vec2(0.0, 0.25)) * vec2(0.75, 0.6))));
	col *= 1.0 - 0.72 * s;
	ALBEDO = col * vec3(1.0, 0.98, 0.86);
}
