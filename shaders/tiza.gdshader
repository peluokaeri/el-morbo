shader_type canvas_item;
// Tiza sobre pizarrón: le come pedacitos a las letras con una textura de grano.
uniform sampler2D grano : repeat_enable, filter_linear;
varying vec2 pos;

void vertex() {
	pos = VERTEX;
}

void fragment() {
	COLOR.a *= 1.0 - texture(grano, pos / vec2(700.0, 500.0)).a;
}
