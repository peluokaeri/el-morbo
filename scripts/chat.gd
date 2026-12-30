extends Node
## Chat de texto, para el que no puede (o no quiere) usar el micrófono.
##
## - Y abre la línea para escribir, Enter manda, Esc cancela. Mientras escribís, las teclas van al
##   chat y no al juego.
## - El host reparte cada mensaje a todos con el nombre de quien lo mandó (así nadie se hace pasar
##   por otro). Los muertos no escriben, igual que no hablan.
## - Los mensajes quedan VISIBLE_SEG segundos y se van; se ven los últimos MAX_LINEAS.
## - Se dibuja en papelitos abajo a la izquierda; con la pausa abierta y en la foto grupal no se ve.

signal mensaje_nuevo(de: int, nombre: String, texto: String)

const LARGO_MAX := 140
const MAX_LINEAS := 6
const VISIBLE_SEG := 12.0
const ANCHO := 520.0
const ESPERA_ENTRE := 0.6        ## host: anti spam por jugador

var mensajes: Array = []         ## [{de, nombre, texto, t}] los últimos
var escribiendo := false

var _capa: CanvasLayer
var _todo: VBoxContainer
var _lista: VBoxContainer
var _papel_linea: PanelContainer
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
	_papel_linea.visible = true
	_linea.grab_focus()
	_dibujar()


func cerrar() -> void:
	escribiendo = false
	_linea.release_focus()
	_papel_linea.visible = false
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
	var pausa = get_parent().get("_pausa")
	_todo.visible = not (pausa is Control and pausa.visible) and get_parent().get("_foto") != true
	# En el lobby va más arriba (abajo están los nombres y la prueba de micrófono)
	var lobby = get_parent().get("lobby")
	var y: float = -lobby.alto_ocupado() if Juego.en_lobby and lobby else -200.0
	_todo.offset_top = y
	_todo.offset_bottom = y
	if escribiendo or _lista.get_child_count() == 0:
		return
	var primero: Control = _lista.get_child(0)
	if _ahora() - float(primero.get_meta("t")) >= VISIBLE_SEG:
		_lista.remove_child(primero)
		primero.queue_free()


func _dibujar() -> void:
	for c in _lista.get_children():
		_lista.remove_child(c)
		c.queue_free()
	var ahora := _ahora()
	for m in mensajes:
		if escribiendo or ahora - float(m.t) < VISIBLE_SEG:
			_lista.add_child(_papelito(m))


func _papelito(m: Dictionary) -> Control:
	var papel := Tema.papelito(18, 6)
	papel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	papel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	papel.set_meta("t", m.t)
	var fila := Tema.fila(12)
	papel.add_child(fila)
	var nombre := Tema.negrita(m.nombre, 27, Tema.ROJO)
	nombre.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	fila.add_child(nombre)
	var texto := Tema.label(m.texto, 27)
	fila.add_child(texto)
	var libre := ANCHO - 48.0 - nombre.get_minimum_size().x
	if Tema.IMPRESA.get_string_size(m.texto, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x > libre:
		texto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texto.custom_minimum_size.x = maxf(libre, 200.0)
	return papel


func _armar_ui() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 6
	add_child(_capa)
	var lienzo := Lienzo.new()
	_capa.add_child(lienzo)
	_todo = Tema.columna(8)
	_todo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_todo.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_todo.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_todo.offset_left = 44
	_todo.offset_top = -200
	_todo.offset_bottom = -200
	lienzo.add_child(_todo)
	_lista = Tema.columna(6)
	_lista.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_todo.add_child(_lista)
	_papel_linea = Tema.papelito(18, 4)
	_papel_linea.custom_minimum_size.x = ANCHO
	_papel_linea.visible = false
	_todo.add_child(_papel_linea)
	var fila := Tema.fila(12)
	_papel_linea.add_child(fila)
	fila.add_child(Tema.label("Decir", 24))
	_linea = LineEdit.new()
	_linea.add_theme_font_size_override("font_size", 30)
	_linea.placeholder_text = "Enter manda, Esc cancela"
	_linea.max_length = LARGO_MAX
	_linea.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_linea.text_submitted.connect(_al_mandar)
	_linea.gui_input.connect(_al_teclear)
	fila.add_child(_linea)
