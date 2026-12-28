class_name UiEtiqueta
extends Control
## Etiqueta de papel atada con un hilo al ítem que estás mirando: nombre, qué hace y la tecla.
## Colgala de un Lienzo y llamá mostrar() cada vez que cambie (o en cada cuadro: no pasa nada).

const PUNTA := 34.0

var _papel: PanelContainer
var _nombre: Label
var _texto: Label
var _tecla: HBoxContainer
var _hilo: Control
var _punto := Vector2.ZERO
var _puesto := ""


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_papel = PanelContainer.new()
	_papel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vacio := StyleBoxEmpty.new()
	vacio.content_margin_left = PUNTA + 34
	vacio.content_margin_right = 34
	vacio.content_margin_top = 14
	vacio.content_margin_bottom = 20
	_papel.add_theme_stylebox_override("panel", vacio)
	_papel.draw.connect(_dibujar)
	Tema.torcer(_papel, 1.2)
	add_child(_papel)
	var caja := Tema.columna(4)
	_papel.add_child(caja)
	_nombre = Tema.titulo("", 40)
	caja.add_child(_nombre)
	_texto = Tema.label("", 27)
	caja.add_child(_texto)
	_tecla = Tema.fila(12)
	caja.add_child(_tecla)
	_hilo = Control.new()   # va arriba del papel: el hilo sale del agujero
	_hilo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hilo.draw.connect(_dibujar_hilo)
	add_child(_hilo)


## punto = dónde está el ítem, ya en coordenadas del lienzo (Lienzo.a_lienzo(unproject_position)).
func mostrar(nombre: String, texto: String, tecla: String, accion: String, punto: Vector2) -> void:
	visible = true
	var todo := "%s|%s|%s|%s" % [nombre, texto, tecla, accion]
	if todo != _puesto:
		_puesto = todo
		_nombre.text = nombre
		_texto.text = texto
		_texto.visible = texto != ""
		for c in _tecla.get_children():
			_tecla.remove_child(c)
			c.queue_free()
		if tecla != "":
			_tecla.add_child(Tema.tecla(tecla))
			_tecla.add_child(Tema.negrita(accion, 27))
		_papel.reset_size()
	_punto = punto
	var tam := _papel.get_combined_minimum_size()
	var lugar := punto + Vector2(90, -tam.y - 40)
	lugar.x = clampf(lugar.x, 20.0, maxf(20.0, size.x - tam.x - 20.0))
	lugar.y = clampf(lugar.y, 170.0, maxf(170.0, size.y - tam.y - 20.0))
	_papel.position = lugar
	_hilo.queue_redraw()


func esconder() -> void:
	visible = false


func _dibujar_hilo() -> void:
	# El hilo, un poco flojo, del agujero al ítem
	var desde := _papel.position + Vector2(PUNTA, _papel.size.y / 2.0)
	var medio := (desde + _punto) / 2.0 + Vector2(-6, 22)
	var hilo := PackedVector2Array()
	for i in 17:
		var t := i / 16.0
		hilo.append(desde.lerp(medio, t).lerp(medio.lerp(_punto, t), t))
	_hilo.draw_polyline(hilo, Color(0, 0, 0, 0.35), 6.0, true)
	_hilo.draw_polyline(hilo, Color("#efe6d2"), 3.5, true)


func _dibujar() -> void:
	var t := _papel.size
	var forma := PackedVector2Array([Vector2(PUNTA, 0), Vector2(t.x, 0), t, Vector2(PUNTA, t.y), Vector2(0, t.y * 0.72), Vector2(0, t.y * 0.28)])
	for i in 3:
		var s := PackedVector2Array()
		for p in forma:
			s.append(p + Vector2(0, 4.0 + 4.0 * i))
		_papel.draw_colored_polygon(s, Color(0, 0, 0, 0.16))
	var uv := PackedVector2Array()
	for p in forma:
		uv.append(p / 1000.0)
	_papel.draw_colored_polygon(forma, Color.WHITE, uv, Tema.BLANCO)
	_papel.draw_circle(Vector2(PUNTA, t.y / 2.0), 10.0, Color("#a5824f"), true, -1.0, true)
	_papel.draw_circle(Vector2(PUNTA, t.y / 2.0), 6.0, Color("#2a1a10"), true, -1.0, true)
