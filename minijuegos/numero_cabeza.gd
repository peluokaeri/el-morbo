extends Minijuego
## Minijuego 1: "El número en la frente".
## Cada uno tiene un número flotando arriba de la cabeza: ve el de todos menos el suyo.
## En tu turno hacés preguntas en voz alta (por Discord) para acercarte a tu número
## y los demás te contestan. Cuando te animás, tocás "Adivinar". Si le pegás, salís
## ganador en ese orden; si no, pasa el turno. El último que queda pierde.
## Puntos: el primero en adivinar se lleva N (cantidad de jugadores), el segundo N-1, etc.
## El que queda último se lleva 0.

const DEMORA_FINAL := 6.0

var minimo := 1
var maximo := 100
var numeros_visibles: Dictionary = {}  ## lo que yo veo (todos menos el mío)
var acertaron: Array = []              ## ids en orden de acierto
var _numeros: Dictionary = {}          ## solo host: el número de cada uno

# UI
var _lbl_turno: Label
var _lbl_tiempo: Label
var _lbl_info: Label
var _log: Label
var _panel_acciones: Control
var _spin: SpinBox
var _lineas_log: Array = []


func _al_preparar() -> void:
	minimo = int(opciones.get("minimo", 1))
	maximo = int(opciones.get("maximo", 100))
	tiempo_turno = float(opciones.get("tiempo_turno", 90.0))
	aviso.connect(_agregar_log)
	_armar_ui()
	for id in orden:
		mesa.set_cartel(id, "?")
	_actualizar_ui()


func _al_iniciar_servidor() -> void:
	for id in orden:
		_numeros[id] = randi_range(minimo, maximo)
	for id in orden:
		var visibles: Dictionary = _numeros.duplicate()
		visibles.erase(id)
		if id == yo():
			_recibir_numeros(visibles)
		else:
			_recibir_numeros.rpc_id(id, visibles)
	avisar("Arranca la ronda. Números del %d al %d." % [minimo, maximo])
	pasar_turno()


func puede_jugar(id: int) -> bool:
	return not acertaron.has(id)


func _al_cambiar_turno(id: int) -> void:
	_actualizar_ui()
	if id == yo():
		_spin.get_line_edit().grab_focus.call_deferred()


func _al_salir(_id: int) -> void:
	_chequear_fin()


func _sin_jugadores_disponibles() -> void:
	_terminar_ronda()


# --- Acciones (los botones mandan esto al host) ---------------------------

func _on_pasar() -> void:
	_srv_pasar.rpc_id(1)


func _on_adivinar() -> void:
	_srv_adivinar.rpc_id(1, int(_spin.value))


@rpc("any_peer", "call_local", "reliable")
func _srv_pasar() -> void:
	if not multiplayer.is_server() or finalizado:
		return
	var id := quien_llama()
	if id != jugador_de_turno():
		return
	avisar("%s pasó el turno." % Red.nombre_de(id))
	pasar_turno()


@rpc("any_peer", "call_local", "reliable")
func _srv_adivinar(valor: int) -> void:
	if not multiplayer.is_server() or finalizado:
		return
	var id := quien_llama()
	if id != jugador_de_turno() or not _numeros.has(id):
		return
	if valor == _numeros[id]:
		_acerto.rpc(id, valor)
		avisar("¡%s ADIVINÓ! Era el %d." % [Red.nombre_de(id), valor])
		if _chequear_fin():
			return
	else:
		avisar("%s dijo %d... y NO." % [Red.nombre_de(id), valor])
	pasar_turno()


## Devuelve true si la ronda terminó.
func _chequear_fin() -> bool:
	var quedan := 0
	for id in orden:
		if not acertaron.has(id):
			quedan += 1
	# Con un solo jugador (para probar solo) termina cuando adivina.
	var limite := 0 if orden.size() <= 1 else 1
	if quedan <= limite:
		_terminar_ronda()
		return true
	return false


func _terminar_ronda() -> void:
	if finalizado:
		return
	var n := orden.size()
	var puntos := {}
	for id in orden:
		puntos[id] = 0
	for i in acertaron.size():
		if orden.has(acertaron[i]):
			puntos[acertaron[i]] = n - i
	var perdedores: Array = []
	for id in orden:
		if not acertaron.has(id):
			perdedores.append(Red.nombre_de(id))
	if not perdedores.is_empty():
		avisar("Quedó último: %s. ¡Qué papelón!" % ", ".join(PackedStringArray(perdedores)))
	_revelar.rpc(_numeros)
	finalizar(puntos, DEMORA_FINAL)


# --- RPC del host a todos ------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _recibir_numeros(visibles: Dictionary) -> void:
	numeros_visibles = visibles
	for id in visibles:
		mesa.set_cartel(id, str(visibles[id]))
	mesa.set_cartel(yo(), "?")
	_actualizar_ui()


@rpc("authority", "call_local", "reliable")
func _acerto(id: int, valor: int) -> void:
	if not acertaron.has(id):
		acertaron.append(id)
	mesa.set_cartel(id, "✔ %d" % valor)
	_actualizar_ui()


@rpc("authority", "call_local", "reliable")
func _revelar(todos: Dictionary) -> void:
	for id in todos:
		var txt := str(todos[id])
		if acertaron.has(id):
			txt = "✔ " + txt
		mesa.set_cartel(id, txt)
	_lbl_turno.text = "Fin de la ronda"
	_panel_acciones.visible = false


# --- UI ------------------------------------------------------------------

func _armar_ui() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)

	# Arriba al centro: de quién es el turno y el tiempo
	var arriba := VBoxContainer.new()
	arriba.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	arriba.position.y = 16
	arriba.grow_horizontal = Control.GROW_DIRECTION_BOTH
	capa.add_child(arriba)
	_lbl_turno = _label("", 32)
	_lbl_turno.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arriba.add_child(_lbl_turno)
	_lbl_tiempo = _label("", 22)
	_lbl_tiempo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arriba.add_child(_lbl_tiempo)

	# Arriba a la derecha: info y botón del host
	var der := VBoxContainer.new()
	der.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	der.position += Vector2(-16, 16)
	der.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	capa.add_child(der)
	_lbl_info = _label("", 18)
	_lbl_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	der.add_child(_lbl_info)
	if Red.soy_host():
		var cancelar := Button.new()
		cancelar.text = "Cortar minijuego (host)"
		cancelar.pressed.connect(Juego.cancelar_minijuego)
		der.add_child(cancelar)

	# Abajo a la izquierda: lo que va pasando
	_log = _label("", 18)
	_log.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_log.position += Vector2(16, -16)
	_log.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_log.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	capa.add_child(_log)

	# Abajo al centro: acciones de mi turno
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.position.y -= 24
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	capa.add_child(panel)
	_panel_acciones = panel
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	panel.add_child(fila)
	var pasar := Button.new()
	pasar.text = "  Pasar turno  "
	pasar.pressed.connect(_on_pasar)
	fila.add_child(pasar)
	fila.add_child(VSeparator.new())
	fila.add_child(_label("Mi número es:", 20))
	_spin = SpinBox.new()
	_spin.min_value = minimo
	_spin.max_value = maximo
	_spin.value = int((minimo + maximo) / 2.0)
	_spin.custom_minimum_size.x = 110
	fila.add_child(_spin)
	var adivinar := Button.new()
	adivinar.text = "  ¡Adivinar!  "
	adivinar.pressed.connect(_on_adivinar)
	fila.add_child(adivinar)


func _label(texto: String, tam: int) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	return l


func _actualizar_ui() -> void:
	if _lbl_turno == null:
		return
	var id := jugador_de_turno()
	if finalizado:
		pass
	elif id == 0:
		_lbl_turno.text = "Repartiendo números..."
	elif id == yo():
		_lbl_turno.text = "¡TU TURNO! Preguntá para descubrir tu número"
	else:
		_lbl_turno.text = "Turno de %s" % Red.nombre_de(id)
	_panel_acciones.visible = id == yo() and not finalizado
	var estado := "Ya adivinaste ✔" if acertaron.has(yo()) else "Tu número: ?"
	_lbl_info.text = "Ronda %d · Rango %d–%d\n%s\nAdivinaron: %d de %d" % [
		Juego.ronda, minimo, maximo, estado, acertaron.size(), orden.size()]


func _agregar_log(texto: String) -> void:
	_lineas_log.append(texto)
	while _lineas_log.size() > 7:
		_lineas_log.pop_front()
	_log.text = "\n".join(PackedStringArray(_lineas_log))


func _process(delta: float) -> void:
	super(delta)
	if _lbl_tiempo == null:
		return
	if tiempo_turno > 0.0 and jugador_de_turno() != 0 and not finalizado:
		_lbl_tiempo.text = "%d s" % ceili(restante)
		_lbl_tiempo.modulate = Color(1, 0.4, 0.3) if restante < 10.0 else Color.WHITE
	else:
		_lbl_tiempo.text = ""
