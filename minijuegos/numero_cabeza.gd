extends Minijuego
## Minijuego 1: "El número en la frente". CON turnos y el botón rojo (como ¿Quién soy?).
## - Cada uno tiene un papelito en la frente con un número. Ves el de los demás solo si
##   te están mirando; el tuyo nunca.
## - Turnos en sentido del reloj. En tu turno tenés 60 segundos para hacer UNA pregunta
##   ("¿es más de 50?"); los demás contestan hablando y vos pasás el turno con el botón rojo
##   (mirarlo + E) o Enter.
## - O en vez de preguntar, adivinás: mirás tu anotador, E, escribís el número y Enter.
##   Adivinar usa tu turno. Tenés 2 intentos. Si le pegás, ganaste (seguís en la mesa,
##   contestando). Si errás los dos, te explota la cabeza: pasás a espectador y solo te escuchan los otros muertos.
## - Mano a mano: si quedan dos sin adivinar y uno le pega, el otro tiene 1 minuto seguido para
##   preguntar y jugarse con los intentos que le queden. Si no adivina, explota.
## - Si queda uno solo sin adivinar y todos los demás están muertos: última chance, un intento y 1 minuto.
## - Termina cuando ya nadie puede adivinar: cartel con los ganadores y vuelta al lobby.
## - Puntos: el primero en adivinar se lleva N (cantidad de jugadores), el segundo N-1... Los muertos, 0.

const INTENTOS := 2
const TIEMPO_TURNO := 60.0
const TIEMPO_ULTIMA := 60.0
const DEMORA_FINAL := 7.0
const DEMORA_ESPECTADOR := 3.2
const ANGULO_MIRAR := 0.26
const COLOR_MARCADOR := Color(0.1, 0.12, 0.45)
const COLOR_ACIERTO := Color(0.05, 0.45, 0.1)
const COLOR_AFUERA := Color(0.6, 0.08, 0.05)

var acertaron: Array = []
var restantes: Dictionary = {}
var minimo := 1
var maximo := 100
var _numeros: Dictionary = {}      ## solo host: id -> número
var _escribiendo := false
var _entrada := ""
var _limite_id := 0                ## a quién le corre la última chance (0 = turnos normales)
var _ultima_chance := false
var _mano_a_mano := false
var _limite_pend: Array = []       ## host: [id, segundos, un_intento], última chance frenada por un corte
var _ultimo_murio := false
var _seg_mostrado := -1


func _al_preparar() -> void:
	minimo = int(opciones.get("minimo", 1))
	maximo = int(opciones.get("maximo", 100))
	tiempo_turno = TIEMPO_TURNO
	usa_boton = true
	for id in orden:
		restantes[id] = INTENTOS
		var p = mesa.personaje_de(id)
		if p:
			p.set_intentos(INTENTOS, INTENTOS)
			p.set_texto_anotador("%d – %d" % [minimo, maximo])
			p.set_cartel("?")
	Sonidos.tocar("mi_turno")


func _al_iniciar_servidor() -> void:
	for id in orden:
		_numeros[id] = randi_range(minimo, maximo)
	for id in orden:
		var visibles: Dictionary = _numeros.duplicate()
		visibles.erase(id)
		if id == yo():
			_recibir_numeros(visibles)
		elif Red.alcanzable(id):
			_recibir_numeros.rpc_id(Red.par(id), visibles)
	for id in Red.mirones:
		_recibir_numeros.rpc_id(id, _numeros)   # el que mira ve todos
	# Arranca alguien al azar
	turno_idx = randi() % orden.size() - 1
	pasar_turno()


func _exit_tree() -> void:
	if mesa == null:
		return
	mesa.set_aviso("")
	for p in mesa.personajes.values():
		p.mostrar_prompt(false)
		p.set_intentos(0, 0)
		p.set_texto_anotador("")
		p.soltar_papel()


func admite_policia() -> bool:
	return true


func puede_jugar(id: int) -> bool:
	return _puede_adivinar(id)


func boton_habilitado() -> bool:
	return super.boton_habilitado() and not _escribiendo and _limite_id != yo()


func _al_apretar_boton(_id: int) -> void:
	if _limite_id == 0:
		pasar_turno()


func _puede_adivinar(id: int) -> bool:
	return not finalizado and orden.has(id) and not acertaron.has(id) and restantes.get(id, 0) > 0


# --- Turnos -----------------------------------------------------------------------

func _al_cambiar_turno(id: int) -> void:
	_limite_id = 0
	_seg_mostrado = -1
	if id == yo():
		Sonidos.tocar("mi_turno")
	else:
		Sonidos.tocar("turno", -8.0)
	_actualizar_aviso()


func _actualizar_aviso() -> void:
	var id := jugador_de_turno()
	if esperando_a != 0 and not finalizado:
		return   # se ve el cartel de la espera
	if id == 0 or finalizado:
		mesa.set_aviso("")
		mesa.set_turno_grande("")
		return
	var seg := int(ceil(restante))
	var reloj := "%d:%02d" % [seg / 60, seg % 60]
	mesa.set_aviso("")
	if Micro.muerto:
		mesa.set_turno_grande("Turno de %s · %s" % [Red.nombre_de(id), reloj])
	elif id == yo():
		if _limite_id == id:
			mesa.set_turno_grande("ÚLTIMA CHANCE · %s" % reloj, "Preguntá lo que quieras y jugate con tu anotador", true)
		else:
			mesa.set_turno_grande("TE TOCA · %s" % reloj, "Hacé una pregunta. Para pasar, el botón rojo; para jugarte, tu anotador.", seg <= 10)
	else:
		mesa.set_turno_grande("Turno de %s · %s" % [Red.nombre_de(id), reloj], "Contestale mirando su número")


func _process(delta: float) -> void:
	super._process(delta)
	if mesa == null or finalizado:
		return
	var id := jugador_de_turno()
	var seg := int(ceil(restante))
	if id != 0 and seg != _seg_mostrado:
		_seg_mostrado = seg
		var pt = mesa.personaje_de(id)
		if pt:
			pt.set_texto_anotador(("Última chance %d:%02d" if _limite_id == id else "Pregunta %d:%02d") % [seg / 60, seg % 60], COLOR_AFUERA if _limite_id == id else COLOR_MARCADOR)
		_actualizar_aviso()
		if mesa.boton:
			mesa.boton.set_texto("%d:%02d" % [seg / 60, seg % 60])
		if id == yo() and seg <= 10 and seg > 0:
			Sonidos.tocar("tic", -4.0)
	var p = mesa.personaje_de(yo())
	if p:
		p.mostrar_prompt(not _escribiendo and es_mi_turno() and _puede_adivinar(yo()) and p.puede_agarrar() and _mirando_anotador(p))


func _al_terminar_tiempo() -> void:
	var id := jugador_de_turno()
	if _limite_id != 0 and id == _limite_id:
		# Se le acabó la última chance: explota.
		_limite_id = 0
		_ultimo_murio = true
		_resultado.rpc(id, -1, false, 0)
		_quien_era.rpc(id, _numeros.get(id, 0))
		_chequear_fin()
		return
	pasar_turno()


func _mirando_anotador(p) -> bool:
	var cam: Camera3D = mesa.camara()
	if cam == null or mesa.mouse_libre():
		return false
	var al: Vector3 = (p.posicion_anotador() - cam.global_position).normalized()
	return (-cam.global_basis.z).angle_to(al) < ANGULO_MIRAR


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var p = mesa.personaje_de(yo())
	if p == null or finalizado:
		return
	var k: int = event.keycode
	if not _escribiendo:
		if not es_mi_turno() or not _puede_adivinar(yo()):
			return
		if k == KEY_E and intentar_boton():
			get_viewport().set_input_as_handled()
		elif k == KEY_E and p.puede_agarrar() and _mirando_anotador(p):
			_escribiendo = true
			_entrada = ""
			_srv_agarrar.rpc_id(1)
			get_viewport().set_input_as_handled()
		elif (k == KEY_ENTER or k == KEY_KP_ENTER) and _limite_id != yo():
			_srv_listo.rpc_id(1)
			get_viewport().set_input_as_handled()
		return
	# Escribiendo el número en la hoja
	if (k >= KEY_0 and k <= KEY_9) or (k >= KEY_KP_0 and k <= KEY_KP_9):
		var digito := str(k - KEY_0) if k <= KEY_9 else str(k - KEY_KP_0)
		if _entrada.length() < str(maximo).length():
			_entrada += digito
			Sonidos.tocar("click", -10.0)
	elif k == KEY_BACKSPACE:
		_entrada = _entrada.left(-1)
	elif k == KEY_ENTER or k == KEY_KP_ENTER:
		if _entrada != "":
			_escribiendo = false
			_srv_adivinar.rpc_id(1, clampi(int(_entrada), minimo, maximo))
	elif k == KEY_ESCAPE:
		_escribiendo = false
		_srv_soltar.rpc_id(1)
	else:
		return
	p.escribir(_entrada)
	get_viewport().set_input_as_handled()


# --- Host --------------------------------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func _srv_listo() -> void:
	if multiplayer.is_server() and quien_llama() == jugador_de_turno() and _limite_id == 0:
		pasar_turno()


@rpc("any_peer", "call_local", "reliable")
func _srv_agarrar() -> void:
	if not multiplayer.is_server():
		return
	var id := quien_llama()
	if _puede_adivinar(id) and id == jugador_de_turno():
		_agarro.rpc(id)


@rpc("any_peer", "call_local", "reliable")
func _srv_soltar() -> void:
	if multiplayer.is_server():
		_solto.rpc(quien_llama())


@rpc("any_peer", "call_local", "reliable")
func _srv_adivinar(valor: int) -> void:
	if not multiplayer.is_server():
		return
	var id := quien_llama()
	if not _puede_adivinar(id) or id != jugador_de_turno() or not _numeros.has(id):
		return
	var ok: bool = valor == _numeros[id]
	var quedan: int = restantes[id] - (0 if ok else 1)
	var pendientes_antes := _pendientes()
	var en_limite := _limite_id == id
	_ultimo_murio = not ok and quedan <= 0
	_resultado.rpc(id, valor, ok, quedan)
	if _ultimo_murio:
		_quien_era.rpc(id, _numeros[id])
	if ok and pendientes_antes.size() == 2 and not _mano_a_mano:
		var otro: int = pendientes_antes[0] if pendientes_antes[1] == id else pendientes_antes[1]
		if _puede_adivinar(otro):
			_mano_a_mano = true
			_dar_limite(otro, TIEMPO_ULTIMA, false)
			return
	if _chequear_fin():
		return
	# Adivinar usa el turno. En la última chance sigue con su reloj si le quedan intentos.
	if not (en_limite and quedan > 0 and not ok):
		pasar_turno()


func _pendientes() -> Array:
	var r: Array = []
	for id in orden:
		if _puede_adivinar(id):
			r.append(id)
	return r


func _muerto(id: int) -> bool:
	return not acertaron.has(id) and restantes.get(id, 0) <= 0


func _al_salir(id: int) -> bool:
	if not _limite_pend.is_empty():
		if _limite_pend[0] != id:
			return false   # la última chance que estaba frenada sigue en pie
		_limite_pend = []
	return _chequear_fin()


# --- Cortes (ver Minijuego) ----------------------------------------------------------

func en_carrera(id: int) -> bool:
	return orden.has(id) and not _muerto(id)


func al_caer(id: int) -> void:
	_solto.rpc(id)
	super(id)


func _saltear_caido() -> void:
	if _limite_id != 0 and _limite_id == jugador_de_turno():
		_pausar(_limite_id, true)   # su última chance no se saltea: se lo espera
	else:
		pasar_turno()


func _guardar_turno() -> void:
	if _limite_id != 0:
		_limite_pend = [_limite_id, restante, false]
		_limite_id = 0
	else:
		super()


func _falta_para_seguir() -> int:
	return _limite_pend[0] if not _limite_pend.is_empty() and Red.caido(_limite_pend[0]) else 0


func _reanudar() -> void:
	if _limite_pend.is_empty():
		pasar_turno()
		return
	var l := _limite_pend
	_limite_pend = []
	_empezar_limite.rpc(l[0], l[1], l[2])


## Host: arranca la última chance de "id" (o la deja frenada hasta que vuelva, si se le cortó).
func _dar_limite(id: int, segundos: float, un_intento: bool) -> void:
	if esperando_a != 0:
		_sigue.rpc()
	_limite_pend = [id, segundos, un_intento]
	_retomar()


func _al_pausar() -> void:
	_escribiendo = false
	for p in mesa.personajes.values():
		if p.sostiene_papel():
			p.soltar_papel()


func _estado_extra(id: int) -> Dictionary:
	# Lo que tiene en la frente solo lo sabe si ya lo adivinó, si perdió o si está mirando de afuera.
	var visibles := _numeros.duplicate()
	if _puede_adivinar(id):
		visibles.erase(id)
	return {"visibles": visibles, "acertaron": acertaron, "restantes": restantes, "limite": _limite_id}


func _al_restaurar(e: Dictionary) -> void:
	acertaron = e["acertaron"]
	restantes = e["restantes"]
	_limite_id = e["limite"]
	var visibles: Dictionary = e["visibles"]
	for id in orden:
		var p = mesa.personaje_de(id)
		if p == null:
			continue
		p.set_intentos(int(restantes.get(id, INTENTOS)), INTENTOS)
		if acertaron.has(id):
			p.set_cartel(str(visibles.get(id, "")), COLOR_ACIERTO)
			p.set_texto_anotador("¡%s!" % visibles.get(id, ""), COLOR_ACIERTO)
		elif _muerto(id):
			p.set_texto_anotador("Afuera", COLOR_AFUERA)
		elif visibles.has(id):
			p.set_cartel(str(visibles[id]), COLOR_MARCADOR)


func _sin_jugadores_disponibles() -> void:
	_terminar_ronda()


## Devuelve true si la ronda terminó o arrancó una última chance (no hay que pasar turno).
func _chequear_fin() -> bool:
	if finalizado:
		return true
	var pendientes := _pendientes()
	if pendientes.is_empty():
		_terminar_ronda()
		return true
	if pendientes.size() == 1 and not _ultima_chance and _limite_id == 0:
		var solo: int = pendientes[0]
		var acompanado := false
		for id in orden:
			if id != solo and not _muerto(id):
				acompanado = true
		if not acompanado:
			_ultima_chance = true
			_dar_limite(solo, TIEMPO_ULTIMA, true)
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
	finalizado = true
	if _ultimo_murio:
		await get_tree().create_timer(3.6).timeout
	_revelar.rpc(_numeros)
	finalizado = false
	await finalizar(puntos, DEMORA_FINAL)
	Juego.fin_de_minijuego()


# --- Host -> todos ---------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _recibir_numeros(visibles: Dictionary) -> void:
	for id in visibles:
		mesa.set_cartel(id, str(visibles[id]), COLOR_MARCADOR)


@rpc("authority", "call_local", "reliable")
func _agarro(id: int) -> void:
	var p = mesa.personaje_de(id)
	if p:
		p.agarrar_papel()
	Sonidos.tocar("pasar", -6.0)


@rpc("authority", "call_local", "reliable")
func _solto(id: int) -> void:
	if id == yo():
		_escribiendo = false
	var p = mesa.personaje_de(id)
	if p:
		p.soltar_papel()


@rpc("authority", "call_local", "reliable")
func _resultado(id: int, valor: int, ok: bool, quedan: int) -> void:
	restantes[id] = quedan
	if id == yo():
		_escribiendo = false
	var p = mesa.personaje_de(id)
	if ok and not acertaron.has(id):
		acertaron.append(id)
		# Premio para todos los que aciertan en este minijuego, y para nadie más (pelu, 2026-12-28).
		if multiplayer.is_server() and mesa.premios:
			mesa.premios.gano(id)   # el bartender le lleva cerveza y maníes
	if p:
		if valor >= 0:
			p.mostrar_resultado(valor, ok)
		else:
			p.soltar_papel()
		p.set_intentos(quedan, INTENTOS)
		if ok:
			p.set_cartel(str(valor), COLOR_ACIERTO)
			p.set_texto_anotador("¡%d!" % valor, COLOR_ACIERTO)
		elif quedan <= 0:
			p.set_texto_anotador("Se le acabó el tiempo" if valor < 0 else "Afuera", COLOR_AFUERA)
			p.explotar()
			if id == yo():
				Micro.morir_tras(p.INFLADO_SEG)
				mesa.set_aviso("")
				mesa._actualizar_controles()
				get_tree().create_timer(p.INFLADO_SEG + DEMORA_ESPECTADOR).timeout.connect(func():
					if is_instance_valid(mesa) and Micro.muerto:
						mesa.set_espectador(true))
	Sonidos.tocar("acierto" if ok else "error", 0.0 if id == yo() else -5.0)


## Perdió: todos ven quién era (mientras se le infla la cabeza).
@rpc("authority", "call_local", "reliable")
func _quien_era(id: int, numero: int) -> void:
	# Solo el que perdió ve el cartel: los demás ya sabían lo que tenía en la frente.
	if id == yo():
		mesa.cartel_final("%s tenía el %d" % ["Vos", numero], "¡Afuera!", 3.4)
	var p = mesa.personaje_de(id)
	if p and id != yo():
		p.set_cartel(str(numero), COLOR_AFUERA)


## Última chance: le queda el turno a él solo, con su reloj. un_intento: está solo con todos muertos.
@rpc("authority", "call_local", "reliable")
func _empezar_limite(id: int, segundos: float, un_intento: bool) -> void:
	if un_intento:
		_ultima_chance = true
		restantes[id] = mini(restantes.get(id, 1), 1)
	var idx := orden.find(id)
	if idx < 0:
		return
	turno_idx = idx
	restante = segundos
	_tiempo_vencido = false
	_limite_id = id
	_seg_mostrado = -1
	mesa.resaltar_turno(id)
	var p = mesa.personaje_de(id)
	if p:
		p.set_intentos(restantes.get(id, 1), restantes.get(id, 1) if un_intento else INTENTOS)
	Sonidos.tocar("mi_turno")
	_actualizar_aviso()


@rpc("authority", "call_local", "reliable")
func _revelar(todos: Dictionary) -> void:
	mesa.set_aviso("")
	mesa.set_turno_grande("")
	for id in todos:
		var acerto := acertaron.has(id)
		var p = mesa.personaje_de(id)
		mesa.set_cartel(id, str(todos[id]), COLOR_ACIERTO if acerto else COLOR_AFUERA)
		if p:
			p.set_texto_anotador("Era el %d" % todos[id], COLOR_ACIERTO if acerto else COLOR_AFUERA)
			if not acerto and not p.explotado:
				p.set_expresion("sad", 7.0)
		if id == yo():
			_escribiendo = false
	var nombres: Array = []
	for id in acertaron:
		nombres.append(Red.nombre_de(id))
	var titulo := "Perdieron todos"
	if nombres.size() == 1:
		titulo = "¡Ganó %s!" % nombres[0]
	elif nombres.size() > 1:
		titulo = "¡Ganaron %s y %s!" % [", ".join(PackedStringArray(nombres.slice(0, -1))), nombres[-1]]
	mesa.cartel_final(titulo, "Volviendo al lobby…", DEMORA_FINAL - 1.2)
	Sonidos.tocar("fin")
