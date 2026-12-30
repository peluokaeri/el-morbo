// Humo de verdad adentro del bar (Se quema la parrilla): un solo cuadro delante de la cámara que
// recorre el aire desde el ojo hasta lo que haya atrás y junta el humo que encuentra. Como lee la
// profundidad, envuelve a los personajes y a la mesa; cuesta siempre lo mismo, haya 2 u 8 jugadores.
// Cada jugador tiene su zona, con su propio nivel: donde se sopla, el aire queda limpio.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D profundidad : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D nubes : filter_linear, repeat_enable;
uniform vec4 zonas[10];             // x, z del jugador; nivel de humo (0 a 1); 1 si está
uniform int cuantas = 0;
uniform float fondo = 0.0;          // nivel lejos de todos (el promedio)
uniform vec3 origen = vec3(0.0);    // de dónde sale
uniform float frente = 20.0;        // metros que ya avanzó desde el origen
uniform float tope = 1.0;           // lo más que puede tapar (los que miran de afuera ven algo)
uniform float t = 0.0;
uniform int pasos = 8;

const float LEJOS = 7.0;
const float DENSO = 8.0;            // con nivel 1, a medio metro ya no se ve casi nada

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float nivel_en(vec3 p) {
	float suma = fondo * 0.02;
	float peso = 0.02;
	for (int i = 0; i < cuantas; i++) {
		vec2 d = p.xz - zonas[i].xy;
		float w = exp(-dot(d, d) * 6.0) * zonas[i].w;
		suma += zonas[i].z * w;
		peso += w;
	}
	float n = suma / peso;
	return n * n * (1.0 - smoothstep(frente - 1.6, frente, distance(p, origen)));
}

float nube(vec3 p) {
	float a = texture(nubes, p.xz * 0.42 + vec2(p.y * 0.31, -p.y * 0.23) + vec2(t * 0.021, t * 0.013)).r;
	float b = texture(nubes, p.xy * 0.95 + vec2(p.z * 0.57, p.z * 0.33) - vec2(t * 0.017, t * 0.06)).r;
	return a * 0.55 + b * 0.45;
}

// Ruido según para dónde se mira, tomado de los tres costados para que no se estire.
float lados(vec3 d, float escala, vec2 corre) {
	vec3 w = d * d;
	return texture(nubes, d.zy * escala + corre).r * w.x + texture(nubes, d.xz * escala + corre).r * w.y
		+ texture(nubes, d.xy * escala + corre).r * w.z;
}

void fragment() {
	float z = textureLod(profundidad, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	z = z * 2.0 - 1.0;   // en las placas viejas (OpenGL) la profundidad va de -1 a 1: si no, casi no se ve humo
#endif
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 hasta = v.xyz / v.w;
	float largo = min(length(hasta), LEJOS);
	vec3 ojo = INV_VIEW_MATRIX[3].xyz;
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(normalize(hasta), 0.0)).xyz);
	// Pasos cortos cerca del ojo y largos lejos; el corrimiento por pixel esconde los escalones.
	float corre = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	// Remolinos finos: con todo tapado se ve humo que se mueve y no un gris parejo.
	float grano = lados(dir, 0.6, vec2(0.03, 0.045) * t);
	grano = grano * 0.6 + 0.4 * lados(dir, 1.4, vec2(grano * 0.35 - t * 0.05, t * 0.07));
	float tono = mix(0.62, 1.28, smoothstep(0.32, 0.68, grano));
	float pasa = 1.0;
	vec3 color = vec3(0.0);
	float antes = 0.0;
	for (int i = 0; i < pasos; i++) {
		float k = (float(i) + 1.0) / float(pasos);
		float d = largo * k * k;
		vec3 p = ojo + dir * mix(antes, d, 0.25 + 0.5 * corre);
		float n = nivel_en(p);
		if (n > 0.0005) {
			float r = nube(p);
			float dens = n * DENSO * smoothstep(0.22, 0.62, r + n * 0.22);
			float queda = exp(-dens * (d - antes));
			// Más claro y tibio cerca de la lámpara de la mesa, gris sucio abajo y lejos.
			float luz = exp(-dot(p - vec3(0.0, 1.9, 0.0), p - vec3(0.0, 1.9, 0.0)) * 0.42);
			vec3 c = mix(vec3(0.105, 0.098, 0.092), vec3(0.30, 0.27, 0.235), smoothstep(0.32, 0.68, r));
			c += vec3(0.30, 0.23, 0.15) * luz * (0.4 + r * 0.6);
			color += pasa * (1.0 - queda) * c;
			pasa *= queda;
		}
		antes = d;
	}
	float a = 1.0 - pasa;
	ALBEDO = color * tono / max(a, 0.001);
	ALPHA = a * tope;
}
