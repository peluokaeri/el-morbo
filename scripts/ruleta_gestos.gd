extends Control
## Ruleta de gestos: se mantiene T, se mueve el mouse hacia el gesto y se suelta T.

signal elegido(clave: String)

const RADIO := 170.0         ## recorrido del mouse
const RADIO_PLATO := 310.0   ## dibujo
const UMBRAL := 40.0

var _claves: Array = []
var _nombres: Array = []
var _vector := Vector2.ZERO
var _sel := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func configurar(claves: Array, nombres: Array) -> void:
	_claves = claves
	_nombres = nombres


func abrir() -> void:
	_vector = Vector2.ZERO
	_sel = -1
	visible = true
	queue_redraw()


func mover(rel: Vector2) -> void:
	_vector = (_vector + rel).limit_length(RADIO)
	var antes := _sel
	if _vector.length() < UMBRAL or _claves.is_empty():
		_sel = -1
	else:
		var paso := TAU / _claves.size()
		var ang := fposmod(_vector.angle() + PI / 2.0 + paso / 2.0, TAU)  # 0 = arriba, sentido horario
		_sel = int(ang / paso) % _claves.size()
	if _sel != antes:
		queue_redraw()


## Cierra la ruleta. Devuelve el gesto elegido o "".
func cerrar() -> String:
	visible = false
	return _claves[_sel] if _sel >= 0 else ""


## Un plato del bodegón con los gestos en el borde y el elegido en una chapita bordó.
func _draw() -> void:
	var c := size / 2.0
	var r := RADIO_PLATO
	for i in 4:
		draw_circle(c + Vector2(0, 6.0 + 5.0 * i), r, Color(0, 0, 0, 0.13), true, -1.0, true)
	draw_circle(c, r, Color("#efe9da"), true, -1.0, true)
	draw_arc(c, r - 12.0, 0, TAU, 96, Tema.BORDO, 5.0, true)
	draw_arc(c, r - 22.0, 0, TAU, 96, Color(Tema.BORDO, 0.7), 2.0, true)
	draw_circle(c, r * 0.42, Color("#e2dac7"), true, -1.0, true)
	draw_arc(c, r * 0.42, 0, TAU, 72, Color("#cbbfa6"), 3.0, true)
	var fuente := Tema.IMPRESA_NEGRITA
	var n := _claves.size()
	for i in n:
		var p := c + Vector2.from_angle(-PI / 2.0 + TAU * i / n) * (r * 0.68)
		var activo := i == _sel
		var tam := 32 if activo else 28
		var w := fuente.get_string_size(_nombres[i], HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
		if activo:
			var chapa := Rect2(p - Vector2(w / 2.0 + 20, 27), Vector2(w + 40, 54))
			draw_rect(chapa, Tema.BORDO)
			draw_rect(chapa.grow(-4), EstiloChapa.DORADO, false, 2.0)
		draw_string(fuente, p + Vector2(-w / 2.0, tam * 0.34), _nombres[i], HORIZONTAL_ALIGNMENT_LEFT, -1, tam,
				Tema.CREMA if activo else Tema.TINTA)
	draw_circle(c + _vector * 0.35, 9.0, Tema.ROJO, true, -1.0, true)
	var ayuda := "Mové el mouse y soltá T"
	var wa := Tema.IMPRESA.get_string_size(ayuda, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	draw_string(Tema.IMPRESA, c + Vector2(-wa / 2.0, 56), ayuda, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(Tema.TINTA, 0.75))
