extends Minijuego
## Minijuego 1: "El número en la frente".
## Cada uno tiene un papelito pegado en la frente con un número. Ves el de los demás
## solo si te están mirando (el papelito sigue la cabeza), y el tuyo nunca.
## En tu turno preguntás en voz alta (Discord) para acercarte a tu número
## y los demás te contestan. Cuando te animás, adivinás. Si le pegás, salís
## ganador en ese orden; si no, pasa el turno. El último que queda pierde.
## Puntos: el primero en adivinar se lleva N (cantidad de jugadores), el segundo N-1, etc.
## El que queda último se lleva 0.

const DEMORA_FINAL := 7.0
const COLOR_MARCADOR := Color(0.1, 0.12, 0.45)
const COLOR_ACIERTO := Color(0.05, 0.45, 0.1)

var minimo := 1
var maximo := 100
var numeros_visibles: Dictionary = {}  ## lo que yo veo (todos menos el mío)
var acertaron: Array = []              ## ids en orden de acierto
var intentos: Dictionary = {}          ## id -> Array de números que dijo y no eran
var _numeros: Dictionary = {}          ## solo host: el número de cada uno

# UI
var _raiz: Control
var _lbl_turno: Label
var _lbl_tiempo: Label
var _lbl_info: Label
var _lbl_intentos: Label
var _log: Label
var _panel_mi_turno: PanelContainer
var _lbl_entrada: Label
var _cartel: Label
var _tween_cartel: Tween
var _lineas_log: Array = []
var _entrada := ""
var _ultimo_tic := -1


func _al_preparar() -> void:
	minimo = int(opciones.get("minimo", 1))
	maximo = int(opciones.get("maximo", 100))
	tiempo_turno = float(opciones.get("tiempo_turno", 90.0))
	for id in orden:
		intentos[id] = []
	aviso.connect(_agregar_log)
	_armar_ui()
	_actualizar_ui()
	_mostrar_cartel("¡A MIRARSE LAS CARAS!", Tema.DORADO)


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
	avisar("Arranca la ronda %d. Números del %d al %d." % [Juego.ronda, minimo, maximo])
	pasar_turno()


func puede_jugar(id: int) -> bool:
	return not acertaron.has(id)


func _al_cambiar_turno(id: int) -> void:
	_entrada = ""
	_ultimo_tic = -1
	_actualizar_ui()
	if id == yo():
		Sonidos.tocar("mi_turno")
		_mostrar_cartel("¡TE TOCA!", Tema.DORADO)
	else:
		Sonidos.tocar("turno", -4.0)
		_mostrar_cartel("Turno de %s" % Red.nombre_de(id), Tema.CREMA)


func _al_salir(_id: int) -> void:
	_chequear_fin()


func _sin_jugadores_disponibles() -> void:
	_terminar_ronda()


# --- Entrada del jugador ---------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not es_mi_turno() or finalizado or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k: int = event.keycode
	if k >= KEY_0 and k <= KEY_9 or k >= KEY_KP_0 and k <= KEY_KP_9:
		var digito := str(k - KEY_0) if k <= KEY_9 else str(k - KEY_KP_0)
		if _entrada.length() < str(maximo).length():
			_entrada += digito
			Sonidos.tocar("click", -8.0)
	elif k == KEY_BACKSPACE:
		_entrada = _entrada.left(-1)
	elif k == KEY_ENTER or k == KEY_KP_ENTER:
		_on_adivinar()
	elif k == KEY_P:
		_on_pasar()
	else:
		return
	_actualizar_entrada()
	get_viewport().set_input_as_handled()


func _on_pasar() -> void:
	if es_mi_turno():
		_srv_pasar.rpc_id(1)


func _on_adivinar() -> void:
	if not es_mi_turno() or _entrada == "":
		return
	var valor := int(_entrada)
	if valor < minimo or valor > maximo:
		_mostrar_cartel("Tiene que ser del %d al %d" % [minimo, maximo], Tema.ROJO)
		return
	_srv_adivinar.rpc_id(1, valor)
	_entrada = ""
	_actualizar_entrada()


@rpc("any_peer", "call_local", "reliable")
func _srv_pasar() -> void:
	if not multiplayer.is_server() or finalizado:
		return
	var id := quien_llama()
	if id != jugador_de_turno():
		return
	avisar("%s pasó." % Red.nombre_de(id))
	_efecto.rpc("pasar", id, 0)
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
		_fallo.rpc(id, valor)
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
	_revelar.rpc(_numeros, ", ".join(PackedStringArray(perdedores)))
	finalizar(puntos, DEMORA_FINAL)


# --- RPC del host a todos ------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _recibir_numeros(visibles: Dictionary) -> void:
	numeros_visibles = visibles
	for id in visibles:
		mesa.set_cartel(id, str(visibles[id]), COLOR_MARCADOR)
	mesa.set_cartel(yo(), "?")
	_actualizar_ui()


@rpc("authority", "call_local", "reliable")
func _acerto(id: int, valor: int) -> void:
	if not acertaron.has(id):
		acertaron.append(id)
	mesa.set_cartel(id, "✔ %d" % valor, COLOR_ACIERTO)
	mesa.celebrar(id)
	Sonidos.tocar("acierto")
	var quien := "¡ADIVINASTE!" if id == yo() else "¡%s ADIVINÓ!" % Red.nombre_de(id)
	_mostrar_cartel("%s  Era el %d" % [quien, valor], Tema.VERDE)
	_actualizar_ui()


@rpc("authority", "call_local", "reliable")
func _fallo(id: int, valor: int) -> void:
	intentos[id] = intentos.get(id, []) + [valor]
	Sonidos.tocar("error")
	var pj = mesa.personaje_de(id)
	if pj:
		pj.set_expresion("angry" if randf() < 0.5 else "sad", 2.5)
	var quien := "Vos" if id == yo() else Red.nombre_de(id)
	_mostrar_cartel("%s dijo %d...  ¡NO!" % [quien, valor], Tema.ROJO)
	_actualizar_ui()


@rpc("authority", "call_local", "reliable")
func _efecto(tipo: String, _id: int, _valor: int) -> void:
	if tipo == "pasar":
		Sonidos.tocar("pasar", -4.0)


@rpc("authority", "call_local", "reliable")
func _revelar(todos: Dictionary, perdedores: String) -> void:
	for id in todos:
		var acerto := acertaron.has(id)
		mesa.set_cartel(id, ("✔ " if acerto else "") + str(todos[id]), COLOR_ACIERTO if acerto else Tema.ROJO.darkened(0.3))
	Sonidos.tocar("fin")
	for id in todos:
		var pj = mesa.personaje_de(id)
		if pj and not acertaron.has(id):
			pj.set_expresion("sad", 6.0)
	_lbl_turno.text = "Fin de la ronda"
	if todos.has(yo()) and not acertaron.has(yo()):
		_mostrar_cartel("Tu número era el %d" % todos[yo()], Tema.ROJO, 4.0)
	elif perdedores != "":
		_mostrar_cartel("Perdió: %s" % perdedores, Tema.ROJO, 4.0)
	_panel_mi_turno.visible = false


# --- UI ------------------------------------------------------------------

func _armar_ui() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)
	_raiz = Control.new()
	_raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.theme = Tema.obtener()
	capa.add_child(_raiz)

	# Arriba al centro: de quién es el turno y el tiempo
	var arriba := VBoxContainer.new()
	arriba.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	arriba.position.y = 14
	arriba.grow_horizontal = Control.GROW_DIRECTION_BOTH
	arriba.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.add_child(arriba)
	_lbl_turno = Tema.titulo("", 30, Tema.CREMA)
	_lbl_turno.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arriba.add_child(_lbl_turno)
	_lbl_tiempo = Tema.titulo("", 26, Tema.CREMA)
	_lbl_tiempo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arriba.add_child(_lbl_tiempo)

	# Arriba a la derecha: estado e intentos fallidos de cada uno
	var der := PanelContainer.new()
	der.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	der.position += Vector2(-18, 18)
	der.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	der.custom_minimum_size.x = 270
	_raiz.add_child(der)
	var caja_der := VBoxContainer.new()
	der.add_child(caja_der)
	caja_der.add_child(Tema.titulo("El número en la frente", 20))
	_lbl_info = Tema.label("", 17)
	caja_der.add_child(_lbl_info)
	caja_der.add_child(HSeparator.new())
	caja_der.add_child(Tema.label("Ya dijeron (y no era):", 15, Color(1, 0.9, 0.75, 0.7)))
	_lbl_intentos = Tema.label("", 16)
	caja_der.add_child(_lbl_intentos)
	if Red.soy_host():
		caja_der.add_child(HSeparator.new())
		var cancelar := Button.new()
		cancelar.text = "Cortar ronda (host)"
		cancelar.pressed.connect(Juego.cancelar_minijuego)
		caja_der.add_child(cancelar)

	# Abajo a la izquierda: lo que va pasando
	_log = Tema.label("", 16, Color(1, 0.95, 0.85, 0.85))
	_log.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_log.position += Vector2(18, -70)
	_log.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_log.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_raiz.add_child(_log)

	# Cartel grande en el centro (turnos, aciertos, errores)
	_cartel = Tema.titulo("", 54, Tema.DORADO)
	_cartel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_cartel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cartel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_cartel.position.y -= 130
	_cartel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cartel.add_theme_constant_override("outline_size", 14)
	_cartel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cartel.modulate.a = 0.0
	_raiz.add_child(_cartel)

	# Abajo al centro: mi turno
	_panel_mi_turno = PanelContainer.new()
	_panel_mi_turno.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel_mi_turno.position.y -= 60
	_panel_mi_turno.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel_mi_turno.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_raiz.add_child(_panel_mi_turno)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_panel_mi_turno.add_child(col)
	var ayuda := Tema.label("Preguntá en voz alta. Cuando te animes, escribí tu número y apretá Enter.", 16)
	ayuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(ayuda)
	var fila := HBoxContainer.new()
	fila.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.add_theme_constant_override("separation", 14)
	col.add_child(fila)
	var pasar := Button.new()
	pasar.text = "Pasar  [P]"
	pasar.pressed.connect(_on_pasar)
	fila.add_child(pasar)
	fila.add_child(Tema.label("Mi número es:", 22))
	_lbl_entrada = Tema.titulo("_", 40, Tema.DORADO)
	_lbl_entrada.custom_minimum_size.x = 110
	_lbl_entrada.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fila.add_child(_lbl_entrada)
	var adivinar := Button.new()
	adivinar.text = "¡Adivinar!  [Enter]"
	adivinar.add_theme_font_size_override("font_size", 22)
	adivinar.pressed.connect(_on_adivinar)
	fila.add_child(adivinar)
	var mas_menos := HBoxContainer.new()
	mas_menos.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(mas_menos)
	for d in [-10, -1, 1, 10]:
		var b := Button.new()
		b.text = ("+%d" % d) if d > 0 else str(d)
		b.pressed.connect(_sumar.bind(d))
		mas_menos.add_child(b)


func _sumar(d: int) -> void:
	var v := int(_entrada) if _entrada != "" else int((minimo + maximo) / 2.0)
	_entrada = str(clampi(v + d, minimo, maximo))
	_actualizar_entrada()


func _actualizar_entrada() -> void:
	if _lbl_entrada:
		_lbl_entrada.text = _entrada if _entrada != "" else "_"


func _mostrar_cartel(texto: String, color: Color, duracion: float = 1.8) -> void:
	if _cartel == null:
		return
	_cartel.text = texto
	_cartel.add_theme_color_override("font_color", color)
	_cartel.pivot_offset = _cartel.size / 2.0
	if _tween_cartel:
		_tween_cartel.kill()
	_cartel.modulate.a = 1.0
	_cartel.scale = Vector2(1.4, 1.4)
	_tween_cartel = create_tween()
	_tween_cartel.tween_property(_cartel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween_cartel.tween_interval(duracion)
	_tween_cartel.tween_property(_cartel, "modulate:a", 0.0, 0.5)


func _actualizar_ui() -> void:
	if _lbl_turno == null:
		return
	var id := jugador_de_turno()
	if finalizado:
		pass
	elif id == 0:
		_lbl_turno.text = "Repartiendo papelitos..."
	elif id == yo():
		_lbl_turno.text = "¡TU TURNO!"
	else:
		_lbl_turno.text = "Turno de %s" % Red.nombre_de(id)
	_panel_mi_turno.visible = id == yo() and not finalizado
	_actualizar_entrada()
	var estado := "Ya adivinaste ✔" if acertaron.has(yo()) else "Tu número: ?"
	_lbl_info.text = "Ronda %d  ·  del %d al %d\n%s\nAdivinaron: %d de %d" % [
		Juego.ronda, minimo, maximo, estado, acertaron.size(), orden.size()]
	var lineas: Array = []
	for pid in orden:
		var lista: Array = intentos.get(pid, [])
		var nombre := "Vos" if pid == yo() else Red.nombre_de(pid)
		var marca := "  ✔" if acertaron.has(pid) else ""
		var dichos := ", ".join(PackedStringArray(lista.map(func(x): return str(x)))) if not lista.is_empty() else "—"
		lineas.append("%s%s: %s" % [nombre, marca, dichos])
	_lbl_intentos.text = "\n".join(PackedStringArray(lineas))


func _agregar_log(texto: String) -> void:
	_lineas_log.append(texto)
	while _lineas_log.size() > 6:
		_lineas_log.pop_front()
	_log.text = "\n".join(PackedStringArray(_lineas_log))


func _process(delta: float) -> void:
	super(delta)
	if _lbl_tiempo == null:
		return
	if tiempo_turno > 0.0 and jugador_de_turno() != 0 and not finalizado:
		var seg := ceili(restante)
		_lbl_tiempo.text = "⏱ %d" % seg
		_lbl_tiempo.add_theme_color_override("font_color", Tema.ROJO if restante < 10.0 else Tema.CREMA)
		if seg <= 5 and seg != _ultimo_tic and seg > 0:
			_ultimo_tic = seg
			Sonidos.tocar("tic", -6.0 if es_mi_turno() else -14.0)
	else:
		_lbl_tiempo.text = ""
