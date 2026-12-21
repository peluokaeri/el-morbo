extends Minijuego
## Minijuego 1: "El número en la frente". Sin turnos y sin UI.
## - Cada uno tiene un papelito en la frente con un número. Ves el de los demás solo si
##   te están mirando; el tuyo nunca.
## - Se organizan hablando ("che, ahora me toca a mí").
## - Para adivinar: mirás tu anotador sobre la mesa y tocás E. Tu personaje agarra la hoja
##   y se la pone adelante de la cara (todos ven que vas a adivinar). Escribís el número
##   con el teclado y Enter. Esc la suelta sin gastar intento.
## - Tenés 2 intentos. Si le pegás, ganaste (seguís en la mesa, hablando y mirando).
##   Si errás los dos, te explota la cabeza: pasás a espectador (3 tomas desde arriba)
##   y ya no hablás, solo escuchás.
## - Si queda uno solo sin adivinar y todos los demás están muertos (nadie le puede decir
##   nada), tiene una última chance: un solo intento.
## - Termina cuando ya nadie puede adivinar: cartel con los ganadores y vuelta al lobby.
## - Puntos: el primero en adivinar se lleva N (cantidad de jugadores), el segundo N-1...
##   Los muertos, 0.

const INTENTOS := 2
const DEMORA_FINAL := 7.0
const DEMORA_ESPECTADOR := 3.2   ## después de reventar, el muerto pasa a ver desde arriba
const ANGULO_MIRAR := 0.26       ## radianes: qué tan derecho tenés que mirar el anotador
const COLOR_MARCADOR := Color(0.1, 0.12, 0.45)
const COLOR_ACIERTO := Color(0.05, 0.45, 0.1)
const COLOR_AFUERA := Color(0.6, 0.08, 0.05)

var minimo := 1
var maximo := 100
var acertaron: Array = []      ## ids en orden de acierto
var restantes: Dictionary = {} ## id -> intentos que le quedan
var _numeros: Dictionary = {}  ## solo host
var _escribiendo := false
var _entrada := ""
var _ultima_chance := false
var _ultimo_murio := false     ## solo host: la última jugada fue una muerte (esperar la explosión)


func _al_preparar() -> void:
	minimo = int(opciones.get("minimo", 1))
	maximo = int(opciones.get("maximo", 100))
	tiempo_turno = 0.0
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
		else:
			_recibir_numeros.rpc_id(id, visibles)


func _exit_tree() -> void:
	if mesa == null:
		return
	for p in mesa.personajes.values():
		p.mostrar_prompt(false)
		p.set_intentos(0, 0)
		p.set_texto_anotador("")
		p.soltar_papel()


func _puede_adivinar(id: int) -> bool:
	return not finalizado and orden.has(id) and not acertaron.has(id) and restantes.get(id, 0) > 0


# --- Entrada local -------------------------------------------------------------

func _process(_delta: float) -> void:
	var p = mesa.personaje_de(yo()) if mesa else null
	if p == null:
		return
	p.mostrar_prompt(not _escribiendo and _puede_adivinar(yo()) and p.puede_agarrar() and _mirando_anotador(p))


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
	if p == null:
		return
	var k: int = event.keycode
	if not _escribiendo:
		if k == KEY_E and _puede_adivinar(yo()) and p.puede_agarrar() and _mirando_anotador(p):
			_escribiendo = true
			_entrada = ""
			_srv_agarrar.rpc_id(1)
			get_viewport().set_input_as_handled()
		return
	# Escribiendo en la hoja
	if (k >= KEY_0 and k <= KEY_9) or (k >= KEY_KP_0 and k <= KEY_KP_9):
		var digito := str(k - KEY_0) if k <= KEY_9 else str(k - KEY_KP_0)
		if _entrada.length() < str(maximo).length():
			_entrada += digito
			Sonidos.tocar("click", -10.0)
	elif k == KEY_BACKSPACE:
		_entrada = _entrada.left(-1)
	elif k == KEY_ENTER or k == KEY_KP_ENTER:
		if _entrada != "":
			var v := clampi(int(_entrada), minimo, maximo)
			_escribiendo = false
			_srv_adivinar.rpc_id(1, v)
	elif k == KEY_ESCAPE:
		_escribiendo = false
		_srv_soltar.rpc_id(1)
	else:
		return
	p.escribir(_entrada)
	get_viewport().set_input_as_handled()


# --- Host ------------------------------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func _srv_agarrar() -> void:
	if not multiplayer.is_server():
		return
	var id := quien_llama()
	if _puede_adivinar(id):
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
	if not _puede_adivinar(id) or not _numeros.has(id):
		return
	var ok: bool = valor == _numeros[id]
	var quedan: int = restantes[id] - (0 if ok else 1)
	_ultimo_murio = not ok and quedan <= 0
	_resultado.rpc(id, valor, ok, quedan)
	_chequear_fin()


func _al_salir(_id: int) -> void:
	_chequear_fin()


func _muerto(id: int) -> bool:
	return not acertaron.has(id) and restantes.get(id, 0) <= 0


## Termina cuando ya nadie puede adivinar (todos los vivos le pegaron o se murieron).
## Si queda uno solo sin adivinar y los demás están todos muertos: última chance.
func _chequear_fin() -> void:
	if finalizado:
		return
	var pendientes: Array = []
	for id in orden:
		if _puede_adivinar(id):
			pendientes.append(id)
	if pendientes.is_empty():
		_terminar_ronda()
		return
	if pendientes.size() == 1 and not _ultima_chance:
		var solo: int = pendientes[0]
		var acompanado := false
		for id in orden:
			if id != solo and not _muerto(id):
				acompanado = true
		if not acompanado:
			_ultima_chance = true
			_avisar_ultima.rpc(solo)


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
	finalizado = true   # que nadie más juegue mientras se termina de ver la explosión
	if _ultimo_murio:
		await get_tree().create_timer(3.6).timeout
	_revelar.rpc(_numeros)
	finalizado = false
	await finalizar(puntos, DEMORA_FINAL)
	Juego.volver_al_lobby()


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
	if p:
		p.mostrar_resultado(valor, ok)
		p.set_intentos(quedan, INTENTOS)
		if ok:
			p.set_cartel("✔ %d" % valor, COLOR_ACIERTO)
			p.set_texto_anotador("¡%d!" % valor, COLOR_ACIERTO)
		elif quedan <= 0:
			# Perdió: se hincha y explota (la sangre queda hasta que termina la ronda).
			p.set_texto_anotador("Afuera", COLOR_AFUERA)
			p.explotar()
			if id == yo():
				# Muerto: no habla más y después de reventar mira desde arriba.
				Micro.muerto = true
				mesa._actualizar_controles()
				get_tree().create_timer(p.INFLADO_SEG + DEMORA_ESPECTADOR).timeout.connect(func():
					if is_instance_valid(mesa) and Micro.muerto:
						mesa.set_espectador(true))
	Sonidos.tocar("acierto" if ok else "error", 0.0 if id == yo() else -5.0)


@rpc("authority", "call_local", "reliable")
func _avisar_ultima(id: int) -> void:
	_ultima_chance = true
	restantes[id] = mini(restantes.get(id, 1), 1)
	var p = mesa.personaje_de(id)
	if p:
		p.set_intentos(1, 1)
		p.set_texto_anotador("Última chance", COLOR_AFUERA)
	Sonidos.tocar("mi_turno")


@rpc("authority", "call_local", "reliable")
func _revelar(todos: Dictionary) -> void:
	for id in todos:
		var acerto := acertaron.has(id)
		var p = mesa.personaje_de(id)
		mesa.set_cartel(id, ("✔ " if acerto else "") + str(todos[id]), COLOR_ACIERTO if acerto else COLOR_AFUERA)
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
