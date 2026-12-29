// Haz de la lámpara con humo que gira adentro.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_front, shadows_disabled;
#include "res://shaders/ruido.gdshaderinc"
uniform float t = 0.0;
uniform float fuerza = 0.13;
varying vec3 pl; varying float lejos;
void vertex() { pl = VERTEX; lejos = length(MODEL_MATRIX[3].xyz - INV_VIEW_MATRIX[3].xyz); }
void fragment() {
	float ang = atan(pl.z, pl.x);
	float n = fbm(vec2(ang * 2.2 + t * 0.06, pl.y * 2.6 - t * 0.09) + fbm(vec2(pl.x, pl.z) * 2.0 + t * 0.05));
	float borde = pow(abs(dot(NORMAL, VIEW)), 1.6);
	ALBEDO = vec3(1.0, 0.82, 0.58);
	ALPHA = fuerza * borde * smoothstep(0.3, 0.75, n) * smoothstep(-0.55, 0.55, pl.y) * smoothstep(1.3, 2.4, lejos);
}
