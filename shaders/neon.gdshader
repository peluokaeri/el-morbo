// Cartel de neón: la imagen ya trae tubos y resplandor, se suma sobre lo que hay atrás.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform sampler2D dibujo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float energia = 1.0;
void fragment() {
	ALBEDO = texture(dibujo, UV).rgb * 2.3 * energia;
}
