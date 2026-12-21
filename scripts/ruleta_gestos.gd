extends Control
## Ruleta de gestos: se mantiene T, se mueve el mouse hacia el gesto y se suelta T.

signal elegido(clave: String)

const RADIO := 170.0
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


func _draw() -> void:
	var c := size / 2.0
	draw_circle(c, RADIO + 40.0, Color(0.08, 0.05, 0.03, 0.72))
	draw_arc(c, RADIO + 40.0, 0, TAU, 64, Color(0.95, 0.75, 0.35, 0.6), 2.0)
	var fuente := get_theme_default_font()
	var n := _claves.size()
	for i in n:
		var ang := -PI / 2.0 + TAU * i / n
		var p := c + Vector2.from_angle(ang) * (RADIO - 10.0)
		var activo := i == _sel
		if activo:
			draw_circle(p, 46.0, Color(0.95, 0.75, 0.35, 0.9))
		var txt: String = _nombres[i]
		var tam := 17 if not activo else 19
		var w := fuente.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, tam).x
		draw_string(fuente, p + Vector2(-w / 2.0, 6.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam,
				Color(0.15, 0.08, 0.03) if activo else Color(1, 0.93, 0.8))
	draw_circle(c + _vector * 0.35, 6.0, Color(1, 1, 1, 0.8))
	var ayuda := "Mové el mouse y soltá T"
	var wa := fuente.get_string_size(ayuda, HORIZONTAL_ALIGNMENT_CENTER, -1, 14).x
	draw_string(fuente, c + Vector2(-wa / 2.0, 5.0), ayuda, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.9, 0.75, 0.7))
