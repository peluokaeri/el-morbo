shader_type canvas_item;
// Lo que te hacen los premios de los demás en la pantalla: humo en la cara, láser en el ojo, flash. Y los
// anteojos negros del que los tiene puestos.
uniform float humo = 0.0;
uniform float rojo = 0.0;
uniform vec2 foco = vec2(0.0);   // de dónde viene el láser, desde el centro de la pantalla
uniform float flash = 0.0;
uniform float gafas = 0.0;

float azar(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ruido(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(azar(i), azar(i + vec2(1, 0)), f.x), mix(azar(i + vec2(0, 1)), azar(i + vec2(1, 1)), f.x), f.y);
}
float nube(vec2 p) {
	float s = 0.0; float a = 0.5;
	for (int i = 0; i < 4; i++) { s += a * ruido(p); p = p * 2.03 + vec2(17.3, 9.1); a *= 0.5; }
	return s;
}
vec4 sobre(vec4 abajo, vec3 c, float a) { return vec4(mix(abajo.rgb * abajo.a, c, a) / max(mix(abajo.a, 1.0, a), 0.0001), mix(abajo.a, 1.0, a)); }

void fragment() {
	float asp = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 p = (UV - 0.5) * vec2(asp, 1.0);
	vec4 c = vec4(0.0);
	if (gafas > 0.0) {
		// Dos lentes grandes: se ve un poco más oscuro y se asoma el marco en los bordes.
		vec2 q = vec2(abs(p.x) - 0.43, p.y + 0.03);
		vec2 d = abs(q) - vec2(0.33, 0.40);
		float marco = smoothstep(0.10, 0.19, length(max(d, 0.0)) + min(max(d.x, d.y), 0.0));
		c = sobre(c, vec3(0.008, 0.007, 0.006), gafas * (0.20 + 0.72 * marco));
	}
	if (humo > 0.0) {
		vec2 w = p * 2.2 + vec2(TIME * 0.05, TIME * 0.16);
		float n = nube(w + 1.7 * vec2(nube(w * 0.8 + 3.1), nube(w * 0.8 - TIME * 0.11)));
		float a = clamp(humo * 1.25 - 0.32 + (n - 0.5) * 1.1, 0.0, 1.0) * min(humo * 2.0, 1.0);
		c = sobre(c, vec3(0.56, 0.53, 0.50) * (0.75 + 0.5 * n), a * 0.93);
	}
	if (rojo > 0.001) {
		vec2 en = foco * vec2(asp, 1.0) + vec2(sin(TIME * 7.1), cos(TIME * 8.3)) * 0.012;
		float r = length(p - en);
		float rayas = 0.65 + 0.35 * ruido(vec2(atan(p.y - en.y, p.x - en.x) * 6.0, TIME * 3.0));
		float a = rojo * clamp(exp(-r * r * 90.0) + 0.075 / (r + 0.09) * rayas + 0.10, 0.0, 0.96);
		c = sobre(c, mix(vec3(1.0, 0.02, 0.015), vec3(1.0, 0.85, 0.8), smoothstep(0.075, 0.02, r)), a);
	}
	c = sobre(c, vec3(1.0, 1.0, 0.98), clamp(flash, 0.0, 1.0));
	COLOR = c;
}
