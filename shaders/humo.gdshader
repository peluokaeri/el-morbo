// Humo barato: un solo plano que mira a la cámara, sin partículas. Sirve para vapor, puchos y la lámpara.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://shaders/ruido.gdshaderinc"
uniform float t = 0.0;
uniform float fuerza = 0.3;
uniform float fino = 0.0;
uniform vec3 tinte : source_color = vec3(0.8, 0.8, 0.85);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);
}
void fragment() {
	vec2 u = vec2(UV.x - 0.5, 1.0 - UV.y);
	float d;
	if (fino > 0.5) {
		float x = u.x + (fbm(vec2(u.y * 3.0 - t * 0.5, 1.0)) - 0.5) * 0.9 * u.y;
		float an = 0.018 + 0.11 * u.y * u.y;
		d = exp(-x * x / (an * an)) * (0.5 + 0.9 * fbm(vec2(u.x * 14.0, u.y * 5.0 - t * 0.8)));
	} else {
		d = smoothstep(0.32, 0.8, fbm(vec2(u.x * 3.0, u.y * 2.6 - t * 0.35) + fbm(u * 3.0 + t * 0.1)));
		d *= smoothstep(0.5, 0.12, abs(u.x));
	}
	ALBEDO = tinte;
	ALPHA = d * fuerza * smoothstep(0.0, 0.08, u.y) * smoothstep(1.0, 0.45, u.y);
}
