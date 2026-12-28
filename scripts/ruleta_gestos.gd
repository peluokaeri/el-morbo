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
var _punta := Vector2.ZERO      ## dónde se dibuja el puntero: sigue al mouse en cada cuadro
var _peso: Array[float] = []    ## por gesto: cuánto está resaltado (0 a 1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func configurar(claves: Array, nombres: Array) -> void:
	_claves = claves
	_nombres = nombres
	_peso.resize(claves.size())
	_peso.fill(0.0)


func abrir() -> void:
	_vector = Vector2.ZERO
	_punta = Vector2.ZERO
	_sel = -1
	_peso.fill(0.0)
	visible = true
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_punta = _punta.lerp(_vector, 1.0 - exp(-delta * 35.0))
	for i in _peso.size():
		_peso[i] = move_toward(_peso[i], 1.0 if i == _sel else 0.0, delta * 9.0)
	queue_redraw()


func mover(rel: Vector2) -> void:
	_vector = (_vector + rel).limit_length(RADIO)
	if _vector.length() < UMBRAL or _claves.is_empty():
		_sel = -1
	else:
		var paso := TAU / _claves.size()
		var ang := fposmod(_vector.angle() + PI / 2.0 + paso / 2.0, TAU)  # 0 = arriba, sentido horario
		_sel = int(ang / paso) % _claves.size()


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
		var k: float = _peso[i]
		var tam := 28
		var w := fuente.get_string_size(_nombres[i], HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
		draw_set_transform(p, 0.0, Vector2.ONE * (1.0 + 0.16 * k))
		if k > 0.0:
			var chapa := Rect2(Vector2(-w / 2.0 - 18, -24), Vector2(w + 36, 48))
			draw_rect(chapa, Color(Tema.BORDO, k))
			draw_rect(chapa.grow(-4), Color(EstiloChapa.DORADO, k), false, 2.0)
		draw_string(fuente, Vector2(-w / 2.0, tam * 0.34), _nombres[i], HORIZONTAL_ALIGNMENT_LEFT, -1, tam,
				Tema.TINTA.lerp(Tema.CREMA, k))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var ayuda := "Mové el mouse y soltá T"
	var wa := Tema.IMPRESA.get_string_size(ayuda, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	draw_string(Tema.IMPRESA, c + Vector2(-wa / 2.0, 56), ayuda, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(Tema.TINTA, 0.75 * (1.0 - clampf(_punta.length() / UMBRAL, 0.0, 1.0))))
	draw_circle(c + _punta * (r * 0.36 / RADIO), 11.0, Tema.ROJO, true, -1.0, true)
