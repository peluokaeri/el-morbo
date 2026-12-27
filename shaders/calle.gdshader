// Vidrio mojado con la calle desenfocada atrás. "paso" (0 a 1) cruza el colectivo.
shader_type spatial;
render_mode unshaded;
#include "res://shaders/ruido.gdshaderinc"
uniform float paso = -1.0;
uniform float t = 0.0;
uniform float lluvia = 1.0;              // 0 = noche seca
uniform vec3 patrulla = vec3(0.0);       // destello del patrullero (evento de policía)
uniform vec2 tam = vec2(2.6, 1.6);
uniform vec2 corre = vec2(0.0);
float disco(vec2 p, vec2 c, float r) { return 1.0 - smoothstep(r * 0.35, r * 1.25, length(p - c)); }
vec3 calle(vec2 p) {
	vec3 col = mix(vec3(0.03, 0.045, 0.085), vec3(0.012, 0.018, 0.045), smoothstep(-0.2, 0.8, p.y));
	float ed = step(p.y, 0.25 + 0.35 * hash12(vec2(floor(p.x * 1.6), 2.0)));
	col = mix(col, vec3(0.02, 0.022, 0.035), ed * 0.8);
	for (int i = 0; i < 16; i++) {
		float fi = float(i);
		vec2 c = vec2(mix(-1.9, 1.9, hash12(vec2(fi, 1.0))), mix(-0.25, 0.45, hash12(vec2(fi, 5.0))));
		float h = hash12(vec2(fi, 9.0));
		vec3 cc = h < 0.5 ? vec3(1.0, 0.62, 0.25) : (h < 0.75 ? vec3(0.45, 0.75, 1.0) : (h < 0.9 ? vec3(1.0, 0.2, 0.15) : vec3(0.3, 1.0, 0.5)));
		col += cc * disco(p, c, 0.05 + 0.07 * hash12(vec2(fi, 3.0))) * 0.36;
	}
	col += vec3(0.75, 0.85, 1.0) * disco(p, vec2(0.95, 0.5), 0.17) * 0.5;
	// asfalto mojado
	float as = smoothstep(-0.3, -0.36, p.y);
	col = mix(col, vec3(0.03, 0.035, 0.05) + vec3(0.6, 0.42, 0.2) * 0.25 * smoothstep(0.5, 0.9, ruido(vec2(p.x * 5.0, p.y * 1.5))), as * 0.8);
	// colectivo
	float bx = mix(-3.6, 3.6, paso);
	vec2 b = p - vec2(bx, -0.08);
	float cuerpo = (1.0 - smoothstep(1.25, 1.33, abs(b.x))) * (1.0 - smoothstep(0.32, 0.37, abs(b.y)));
	vec3 bus = mix(vec3(0.42, 0.05, 0.04), vec3(0.75, 0.7, 0.55), step(abs(b.y + 0.1), 0.035));
	float vent = (1.0 - smoothstep(0.09, 0.13, abs(b.y - 0.12))) * smoothstep(0.1, 0.16, abs(fract(b.x * 2.4) - 0.5) * -1.0 + 0.55);
	bus = mix(bus, vec3(1.0, 0.85, 0.5) * 0.6, vent);
	if (paso > 0.0 && paso < 1.0) {
		col = mix(col, bus, cuerpo);
		col += vec3(1.0, 0.95, 0.8) * 1.1 * exp(-9.0 * length(b - vec2(1.42, -0.2)));
	}
	return col;
}
void fragment() {
	vec2 p = (UV - 0.5) * vec2(tam.x, -tam.y) + corre;
	vec2 desv = vec2(0.0); float brillo = 0.0;
	for (int k = 0; k < 3; k++) {
		float e = 9.0 + float(k) * 8.0;
		vec2 q = p * vec2(e, e * 0.75) ;
		float col_id = floor(q.x);
		float vel = k == 0 ? 0.35 + 0.9 * hash12(vec2(col_id, 4.0)) : 0.0;
		q.y += t * vel + hash12(vec2(col_id, float(k))) * 7.0;
		vec2 id = floor(q); vec2 f = fract(q) - 0.5;
		vec2 o = (vec2(hash12(id + 1.3), hash12(id + 8.1)) - 0.5) * 0.6;
		float r = 0.09 + 0.17 * hash12(id + 2.0);
		vec2 d = f - o; if (k == 0) d.y *= d.y > 0.0 ? 0.55 : 1.0;
		float g = lluvia * step(0.45, hash12(id + 5.0)) * (1.0 - smoothstep(r * 0.7, r, length(d)));
		desv += g * d / r * 0.12; brillo += g * smoothstep(0.3, 1.0, dot(normalize(d + 0.001), vec2(-0.5, 0.8))) * 0.16;
	}
	vec3 col = calle(p + desv);
	// vaho en los bordes
	float vaho = smoothstep(0.1, 0.0, UV.y - 0.0) + smoothstep(0.62, 1.05, UV.y + 0.2 * fbm(p * 4.0));
	col = mix(col, vec3(0.12, 0.13, 0.15), clamp(vaho, 0.0, 1.0) * (0.15 + 0.25 * lluvia));
	col += patrulla * (0.35 + 0.65 * smoothstep(0.9, 0.1, length(p - corre)));
	ALBEDO = col * 1.5 + brillo * vec3(0.5, 0.6, 0.8);
}
