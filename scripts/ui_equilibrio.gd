class_name UiEquilibrio
extends Control
## Silla coja: una tablita con una silla que se corre y se inclina para el lado que te caés.
## Uso, en cada cuadro: poner(x), de -1 (te caés a la izquierda) a 1 (a la derecha).
## La tecla que te endereza (A o D) se agranda y se pone roja a medida que hace falta.

const ANCHO := 760.0
const ALTO := 140.0
const LARGO := 236.0       ## del medio a cada punta de la tablita
const DESDE_ABAJO := 34.0
const Y_TABLA := 106.0

var _meta := 0.0
var _x := 0.0
var _t := 0.0
var _aparece := 0.0
var _saliendo := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -ANCHO / 2.0
	offset_right = ANCHO / 2.0
	offset_top = -ALTO - DESDE_ABAJO
	offset_bottom = -DESDE_ABAJO
	visible = false


func mostrar() -> void:
	_meta = 0.0
	_x = 0.0
	_aparece = 0.0
	_saliendo = false
	visible = true


func poner(x: float) -> void:
	_meta = clampf(x, -1.0, 1.0)


func ocultar() -> void:
	_saliendo = true


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_x = lerpf(_x, _meta, 1.0 - exp(-delta * 25.0))
	_aparece = move_toward(_aparece, 0.0 if _saliendo else 1.0, delta * 5.0)
	modulate.a = _aparece
	if _saliendo and _aparece <= 0.0:
		visible = false
	queue_redraw()


func _draw() -> void:
	var peligro := smoothstep(0.12, 0.75, absf(_x))
	var c := Vector2(ANCHO / 2.0, Y_TABLA)
	# La tablita: verde en el medio, roja en las puntas
	draw_rect(Rect2(c.x - LARGO - 10, c.y - 9, LARGO * 2 + 20, 26), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(c.x - LARGO - 10, c.y - 13, LARGO * 2 + 20, 26), Color("#2a130a"))
	var franjas := [[-1.0, -0.6, Tema.ROJO], [-0.6, -0.25, Color("#d9962a")], [-0.25, 0.25, Tema.VERDE], [0.25, 0.6, Color("#d9962a")], [0.6, 1.0, Tema.ROJO]]
	for f in franjas:
		draw_rect(Rect2(c.x + f[0] * LARGO, c.y - 8, (f[1] - f[0]) * LARGO, 16), f[2])
	draw_rect(Rect2(c.x - LARGO, c.y - 8, LARGO * 2, 5), Color(1, 1, 1, 0.16))
	draw_rect(Rect2(c.x - 2, c.y - 13, 4, 26), Tema.CREMA)
	# Las teclas en las puntas: la que corrige es la del lado contrario al que te caés
	_tecla(Vector2(c.x - LARGO - 74, c.y - 8), "A", peligro if _x > 0.0 else 0.0)
	_tecla(Vector2(c.x + LARGO + 74, c.y - 8), "D", peligro if _x < 0.0 else 0.0)
	_silla(c + Vector2(_x * LARGO, -13), _x * 0.75 + sin(_t * 34.0) * 0.05 * peligro)


func _tecla(p: Vector2, letra: String, k: float) -> void:
	var e := 1.0 + k * (0.28 + 0.08 * sin(_t * 16.0))
	draw_set_transform(p, 0.0, Vector2(e, e))
	draw_rect(Rect2(-29, -23, 58, 58), Color(0, 0, 0, 0.4))
	draw_rect(Rect2(-29, -29, 58, 58), Color("#2a130a"))
	draw_rect(Rect2(-25, -25, 50, 46), Tema.CREMA.lerp(Tema.ROJO, k))
	var f := Tema.IMPRESA_NEGRITA
	var w := f.get_string_size(letra, HORIZONTAL_ALIGNMENT_LEFT, -1, 38).x
	draw_string(f, Vector2(-w / 2.0, 12), letra, HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Tema.TINTA.lerp(Tema.CREMA, k))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Una silla de bar vista de frente, apoyada en p e inclinada sobre las patas.
func _silla(p: Vector2, giro: float) -> void:
	draw_set_transform(p, giro, Vector2.ONE * 1.35)
	for capa in [[Tema.CREMA, 19.0], [Color("#2a130a"), 13.0], [Color("#d98b3c"), 6.5]]:   # borde claro: se recorta sobre la mesa
		var color: Color = capa[0]
		var g: float = capa[1]
		if g == 13.0:
			draw_rect(Rect2(-28, -45, 56, 21), Tema.CREMA)
		for l in [[Vector2(-17, -3), Vector2(-14, -32)], [Vector2(17, -10), Vector2(14, -32)], [Vector2(-15, -34), Vector2(-17, -72)], [Vector2(15, -34), Vector2(17, -72)], [Vector2(-16, -66), Vector2(16, -66)], [Vector2(-15, -52), Vector2(15, -52)]]:
			draw_line(l[0], l[1], color, g, true)
			draw_circle(l[0], g / 2.0, color, true, -1.0, true)
			draw_circle(l[1], g / 2.0, color, true, -1.0, true)
	draw_rect(Rect2(-25, -42, 50, 15), Color("#2a130a"))
	draw_rect(Rect2(-21, -38, 42, 7), Tema.ROJO)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
