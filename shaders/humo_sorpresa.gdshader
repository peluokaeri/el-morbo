shader_type spatial;
// Nubecitas del pucho y del habano. Las partículas que todavía no salieron se dibujan enteras y en negro en el
// lugar de donde salen: se reconocen porque su color es 0, y acá no se ven.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform sampler2D nube : source_color, repeat_disable;
uniform vec4 color : source_color = vec4(0.7, 0.7, 0.7, 0.2);
uniform sampler2D fondo : hint_depth_texture, repeat_disable, filter_nearest;
varying float nacida;

void vertex() {
	nacida = step(0.5, COLOR.r);
	mat4 m = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float tam = length(MODEL_MATRIX[1].xyz) * nacida;
	float g = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453) * 6.2832;
	VERTEX = vec3(mat2(vec2(cos(g), sin(g)), vec2(-sin(g), cos(g))) * VERTEX.xy * tam, 0.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
}

void fragment() {
	float z = texture(fondo, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, z);
	if (OUTPUT_IS_SRGB) { ndc.z = z * 2.0 - 1.0; }   // el renderer simple guarda la profundidad de otra forma
	vec4 atras = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float cerca = clamp((VERTEX.z - atras.z / atras.w) / 0.06, 0.0, 1.0);
	ALBEDO = color.rgb;
	ALPHA = color.a * texture(nube, UV).a * COLOR.a * nacida * cerca;
}
