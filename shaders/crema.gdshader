shader_type canvas_item;
// La crema del tortazo, modelada y rendereada en 3D (datos/ui/crema_capa.png) con su altura.
// "entra" es el golpe y "cae" cuánto chorreó: baja en lenguas, se afina y se va abriendo.
uniform sampler2D alto : filter_linear, repeat_disable;
uniform sampler2D dibujo : filter_linear, repeat_disable;
uniform float entra : hint_range(0.0, 1.0) = 1.0;
uniform float cae : hint_range(0.0, 1.0) = 0.0;
uniform float proporcion = 1.78;
uniform float semilla = 0.0;

float azar(float x) {
	return fract(sin(x * 127.1 + 3.7) * 43758.5453);
}

float ruido(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(azar(i), azar(i + 1.0), f * f * (3.0 - 2.0 * f));
}

// Cuánto bajó cada columna: lenguas anchas con hilitos adentro
float baja(float x) {
	float lengua = ruido(x * 9.0 + semilla) * 0.7 + ruido(x * 23.0 + semilla * 2.0) * 0.3;
	return cae * cae * (0.8 + 0.6 * lengua);
}

// Altura de la crema menos lo que ya se perdió (más de 0: hay crema)
float espesor(vec2 uv) {
	float b = baja(uv.x);
	vec2 q = vec2(uv.x, uv.y - b);
	if (q.y < 0.0) {
		return -0.1;
	}
	float h = texture(alto, q).r;
	h = mix(h, h * smoothstep(0.0, 0.07, q.y) - 0.001, smoothstep(0.0, 0.05, cae));   // la orilla de arriba, redondeada
	float r = length((uv - 0.5) * vec2(proporcion, 1.0));
	float golpe = step(1.0, entra) + step(r, entra * 1.25 - 0.25 + h * 0.6);
	return (h - 0.012 - cae * 0.42) * min(golpe, 1.0) - (1.0 - min(golpe, 1.0));
}

void fragment() {
	float d = espesor(UV);
	float suave = max(fwidth(d), 0.004);
	float a = smoothstep(-suave, suave, d);
	vec4 c = texture(dibujo, vec2(UV.x, UV.y - baja(UV.x)));
	// El borde nuevo también tiene volumen: claro del lado de la luz, oscuro del otro
	vec2 luz = vec2(-0.006 / proporcion, -0.006);
	float canto = 1.0 - smoothstep(0.0, 0.1, d);
	float lado = clamp((espesor(UV - luz) - espesor(UV + luz)) * 5.0, -1.0, 1.0);
	c.rgb *= 1.0 + canto * lado * 0.3;
	// Sombra sobre lo que se ve atrás
	float sombra = smoothstep(-0.02, 0.08, espesor(UV + luz * 2.6)) * 0.45;
	// La película finita que queda pegada donde ya pasó
	float pelicula = smoothstep(0.02, 0.1, cae) * (1.0 - cae) * smoothstep(0.35, 0.9, ruido(UV.x * 60.0 + semilla)) * 0.28;
	vec4 atras = mix(vec4(0.1, 0.05, 0.02, sombra), vec4(1.0, 0.97, 0.9, 1.0), pelicula);
	atras.a = max(sombra, pelicula);
	COLOR = mix(atras, vec4(c.rgb, 1.0), a);
	COLOR.a *= smoothstep(0.0, 0.05, entra) * (1.0 - smoothstep(0.93, 1.0, cae));
}
