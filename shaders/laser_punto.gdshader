shader_type spatial;
// El puntito del láser: mira siempre a la cámara y se acerca un poco a ella, para no quedar hundido en la cara.
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, skip_vertex_transform;

void vertex() {
	vec3 centro = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float lejos = length(centro);
	centro -= normalize(centro) * min(0.09, lejos * 0.3);
	float tam = 1.0 + lejos * 0.12;
	VERTEX = centro + vec3(VERTEX.xy * tam, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float nucleo = smoothstep(0.34, 0.22, r);
	float halo = pow(max(1.0 - r, 0.0), 2.0);
	// Mezcla y no suma: sobre el mantel blanco, sumarle rojo no se vería.
	ALBEDO = mix(vec3(1.6, 0.01, 0.01), vec3(4.0, 0.9, 0.8), smoothstep(0.16, 0.04, r));
	ALPHA = clamp(halo * 0.75 + nucleo, 0.0, 1.0);
}
