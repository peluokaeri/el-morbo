class_name UiParpados
extends Control
## Modorra: los párpados, vistos desde adentro. poner(0) = despierto, poner(1) = cerrados.
## Va detrás del resto de la interfaz (agregarlo primero al Lienzo).

const COLUMNAS := 48
const BORDE := 90.0                         ## cuánto se difumina el filo
const PIEL := Color(0.05, 0.018, 0.012)
const ENCUENTRO := 0.6                      ## a qué altura se juntan (el de arriba baja más)

var _meta := 0.0
var _p := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func poner(p: float) -> void:
	_meta = clampf(p, 0.0, 1.0)
	if _meta > 0.0:
		visible = true


func _process(delta: float) -> void:
	if not visible:
		return
	_p = lerpf(_p, _meta, 1.0 - exp(-delta * 9.0))
	if _meta <= 0.0 and _p < 0.004:
		_p = 0.0
		visible = false
	queue_redraw()


func _draw() -> void:
	# Con sueño se va todo a oscuras, además de achicarse
	draw_rect(Rect2(Vector2.ZERO, size), Color(PIEL, 0.45 * _p))
	_parpado(0.0, size.y * ENCUENTRO)
	_parpado(size.y, size.y * ENCUENTRO)


## Desde el borde de la pantalla hasta una curva; el filo termina transparente.
func _parpado(desde: float, hasta: float) -> void:
	var puntos := PackedVector2Array()
	var colores := PackedColorArray()
	var indices := PackedInt32Array()
	var lado := signf(hasta - desde)
	for i in COLUMNAS + 1:
		var u := float(i) / COLUMNAS
		var x := u * 2.0 - 1.0
		# Lo que queda abierto en esa columna: forma de ojo, más angosto en las puntas
		var abierto := lerpf(2.1, 0.0, pow(_p, 0.6)) * (1.0 - 0.5 * x * x)
		var filo := hasta - (hasta - desde) * abierto + lado * BORDE * _p
		for par in [[desde, 1.0], [filo - lado * BORDE, 1.0], [filo, 0.0]]:
			var y: float = maxf(par[0], desde) if lado > 0.0 else minf(par[0], desde)
			puntos.append(Vector2(u * size.x, y))
			colores.append(Color(PIEL, par[1]))
		if i > 0:
			var a := (i - 1) * 3
			for k in 2:
				indices.append_array([a + k, a + k + 1, a + k + 3, a + k + 1, a + k + 4, a + k + 3])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, puntos, colores)
