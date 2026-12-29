shader_type spatial;
// Mugre de los platos. mascara: R = cuanta mugre queda (1 = toda), G = espuma encima.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D mugre : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D mugre_normal : hint_normal, filter_linear_mipmap;
uniform sampler2D mugre_orm : filter_linear_mipmap;
uniform sampler2D mascara : filter_linear, repeat_disable;
uniform sampler2D espuma : source_color, filter_linear_mipmap, repeat_enable;
uniform float escala_espuma = 3.0;
void fragment() {
	vec4 m = texture(mugre, UV);
	vec2 k = texture(mascara, UV).rg;
	// lo fino sale primero y lo grueso ultimo, con el borde comido parejo
	float a = clamp((m.a + k.r - 1.0) / 0.55, 0.0, 1.0) * m.a;
	a = mix(a, m.a, smoothstep(0.92, 1.0, k.r));
	vec4 e = texture(espuma, UV * escala_espuma);
	float f = clamp((e.a + k.g * 1.6 - 1.0) * 1.8, 0.0, 1.0) * smoothstep(0.0, 0.12, k.g);
	ALBEDO = mix(m.rgb * mix(0.72, 1.0, k.r), e.rgb, f);
	ALPHA = clamp(f + a * (1.0 - f), 0.0, 1.0);
	NORMAL_MAP = mix(texture(mugre_normal, UV).rgb, vec3(0.5, 0.5, 1.0), f);
	ROUGHNESS = mix(texture(mugre_orm, UV).g, 0.15, max(f, 1.0 - k.r));
	SPECULAR = 0.5;
}
