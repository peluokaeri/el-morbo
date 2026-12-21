extends Minijuego
## Minijuego 3: "El impostor". Sin papeles en la frente.
## - Al empezar, a cada uno le sale en el medio de SU pantalla lo que le tocó: todos tienen el mismo
##   famoso, menos el impostor, que ve "SOS EL IMPOSTOR". 15 segundos para leerlo. Nadie ve el de los demás.
##   (Después se puede volver a ver: mirá tu anotador + E.)
## - Arranca alguien al azar (cada ronda uno distinto) y en sentido del reloj cada uno tiene
##   60 segundos para decir UNA palabra relacionada con el famoso. ENTER pasa el turno.
##   El impostor no lo sabe: tiene que chamuyar.
## - Cuando todos dijeron su palabra: votación de 2 minutos. Mirás a quien creés que es el
##   impostor y apretás E: tu personaje lo señala. Cuando votaron todos (o se acaba el tiempo),
##   al más votado le explota la cabeza. Empate o sin votos: no muere nadie.
## - Si era el impostor, ganan los inocentes. Si no, otra vuelta de palabras y otra votación.
##   Si quedan solo el impostor y uno más, gana el impostor.

const TIEMPO_LEER := 15.0
const TIEMPO_PALABRA := 60.0
const TIEMPO_VOTO := 120.0
const DEMORA_FINAL := 7.0
const DEMORA_ESPECTADOR := 3.2
const ANGULO_MIRAR := 0.26
const ANGULO_VOTO := 0.18
const COLOR_MARCADOR := Color(0.1, 0.12, 0.45)
const COLOR_AFUERA := Color(0.6, 0.08, 0.05)
const COLOR_ACIERTO := Color(0.05, 0.45, 0.1)

static var _ultimo_inicio := 0     ## quién arrancó la ronda anterior (para que no repita)

var fase := ""                     ## "leer", "palabras", "votar", "fin"
var vivos: Array = []
var votos: Dictionary = {}         ## votante -> votado
var _mi_texto := ""                ## lo que dice mi hoja (solo en mi PC)
var _impostor := 0                 ## solo host
var _famoso := ""                  ## solo host
var _inicio := 0                   ## solo host: quién arranca cada vuelta de palabras
var _hablaron := 0                 ## solo host: cuántos dijeron palabra en esta vuelta
var _t_fase := 0.0
var _seg_mostrado := -1
var _mirando_a := 0
var _ver_hasta := 0.0              ## hasta cuándo se muestra mi papel otra vez (palabras/votación)


func _al_preparar() -> void:
	tiempo_turno = 0.0
	vivos = orden.duplicate()
	for id in orden:
		var p = mesa.personaje_de(id)
		if p:
			p.set_cartel("")
			p.set_intentos(0, 0)
			p.set_texto_anotador("")
	Sonidos.tocar("mi_turno")


func _al_iniciar_servidor() -> void:
	var lista := Famosos.cargar()
	_famoso = lista[randi() % lista.size()]["nombre"]
	_impostor = orden[randi() % orden.size()]
	for id in orden:
		var texto := "IMPOSTOR" if id == _impostor else _famoso
		if id == yo():
			_tu_hoja(texto)
		else:
			_tu_hoja.rpc_id(id, texto)
	# Arranca alguien distinto al de la ronda anterior
	var candidatos: Array = orden.duplicate()
	if candidatos.size() > 1:
		candidatos.erase(_ultimo_inicio)
	_inicio = candidatos[randi() % candidatos.size()]
	_ultimo_inicio = _inicio
	_set_fase.rpc("leer", TIEMPO_LEER, vivos, 0)


func _exit_tree() -> void:
	if mesa == null:
		return
	mesa.set_aviso("")
	mesa.ocultar_rol()
	for p in mesa.personajes.values():
		p.mostrar_prompt(false)
		p.set_texto_anotador("")
		p.soltar_papel()
		p.terminar_gesto()


# --- Fases --------------------------------------------------------------------------

## Host: pasa a la siguiente fase. turno = a quién le toca hablar (en "palabras").
@rpc("authority", "call_local", "reliable")
func _set_fase(nueva: String, segundos: float, vivos_: Array, turno: int) -> void:
	fase = nueva
	vivos = vivos_
	restante = segundos
	_t_fase = 0.0
	_seg_mostrado = -1
	_tiempo_vencido = false
	turno_idx = orden.find(turno) if turno != 0 else -1
	mesa.resaltar_turno(turno)
	var p = mesa.personaje_de(yo())
	match fase:
		"leer":
			_mostrar_mi_rol()
		"palabras":
			mesa.ocultar_rol()
			if turno == yo():
				Sonidos.tocar("mi_turno")
			else:
				Sonidos.tocar("turno", -8.0)
		"votar":
			votos = {}
			mesa.ocultar_rol()
			Sonidos.tocar("mi_turno")
			for q in mesa.personajes.values():
				q.set_texto_anotador("")
	_actualizar_aviso()


func _process(delta: float) -> void:
	if mesa == null or fase == "" or fase == "fin":
		return
	restante = maxf(restante - delta, 0.0)
	_t_fase += delta
	var seg := int(ceil(restante))
	if seg != _seg_mostrado:
		_seg_mostrado = seg
		_actualizar_aviso()
		if fase == "palabras":
			var pt = mesa.personaje_de(jugador_de_turno())
			if pt:
				pt.set_texto_anotador("Palabra %d:%02d" % [seg / 60, seg % 60])
		if seg <= 5 and seg > 0 and (fase != "palabras" or es_mi_turno()):
			Sonidos.tocar("tic", -6.0)
	if multiplayer.is_server() and restante <= 0.0 and not _tiempo_vencido:
		_tiempo_vencido = true
		_fin_de_tiempo()
	if _ver_hasta > 0.0 and fase != "leer":
		_ver_hasta -= delta
		if _ver_hasta <= 0.0:
			mesa.ocultar_rol()
	var p = mesa.personaje_de(yo())
	if p == null:
		return
	var vivo := vivos.has(yo())
	if fase == "votar":
		_mirando_a = _a_quien_miro() if vivo and not votos.has(yo()) else 0
		p.mostrar_prompt(false)
	else:
		_mirando_a = 0
		p.mostrar_prompt(vivo and _mi_texto != "" and fase == "palabras" and p.puede_agarrar() and _mirando_anotador(p))


func _actualizar_aviso() -> void:
	var seg := int(ceil(restante))
	var reloj := "%d:%02d" % [seg / 60, seg % 60]
	var vivo := vivos.has(yo())
	var t := ""
	match fase:
		"leer":
			t = "Leé lo que te tocó (%s)" % reloj
			mesa.set_reloj_rol("Se cierra en %d s" % seg)
		"palabras":
			var id := jugador_de_turno()
			if id == yo():
				t = "TE TOCA (%s): decí UNA palabra sobre tu famoso y ENTER para pasar" % reloj
			else:
				t = "Turno de %s (%s): escuchá su palabra" % [Red.nombre_de(id), reloj]
		"votar":
			if not vivo:
				t = "Votación (%s)" % reloj
			elif votos.has(yo()):
				t = "Votaste a %s. Esperando a los demás (%s)" % [Red.nombre_de(votos[yo()]), reloj]
			elif _mirando_a != 0:
				t = "VOTACIÓN (%s): E para votar a %s" % [reloj, Red.nombre_de(_mirando_a)]
			else:
				t = "VOTACIÓN (%s): mirá al que creés que es el impostor y apretá E" % reloj
	mesa.set_aviso(t)


## Host: se terminó el tiempo de la fase.
func _fin_de_tiempo() -> void:
	match fase:
		"leer":
			_hablaron = 0
			_set_fase.rpc("palabras", TIEMPO_PALABRA, vivos, _inicio)
		"palabras":
			_siguiente_palabra()
		"votar":
			_contar_votos()


## Host: pasa la palabra al siguiente vivo; si ya hablaron todos, a votar.
func _siguiente_palabra() -> void:
	_hablaron += 1
	if _hablaron >= vivos.size():
		_set_fase.rpc("votar", TIEMPO_VOTO, vivos, 0)
		return
	var n := orden.size()
	var idx := orden.find(jugador_de_turno())
	for paso in range(1, n + 1):
		var otro: int = orden[(idx + paso) % n]
		if vivos.has(otro):
			_set_fase.rpc("palabras", TIEMPO_PALABRA, vivos, otro)
			return


func _contar_votos() -> void:
	if fase != "votar":
		return
	var cuenta := {}
	for v in votos.values():
		cuenta[v] = cuenta.get(v, 0) + 1
	var mas := 0
	var elegido := 0
	var empate := false
	for id in cuenta:
		if cuenta[id] > mas:
			mas = cuenta[id]
			elegido = id
			empate = false
		elif cuenta[id] == mas:
			empate = true
	fase = "fin"
	if elegido == 0 or empate:
		_resultado_voto.rpc(0, false, cuenta)
		await get_tree().create_timer(4.0).timeout
		_nueva_vuelta()
		return
	vivos.erase(elegido)
	var era := elegido == _impostor
	_resultado_voto.rpc(elegido, era, cuenta)
	await get_tree().create_timer(4.5).timeout
	if era:
		_terminar(false)
	elif vivos.size() <= 2:
		_terminar(true)
	else:
		_nueva_vuelta()


func _nueva_vuelta() -> void:
	if finalizado:
		return
	# La próxima vuelta la arranca el siguiente vivo después del que arrancó esta.
	var n := orden.size()
	var idx := orden.find(_inicio)
	for paso in range(1, n + 1):
		var otro: int = orden[(idx + paso) % n]
		if vivos.has(otro):
			_inicio = otro
			break
	_hablaron = 0
	_set_fase.rpc("palabras", TIEMPO_PALABRA, vivos, _inicio)


func _terminar(gano_impostor: bool) -> void:
	if finalizado:
		return
	var puntos := {}
	for id in orden:
		if gano_impostor:
			puntos[id] = orden.size() if id == _impostor else 0
		else:
			puntos[id] = 0 if id == _impostor else (3 if vivos.has(id) else 1)
	_revelar.rpc(_impostor, _famoso, gano_impostor)
	await finalizar(puntos, DEMORA_FINAL)
	Juego.volver_al_lobby()


func _al_salir(id: int) -> void:
	vivos.erase(id)
	votos.erase(id)
	if finalizado:
		return
	if id == _impostor:
		_terminar(false)
	elif vivos.size() <= 2:
		_terminar(true)
	elif fase == "palabras" and id == jugador_de_turno():
		_siguiente_palabra()
	elif fase == "votar" and votos.size() >= vivos.size():
		_contar_votos()


# --- Entrada local --------------------------------------------------------------------

func _mirando_anotador(p) -> bool:
	var cam: Camera3D = mesa.camara()
	if cam == null or mesa.mouse_libre():
		return false
	var al: Vector3 = (p.posicion_anotador() - cam.global_position).normalized()
	return (-cam.global_basis.z).angle_to(al) < ANGULO_MIRAR


## A qué jugador vivo estoy mirando (para votar).
func _a_quien_miro() -> int:
	var cam: Camera3D = mesa.camara()
	if cam == null or mesa.mouse_libre():
		return 0
	var mejor := 0
	var mejor_ang := ANGULO_VOTO
	for id in vivos:
		if id == yo():
			continue
		var q = mesa.personaje_de(id)
		if q == null:
			continue
		var al: Vector3 = (q.posicion_ojos() - cam.global_position).normalized()
		var ang := (-cam.global_basis.z).angle_to(al)
		if ang < mejor_ang:
			mejor_ang = ang
			mejor = id
	return mejor


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var p = mesa.personaje_de(yo())
	if p == null or not vivos.has(yo()):
		return
	var k: int = event.keycode
	match fase:
		"leer", "palabras":
			if mesa.rol_visible() and fase == "palabras" and (k == KEY_E or k == KEY_ESCAPE):
				_ver_hasta = 0.0
				mesa.ocultar_rol()
				get_viewport().set_input_as_handled()
			elif k == KEY_E and fase == "palabras" and p.puede_agarrar() and _mirando_anotador(p):
				_mostrar_mi_rol()   # solo en mi PC: los demás no ven nada
				_ver_hasta = 4.0
				get_viewport().set_input_as_handled()
			elif (k == KEY_ENTER or k == KEY_KP_ENTER) and fase == "palabras" and es_mi_turno():
				_srv_listo.rpc_id(1)
				get_viewport().set_input_as_handled()
		"votar":
			if k == KEY_E and not votos.has(yo()) and _mirando_a != 0:
				_srv_votar.rpc_id(1, _mirando_a)
				get_viewport().set_input_as_handled()


# --- Host ---------------------------------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func _srv_listo() -> void:
	if multiplayer.is_server() and fase == "palabras" and quien_llama() == jugador_de_turno():
		_siguiente_palabra()


@rpc("any_peer", "call_local", "reliable")
func _srv_votar(a: int) -> void:
	if not multiplayer.is_server() or fase != "votar":
		return
	var id := quien_llama()
	if not vivos.has(id) or not vivos.has(a) or a == id or votos.has(id):
		return
	_voto.rpc(id, a)
	if votos.size() >= vivos.size():
		_contar_votos()


# --- Host -> todos ---------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _tu_hoja(texto: String) -> void:
	_mi_texto = texto
	if fase == "leer":
		_mostrar_mi_rol()


## Lo que me tocó, en el medio de mi pantalla.
func _mostrar_mi_rol() -> void:
	if _mi_texto == "" or not vivos.has(yo()):
		return
	var reloj := "" if fase == "leer" else "E / Esc: cerrar"
	if _mi_texto == "IMPOSTOR":
		mesa.mostrar_rol("Te tocó...", "SOS EL IMPOSTOR", "No sabés quién es el famoso. Escuchá a los demás y chamuyá.", Color(0.9, 0.15, 0.1), reloj)
	else:
		mesa.mostrar_rol("Tu famoso es", _mi_texto, "Uno de la mesa es el impostor y no lo sabe. Que no te descubra.", Color(0.95, 0.85, 0.45), reloj)


@rpc("authority", "call_local", "reliable")
func _voto(votante: int, votado: int) -> void:
	votos[votante] = votado
	var p = mesa.personaje_de(votante)
	if p:
		# Lo señala con el dedo (las manos siguen a la cabeza, que lo está mirando).
		p.hacer_gesto("senalar", true)
		p.set_texto_anotador("Votó a %s" % Red.nombre_de(votado))
	Sonidos.tocar("pasar", -4.0)
	_actualizar_aviso()


@rpc("authority", "call_local", "reliable")
func _resultado_voto(elegido: int, era: bool, cuenta: Dictionary) -> void:
	fase = "fin"
	for q in mesa.personajes.values():
		q.terminar_gesto()
	for id in cuenta:
		var q = mesa.personaje_de(id)
		if q:
			q.set_texto_anotador("%d voto%s" % [cuenta[id], "" if cuenta[id] == 1 else "s"], COLOR_AFUERA)
	if elegido == 0:
		mesa.set_aviso("Empate: no se va nadie. Otra vuelta de palabras.")
		Sonidos.tocar("error", -6.0)
		return
	vivos.erase(elegido)
	var nombre := Red.nombre_de(elegido)
	mesa.set_aviso("%s se va... %s" % [nombre, "¡ERA EL IMPOSTOR!" if era else "y era inocente."])
	var p = mesa.personaje_de(elegido)
	if p:
		p.explotar()
	if elegido == yo():
		Micro.muerto = true
		mesa._actualizar_controles()
		get_tree().create_timer(p.INFLADO_SEG + DEMORA_ESPECTADOR if p else 3.0).timeout.connect(func():
			if is_instance_valid(mesa) and Micro.muerto:
				mesa.set_espectador(true))


@rpc("authority", "call_local", "reliable")
func _revelar(impostor: int, famoso: String, gano_impostor: bool) -> void:
	fase = "fin"
	mesa.set_aviso("")
	mesa.ocultar_rol()
	for id in orden:
		var q = mesa.personaje_de(id)
		if q:
			q.set_texto_anotador("IMPOSTOR" if id == impostor else famoso, COLOR_AFUERA if id == impostor else COLOR_ACIERTO)
	var titulo := "¡Ganó el impostor!" if gano_impostor else "¡Ganaron los inocentes!"
	mesa.cartel_final(titulo, "El impostor era %s · el famoso: %s" % [Red.nombre_de(impostor), famoso], DEMORA_FINAL - 1.2)
	Sonidos.tocar("fin")
