// Vidrio mojado con la calle desenfocada atrás. "paso" (0 a 1) cruza el colectivo.
// El colectivo y la vereda de enfrente son imágenes planas (datos/bar/colectivo.png y calle.png).
shader_type spatial;
render_mode unshaded;
#include "res://shaders/ruido.gdshaderinc"
uniform float paso = -1.0;
uniform float t = 0.0;
uniform float lluvia = 1.0;              // 0 = noche seca
uniform vec3 patrulla = vec3(0.0);       // destello del patrullero (evento de policía)
uniform vec2 tam = vec2(2.6, 1.6);
uniform vec2 corre = vec2(0.0);
uniform sampler2D img_bus : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D img_calle : source_color, filter_linear_mipmap, repeat_disable;
float disco(vec2 p, vec2 c, float r) { return 1.0 - smoothstep(r * 0.35, r * 1.25, length(p - c)); }
// Lo de afuera está más lejos que el vidrio: se corre según desde dónde se mira (sin ser 3D).
const float LEJOS_BUS = 0.55;
const float LEJOS_FONDO = 1.2;
const vec2 BUS = vec2(3.5, 1.05);        // tamaño del colectivo en el vidrio (misma proporción que la imagen)
const float PISO_BUS = -0.52;            // donde apoyan las ruedas
const float PISO_FONDO = -0.38;          // cordón de enfrente

vec3 fondo(vec2 p) {
	return texture(img_calle, vec2(0.5 + (p.x - 0.35) / 6.4, 0.5 - p.y / 1.8)).rgb;
}
vec3 vereda(vec2 p) {
	vec3 col = fondo(p) * 0.62;
	for (int i = 0; i < 16; i++) {
		float fi = float(i);
		vec2 c = vec2(mix(-1.9, 2.6, hash12(vec2(fi, 1.0))), mix(-0.25, 0.45, hash12(vec2(fi, 5.0))));
		float h = hash12(vec2(fi, 9.0));
		vec3 cc = h < 0.5 ? vec3(1.0, 0.62, 0.25) : (h < 0.75 ? vec3(0.45, 0.75, 1.0) : (h < 0.9 ? vec3(1.0, 0.2, 0.15) : vec3(0.3, 1.0, 0.5)));
		col += cc * disco(p, c, 0.05 + 0.07 * hash12(vec2(fi, 3.0))) * 0.3;
	}
	col += vec3(0.75, 0.85, 1.0) * disco(p, vec2(0.95, 0.5), 0.17) * 0.5;
	// asfalto: mojado devuelve las luces estiradas para abajo
	float as = smoothstep(PISO_FONDO - 0.02, PISO_FONDO - 0.07, p.y);
	if (as > 0.0) {
		float onda = ruido(vec2(p.x * 9.0, p.y * 34.0)) - 0.5;
		float hondo = PISO_FONDO - p.y;
		vec3 refl = fondo(vec2(p.x + onda * 0.05, PISO_FONDO + 0.04 + hondo * 1.7 + onda * 0.05));
		vec3 piso = vec3(0.02, 0.023, 0.034) + refl * mix(0.12, 0.6, lluvia);
		piso += vec3(0.6, 0.42, 0.2) * 0.12 * smoothstep(0.5, 0.9, ruido(vec2(p.x * 5.0, p.y * 1.5)));
		col = mix(col, piso, as);
	}
	return col;
}
vec3 calle(vec2 p, vec2 gota, vec2 mirada, float lod_bus) {
	vec3 col = vereda(p + gota + mirada * LEJOS_FONDO);
	p += gota * 0.4 + mirada * LEJOS_BUS;   // las gotas deforman menos al colectivo, que tiene letras
	// lluvia que cae, se nota contra la luz
	vec2 g = vec2(p.x * 42.0 + p.y * 3.0, p.y * 2.2 + t * 5.0);
	float raya = step(0.82, hash12(floor(g))) * smoothstep(0.5, 0.0, abs(fract(g.x) - 0.5)) * smoothstep(0.0, 0.5, fract(g.y)) * smoothstep(1.0, 0.6, fract(g.y));
	if (paso > 0.0 && paso < 1.0) {
		float salto = 0.006 * sin(paso * 95.0) * sin(paso * 31.0);
		vec2 b = p - vec2(mix(-4.9, 5.2, paso), PISO_BUS - 0.03 + BUS.y * 0.5 + salto);
		vec2 uv = vec2(0.5 + b.x / BUS.x, 0.5 - b.y / BUS.y);
		// sombra y reflejo en el asfalto
		float abajo = PISO_BUS - p.y;
		float largo = smoothstep(BUS.x * 0.5, BUS.x * 0.42, abs(b.x));
		col *= 1.0 - 0.75 * largo * smoothstep(0.16, 0.0, abs(p.y - PISO_BUS - 0.04));
		if (abajo > 0.0) {
			float onda = (ruido(vec2(p.x * 9.0, p.y * 40.0)) - 0.5) * 0.02;
			vec4 r = texture(img_bus, vec2(uv.x + onda, 1.0 - (abajo + 0.03 + onda) / BUS.y));
			col = mix(col, r.rgb * 0.25, r.a * 0.7 * lluvia);
		}
		// las ruedas giran: se rota la imagen adentro de cada círculo
		for (int i = 0; i < 2; i++) {
			vec2 eje = vec2(i == 0 ? 2.75 / 11.0 : 9.48 / 11.0, 1.0 - 0.58 / 3.3);
			vec2 d = (uv - eje) * vec2(11.0, 3.3);
			if (length(d) < 0.32) {
				float a = -paso * 66.0;
				d = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * d;
				uv = eje + d / vec2(11.0, 3.3);
			}
		}
		vec4 bus = vec4(0.0);
		if (abs(b.x) < BUS.x * 0.5 && abs(b.y) < BUS.y * 0.5) {
			bus = textureLod(img_bus, uv, lod_bus);
		}
		col = mix(col, bus.rgb * 0.5, bus.a);
		// faro con su haz, y luz de atrás
		vec2 f = b - vec2(0.463 * BUS.x, -0.17 * BUS.y);
		float haz = smoothstep(0.0, 0.12, f.x) * exp(-f.x * 1.5) * smoothstep(0.05 + f.x * 0.3, 0.0, abs(f.y + f.x * 0.10));
		col += vec3(1.0, 0.88, 0.66) * (1.0 * exp(-13.0 * length(f)) + haz * (0.16 + 0.5 * raya * lluvia));
		col += vec3(1.0, 0.1, 0.06) * 0.55 * exp(-12.0 * length(b - vec2(-0.463 * BUS.x, -0.21 * BUS.y)));
	}
	col += vec3(0.55, 0.65, 0.85) * raya * lluvia * 0.07;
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
	// El vidrio está en la pared de la derecha del bar: mira a -X del mundo y su ancho corre por Z.
	vec3 mira = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
	vec2 mirada = clamp(mira.zy / max(mira.x, 0.05), vec2(-1.1, -0.5), vec2(1.1, 0.5));
	vec2 px = fwidth(p) / BUS.x * vec2(2048.0);
	vec3 col = calle(p, desv, mirada, log2(max(max(px.x, px.y), 1.0)));
	// vaho en los bordes
	float vaho = smoothstep(0.1, 0.0, UV.y - 0.0) + smoothstep(0.62, 1.05, UV.y + 0.2 * fbm(p * 4.0));
	col = mix(col, vec3(0.12, 0.13, 0.15), clamp(vaho, 0.0, 1.0) * (0.15 + 0.25 * lluvia));
	col += patrulla * (0.35 + 0.65 * smoothstep(0.9, 0.1, length(p - corre)));
	ALBEDO = col * 1.5 + brillo * vec3(0.5, 0.6, 0.8);
}
