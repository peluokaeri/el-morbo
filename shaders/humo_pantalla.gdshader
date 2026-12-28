shader_type canvas_item;
// Humo de la parrilla en la cara: nubes que suben y se van cerrando a medida que crece "nivel".
uniform float nivel : hint_range(0.0, 1.0) = 0.0;
uniform float proporcion = 1.78;

float azar(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(azar(i), azar(i + vec2(1.0, 0.0)), f.x), mix(azar(i + vec2(0.0, 1.0)), azar(i + vec2(1.0, 1.0)), f.x), f.y);
}

float nube(vec2 p) {
	return ruido(p) * 0.5 + ruido(p * 2.03 + 7.1) * 0.27 + ruido(p * 4.1 + 3.7) * 0.15 + ruido(p * 8.2) * 0.08;
}

void fragment() {
	vec2 p = vec2(UV.x * proporcion, UV.y) * 2.4;
	float t = mod(TIME, 600.0);
	vec2 enrosca = vec2(nube(p + vec2(0.0, t * 0.22)), nube(p + vec2(5.2, t * 0.17)));
	float n = nube(p + enrosca * 1.3 + vec2(t * 0.05, t * 0.3));
	float orilla = length((UV - vec2(0.5, 0.45)) * vec2(1.0, 0.9));   // entra por los bordes
	float a = smoothstep(0.85 - nivel * 1.05, 1.15 - nivel * 0.8, n + orilla * 0.35);
	vec3 color = mix(vec3(0.24, 0.225, 0.21), vec3(0.66, 0.63, 0.58), smoothstep(0.25, 0.75, n));
	COLOR = vec4(color, a * 0.95 * smoothstep(0.0, 0.12, nivel));
}
