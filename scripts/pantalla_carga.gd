class_name PantallaCarga
extends CanvasLayer
## Pantalla de carga: el cartel del juego cae del techo y queda hamacándose mientras se carga
## lo pesado. Uso: poner_progreso(0..1) y, al final, terminar() (se desvanece y se borra sola).

signal termino

const CADENA := 300.0
const CAIDA_SEG := 0.55
const MINIMO_SEG := 2.0        ## aunque cargue enseguida, que el cartel se llegue a ver
const FUNDIDO_SEG := 0.45
const ANCHO_FILETE := 520.0

var _todo: Control
var _logo: Logo
var _filete: Control
var _t := 0.0
var _progreso := 0.0
var _visto := 0.0              ## lo dibujado, que va alcanzando al progreso real
var _cerrando := false
var _fundido := 0.0


func _init() -> void:
	layer = 100


func _ready() -> void:
	_todo = Control.new()
	_todo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_todo.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_todo)
	var fondo := ColorRect.new()
	fondo.color = Color(0.06, 0.03, 0.015)   # el mismo color con el que Godot abre la ventana
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_todo.add_child(fondo)
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color(0.62, 0.3, 0.1, 0.42), Color(0.62, 0.3, 0.1, 0.0)])
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.45)
	g.fill_to = Vector2(1.0, 0.45)
	g.width = 512
	g.height = 512
	var luz := TextureRect.new()
	luz.texture = g
	luz.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	luz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	luz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_todo.add_child(luz)
	var lienzo := Lienzo.new()
	_todo.add_child(lienzo)
	_logo = Logo.new(CADENA)
	lienzo.add_child(_logo)
	_filete = Control.new()
	_filete.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_filete.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_filete.draw.connect(_dibujar_filete)
	lienzo.add_child(_filete)
	_acomodar()


func poner_progreso(p: float) -> void:
	_progreso = clampf(maxf(p, _progreso), 0.0, 1.0)


func terminar() -> void:
	_progreso = 1.0
	_cerrando = true


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)   # si un cuadro tarda, la animación sigue desde donde estaba
	_t += delta
	_visto = move_toward(lerpf(_visto, _progreso, 1.0 - exp(-delta * 6.0)), _progreso, delta * 0.05)
	_acomodar()
	if _cerrando and _t >= MINIMO_SEG and _visto >= 0.995:
		_fundido += delta / FUNDIDO_SEG
		_todo.modulate.a = 1.0 - smoothstep(0.0, 1.0, _fundido)
		if _fundido >= 1.0:
			set_process(false)
			termino.emit()
			queue_free()


func _acomodar() -> void:
	var medio := (_logo.get_parent() as Control).size.x / 2.0
	var cae := minf(_t / CAIDA_SEG, 1.0)
	_logo.position = Vector2(medio, -(CADENA + Logo.ALTO + 40.0) * (1.0 - cae * cae))
	# Al llegar al tope de la cadena pega el tirón y se va quedando, sin frenar del todo
	var s := maxf(_t - CAIDA_SEG, 0.0)
	_logo.rotation_degrees = sin(s * 3.4) * (0.7 + 3.2 * exp(-s * 1.1)) * minf(s * 6.0, 1.0)
	_filete.modulate.a = smoothstep(0.0, 0.4, s)
	_filete.queue_redraw()


## Una línea de filete que se va pintando de dorado, con un rombo en la punta.
func _dibujar_filete() -> void:
	var c := Vector2(_filete.size.x / 2.0, 760.0)
	var a := c - Vector2(ANCHO_FILETE / 2.0, 0)
	var p := a + Vector2(ANCHO_FILETE * _visto, 0)
	_filete.draw_line(a, a + Vector2(ANCHO_FILETE, 0), Color(EstiloChapa.DORADO, 0.22), 3.0, true)
	_filete.draw_line(a, p, EstiloChapa.DORADO, 5.0, true)
	_filete.draw_colored_polygon(PackedVector2Array([p + Vector2(-13, 0), p + Vector2(0, -13), p + Vector2(13, 0), p + Vector2(0, 13)]), Tema.DORADO)
