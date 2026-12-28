shader_type canvas_item;
// Tortazo en la cara: crema, frutilla y bizcochuelo. "entra" es el golpe y "cae" cuánto chorreó.
uniform float entra : hint_range(0.0, 1.0) = 1.0;
uniform float cae : hint_range(0.0, 1.0) = 0.0;
uniform float proporcion = 1.78;
uniform float semilla = 0.0;

float azar(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(azar(i), azar(i + vec2(1.0, 0.0)), f.x), mix(azar(i + vec2(0.0, 1.0)), azar(i + vec2(1.0, 1.0)), f.x), f.y);
}

float pasta(vec2 p) {
	vec2 e = vec2(ruido(p * 1.3), ruido(p * 1.3 + 9.0));
	return ruido(p * 1.6 + e * 2.2) * 0.65 + ruido(p * 3.4 + e * 2.0) * 0.35;
}

// Cuánta crema hay en cada punto (menos de 0: limpio)
float espesor(vec2 uv) {
	float chorro = ruido(vec2(uv.x * 11.0 + semilla, 0.5)) * 0.75 + ruido(vec2(uv.x * 27.0, semilla)) * 0.25;
	float baja = cae * cae * (0.35 + 0.75 * chorro);
	vec2 q = vec2(uv.x * proporcion, uv.y - baja) * 2.6 + semilla;
	float h = pasta(q);
	float d = h + 0.35 - cae * 0.95;                             // se va abriendo en agujeros
	d = min(d, (uv.y - baja * 1.25 + 0.05) * 3.0 + 0.4 * step(cae, 0.0));   // y se vacía de arriba
	float r = length((uv - 0.5) * vec2(proporcion, 1.0));
	return min(d, (entra * 1.7 - r + h * 0.5 - 0.3) * 1.5 + step(1.0, entra));
}

void fragment() {
	float d = espesor(UV);
	vec2 px = vec2(0.004 / proporcion, 0.004);
	vec2 pend = vec2(espesor(UV + vec2(px.x, 0.0)) - d, espesor(UV + vec2(0.0, px.y)) - d) / 0.004;
	vec3 normal = normalize(vec3(-pend * 0.14, 1.0));
	float luz = clamp(dot(normal, normalize(vec3(-0.45, -0.65, 0.62))), 0.0, 1.0);
	vec2 q = vec2(UV.x * proporcion, UV.y - cae * cae * 0.6) + semilla;
	vec3 color = vec3(1.0, 0.955, 0.87);
	// Vetas de frutilla revueltas con la crema
	float veta = ruido(q * 1.7 + vec2(ruido(q * 2.3), ruido(q * 2.1 + 5.0)) * 2.6);
	color = mix(color, vec3(0.95, 0.6, 0.62), smoothstep(0.62, 0.78, veta) * 0.8);
	float miga = smoothstep(0.83, 0.86, ruido(q * 15.0 + 20.0)) * smoothstep(0.45, 0.6, ruido(q * 2.0 + 11.0));
	color = mix(color, vec3(0.72, 0.45, 0.22) * (0.85 + 0.3 * ruido(q * 45.0)), miga);
	color *= mix(vec3(0.74, 0.66, 0.6), vec3(1.06), smoothstep(0.1, 0.85, luz));
	color += pow(luz, 30.0) * 0.1 * (1.0 - miga);
	COLOR = vec4(color, smoothstep(0.0, 0.02, d));
}
