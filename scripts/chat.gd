extends Node
## Chat de texto, para el que no puede (o no quiere) usar el micrófono.
##
## - Y abre la línea para escribir, Enter manda, Esc cancela. Mientras escribís, las teclas van al
##   chat y no al juego.
## - El host reparte cada mensaje a todos con el nombre de quien lo mandó (así nadie se hace pasar
##   por otro). Los muertos no escriben, igual que no hablan.
## - Los mensajes quedan VISIBLE_SEG segundos y se van; se ven los últimos MAX_LINEAS.
##
## Interfaz mínima a propósito: el dibujo lo pone el hilo de la interfaz. Para restilizarlo
## alcanza con reemplazar _armar_ui() y _dibujar(); la lógica está en mensajes / mensaje_nuevo.

signal mensaje_nuevo(de: int, nombre: String, texto: String)

const LARGO_MAX := 140
const MAX_LINEAS := 6
const VISIBLE_SEG := 12.0
const ESPERA_ENTRE := 0.6        ## host: anti spam por jugador

var mensajes: Array = []         ## [{de, nombre, texto, t}] los últimos
var escribiendo := false

var _capa: CanvasLayer
var _lista: Label
var _linea: LineEdit
var _ultimo_de: Dictionary = {}  ## host: id -> cuándo mandó el último


func _ready() -> void:
	_armar_ui()


func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


func puede_escribir() -> bool:
	return multiplayer.has_multiplayer_peer() and not Micro.muerto


func _unhandled_input(event: InputEvent) -> void:
	if escribiendo or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_Y and puede_escribir():
		abrir()
		get_viewport().set_input_as_handled()


func abrir() -> void:
	escribiendo = true
	_linea.text = ""
	_linea.visible = true
	_linea.grab_focus()
	_dibujar()


func cerrar() -> void:
	escribiendo = false
	_linea.release_focus()
	_linea.visible = false
	_dibujar()


func _al_mandar(texto: String) -> void:
	texto = texto.strip_edges()
	cerrar()
	if texto != "":
		_srv_mensaje.rpc_id(1, texto.left(LARGO_MAX))


func _al_teclear(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		cerrar()
		get_viewport().set_input_as_handled()


@rpc("any_peer", "call_local", "reliable")
func _srv_mensaje(texto: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = multiplayer.get_unique_id()
	if not Red.jugadores.has(id):
		return
	var ahora := _ahora()
	if ahora - float(_ultimo_de.get(id, -10.0)) < ESPERA_ENTRE:
		return
	_ultimo_de[id] = ahora
	texto = texto.strip_edges().left(LARGO_MAX).replace("\n", " ")
	if texto == "":
		return
	_mensaje.rpc(id, Red.nombre_de(id), texto)


@rpc("authority", "call_local", "reliable")
func _mensaje(de: int, nombre: String, texto: String) -> void:
	mensajes.append({"de": de, "nombre": nombre, "texto": texto, "t": _ahora()})
	while mensajes.size() > MAX_LINEAS:
		mensajes.pop_front()
	Sonidos.tocar("click", -10.0)
	mensaje_nuevo.emit(de, nombre, texto)
	_dibujar()


func _process(_delta: float) -> void:
	if not _lista.visible:
		return
	if not escribiendo:
		var ahora := _ahora()
		var hay := false
		for m in mensajes:
			if ahora - float(m.t) < VISIBLE_SEG:
				hay = true
		if not hay:
			_lista.visible = false


func _dibujar() -> void:
	var ahora := _ahora()
	var lineas := PackedStringArray()
	for m in mensajes:
		if escribiendo or ahora - float(m.t) < VISIBLE_SEG:
			lineas.append("%s: %s" % [m.nombre, m.texto])
	_lista.text = "\n".join(lineas)
	_lista.visible = not lineas.is_empty()


func _armar_ui() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 6
	add_child(_capa)
	_lista = Tema.label("", 18)
	_lista.add_theme_font_override("font", preload("res://scripts/eventos.gd").fuente_con_emoji())
	_lista.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_lista.add_theme_constant_override("outline_size", 6)
	_lista.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lista.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_lista.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lista.anchor_top = 0.5
	_lista.anchor_bottom = 0.5
	_lista.offset_left = 16
	_lista.offset_right = 520
	_lista.offset_top = -200
	_lista.offset_bottom = 40
	_lista.visible = false
	_capa.add_child(_lista)
	_linea = LineEdit.new()
	_linea.theme = Tema.obtener()
	_linea.placeholder_text = "Escribí y Enter (Esc: cancelar)"
	_linea.max_length = LARGO_MAX
	_linea.anchor_top = 0.5
	_linea.anchor_bottom = 0.5
	_linea.offset_left = 16
	_linea.offset_right = 520
	_linea.offset_top = 48
	_linea.offset_bottom = 84
	_linea.visible = false
	_linea.text_submitted.connect(_al_mandar)
	_linea.gui_input.connect(_al_teclear)
	_capa.add_child(_linea)
