extends Minijuego
## Minijuego 3: "El impostor". Sin papeles en la frente.
## - Al empezar, a cada uno le sale en el medio de SU pantalla lo que le tocó: todos tienen el mismo
##   famoso, menos el impostor, que ve "SOS EL IMPOSTOR". 15 segundos para leerlo. Nadie ve el de los demás.
##   (Después se puede volver a ver: mirá tu anotador + E.)
## - Arranca alguien al azar (cada ronda uno distinto) y en sentido del reloj cada uno tiene
##   60 segundos para decir UNA palabra relacionada con el famoso. ENTER pasa el turno.
##   El impostor no lo sabe: tiene que chamuyar.
## - Cuando todos dijeron su palabra (una vuelta): 1:30 de debate y después 1:00 de votación
##   (se puede seguir hablando). Mirás a quien creés que es el impostor y apretás E: tu personaje
##   lo señala y le aparece la marca. Podés cambiar el voto con E mirando a otro. Si votaron
##   todos, se corta antes. Al más votado le explota la cabeza. Empate o sin votos: no muere nadie.
## - No hay papel en la mesa: lo que te tocó lo volvés a ver con Q.
## - Si era el impostor, ganan los inocentes. Si no, otra vuelta de palabras y otra votación.
##   Si quedan solo el impostor y uno más, gana el impostor.

const TIEMPO_LEER := 15.0
const TIEMPO_PALABRA := 60.0
const TIEMPO_DEBATE := 90.0
const TIEMPO_VOTO := 60.0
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
var _listos: Dictionary = {}       ## debate: los que apretaron Enter para votar ya
var _mi_texto := ""                ## lo que dice mi hoja (solo en mi PC)
var _impostor := 0                 ## solo host
var _famoso := ""                  ## solo host
var _inicio := 0                   ## solo host: quién arranca cada vuelta de palabras
var _dijeron: Dictionary = {}      ## solo host: los que ya dijeron su palabra en esta vuelta
var _pend: Array = []              ## solo host: [fase, segundos, turno] que quedó frenada por un corte
var _t_fase := 0.0
var _seg_mostrado := -1
var _mirando_a := 0
var _ver_hasta := 0.0              ## hasta cuándo se muestra mi papel otra vez (palabras/votación)
var _marcas: Dictionary = {}       ## id votado -> Label3D con la cantidad de votos (lo ven todos)
var _mi_marca: Label3D = null      ## "TU VOTO" arriba del que voté (solo en mi PC)


func _al_preparar() -> void:
	tiempo_turno = 0.0
	usa_boton = true
	vivos = orden.duplicate()
	for id in orden:
		var p = mesa.personaje_de(id)
		if p:
			p.set_cartel("")
			p.set_intentos(0, 0)
			p.set_texto_anotador("")
			p.set_anotador_visible(false)   # en este modo no hay papel en la mesa
	Sonidos.tocar("mi_turno")


func _al_iniciar_servidor() -> void:
	var lista := Famosos.cargar(Famosos.apagadas())
	_famoso = lista[randi() % lista.size()]["nombre"]
	_impostor = orden[randi() % orden.size()]
	for id in orden:
		var texto := "IMPOSTOR" if id == _impostor else _famoso
		if id == yo():
			_tu_hoja(texto)
		elif Red.alcanzable(id):
			_tu_hoja.rpc_id(Red.par(id), texto)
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
	mesa.set_turno_grande("")
	_borrar_marcas()
	for p in mesa.personajes.values():
		p.set_anotador_visible(true)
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
	_boton_apretado = false   # si no, el botón andaba solo en la primera vuelta de palabras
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
		"debate":
			_listos = {}
			mesa.ocultar_rol()
			Sonidos.tocar("mi_turno")
		"votar":
			votos = {}
			_borrar_marcas()
			Sonidos.tocar("mi_turno")
	_actualizar_aviso()


func _process(delta: float) -> void:
	if mesa == null or finalizado:
		return
	if esperando_a != 0:
		_paso_espera(delta)
		return
	if fase == "" or fase == "fin":
		return
	restante = maxf(restante - delta, 0.0)
	_t_fase += delta
	var seg := int(ceil(restante))
	if seg != _seg_mostrado:
		_seg_mostrado = seg
		_actualizar_aviso()
		if fase == "palabras" and mesa.boton:
			mesa.boton.set_texto("%d:%02d" % [seg / 60, seg % 60])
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
	p.mostrar_prompt(false)
	var antes := _mirando_a
	_mirando_a = _a_quien_miro() if fase == "votar" and vivo else 0
	if _mirando_a == votos.get(yo(), -1):
		_mirando_a = 0
	if antes != _mirando_a:
		_actualizar_aviso()


func _actualizar_aviso() -> void:
	if esperando_a != 0:
		return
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
			if id == yo() and vivo:
				mesa.set_turno_grande("TE TOCA · %s" % reloj, "Decí UNA palabra y pasá con el botón rojo · Q: ver lo tuyo", seg <= 10)
			else:
				mesa.set_turno_grande("Turno de %s · %s" % [Red.nombre_de(id), reloj], "Escuchá su palabra · Q: ver lo tuyo" if vivo else "")
		"debate":
			var pide := ""
			if vivo:
				pide = "  ·  Ya pediste votar (%d/%d)" % [_listos.size(), _presentes().size() / 2 + 1] if _listos.has(yo()) else "  ·  Enter: votar ya"
			mesa.set_turno_grande("DEBATE · %s" % reloj, "Hablen: ¿quién es el impostor?" + pide + ("  ·  Q: ver lo tuyo" if vivo else ""), seg <= 10)
		"votar":
			var sub := ""
			if not vivo:
				sub = "Los muertos no votan"
			elif _mirando_a != 0:
				sub = ("E: cambiar tu voto a %s" if votos.has(yo()) else "E: votar a %s") % Red.nombre_de(_mirando_a)
			elif votos.has(yo()):
				sub = "Votaste a %s · mirá a otro y E para cambiar" % Red.nombre_de(votos[yo()])
			else:
				sub = "Mirá al que creés que es el impostor y apretá E"
			mesa.set_turno_grande("VOTACIÓN · %s  (%d/%d)" % [reloj, votos.size(), _cuantos_votan()], sub, seg <= 10)
		_:
			mesa.set_turno_grande("")
	mesa.set_aviso(t)


## Host: se terminó el tiempo de la fase.
func _fin_de_tiempo() -> void:
	match fase:
		"leer":
			_dijeron = {}
			_ir_a("palabras", TIEMPO_PALABRA, _proximo_a_hablar(orden.find(_inicio)))
		"palabras":
			_siguiente_palabra()
		"debate":
			_ir_a("votar", TIEMPO_VOTO, 0)
		"votar":
			_contar_votos()


## Host: pasa la palabra al siguiente; si ya hablaron todos, a debatir.
## dijo = false: no la dijo (se le cortó); si vuelve en esta misma vuelta, le toca igual.
func _siguiente_palabra(dijo := true) -> void:
	var id := jugador_de_turno()
	if dijo and id != 0:
		_dijeron[id] = true
	_ir_a("palabras", TIEMPO_PALABRA, _proximo_a_hablar(orden.find(id) + 1))


## Host: el primero, desde ese lugar de la ronda, que está y todavía no dijo su palabra (0 = nadie).
func _proximo_a_hablar(desde: int) -> int:
	for paso in orden.size():
		var id: int = orden[posmod(desde + paso, orden.size())]
		if vivos.has(id) and not Red.caido(id) and not _dijeron.has(id):
			return id
	return 0


## Host: arranca una fase, o la deja frenada si con los que se cayeron no alcanza la gente.
func _ir_a(nueva: String, segundos: float, turno: int) -> void:
	var falta := _falta_gente()
	if falta != 0:
		_pend = [nueva, segundos, turno]
		_esperando.rpc(falta, ESPERA_JUEGO_SEG)
	elif nueva == "palabras" and turno == 0:
		_set_fase.rpc("debate", TIEMPO_DEBATE, vivos, 0)
	else:
		_set_fase.rpc(nueva, segundos, vivos, turno)


# --- Cortes (ver Minijuego) ---------------------------------------------------------------

func en_carrera(id: int) -> bool:
	return vivos.has(id)


func minimo_presentes() -> int:
	return 3   # con dos no hay votación posible


func _presentes() -> Array:
	return vivos.filter(func(i): return not Red.caido(i))


func _cuantos_votan() -> int:
	return vivos.filter(func(i): return votos.has(i) or not Red.caido(i)).size()


## Host: ya votaron todos los que están.
func _todos_votaron() -> bool:
	return not votos.is_empty() and _presentes().all(func(i): return votos.has(i))


func revisar_caidos() -> void:
	if finalizado or esperando_a != 0 or fase == "" or fase == "fin":
		return   # entre una fase y otra lo revisa _ir_a
	var falta := _falta_gente()
	if falta != 0:
		_pausar(falta, true)
		return
	match fase:
		"palabras":
			if Red.caido(jugador_de_turno()):
				_siguiente_palabra(false)
		"debate":
			if _listos.size() * 2 > _presentes().size():
				_ir_a("votar", TIEMPO_VOTO, 0)
		"votar":
			if _todos_votaron():
				_contar_votos()


func _guardar_turno() -> void:
	_pend = [fase, restante, jugador_de_turno()]


func _reanudar() -> void:
	if _pend.is_empty():
		return
	var p := _pend
	_pend = []
	var turno: int = p[2]
	if p[0] == "palabras" and (turno == 0 or not vivos.has(turno) or Red.caido(turno)):
		turno = _proximo_a_hablar(orden.find(turno) + 1)
	_ir_a(p[0], maxf(p[1], 15.0), turno)


func _al_pausar() -> void:
	mesa.ocultar_rol()


func _estado_extra(id: int) -> Dictionary:
	var hoja := ""   # el que mira de afuera no sabe quién es el impostor
	if orden.has(id) and _famoso != "":
		hoja = "IMPOSTOR" if id == _impostor else _famoso
	return {"fase": fase, "vivos": vivos, "votos": votos, "listos": _listos, "hoja": hoja}


func _al_restaurar(e: Dictionary) -> void:
	_mi_texto = e["hoja"]
	if e["fase"] == "":
		return
	if e["fase"] == "fin" or esperando_a != 0:
		fase = e["fase"]
		vivos = e["vivos"]
		return
	_set_fase(e["fase"], restante, e["vivos"], jugador_de_turno())
	_listos = e["listos"]
	votos = e["votos"]
	_actualizar_marcas()
	_actualizar_aviso()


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
	if not vivos.has(_impostor):   # se lo sacó de la partida mientras se veía el resultado
		_terminar(false)
		return
	if vivos.size() <= 2:
		_terminar(true)
		return
	# La próxima vuelta la arranca el siguiente vivo después del que arrancó esta.
	var n := orden.size()
	var idx := orden.find(_inicio)
	for paso in range(1, n + 1):
		var otro: int = orden[(idx + paso) % n]
		if vivos.has(otro):
			_inicio = otro
			break
	_dijeron = {}
	_ir_a("palabras", TIEMPO_PALABRA, _proximo_a_hablar(orden.find(_inicio)))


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
	if mesa.premios:
		for id in orden:
			if vivos.has(id) and (id == _impostor) == gano_impostor:
				mesa.premios.gano(id)
	await finalizar(puntos, DEMORA_FINAL)
	Juego.fin_de_minijuego()


func _al_salir(id: int) -> bool:
	vivos.erase(id)
	votos.erase(id)
	if finalizado or (fase == "fin" and _pend.is_empty()):
		return true   # se está viendo un resultado: después sigue _nueva_vuelta
	if id == _impostor:
		_terminar(false)
		return true
	if vivos.size() <= 2:
		_terminar(true)
		return true
	return false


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
	if k == KEY_Q and fase != "leer" and fase != "fin":
		if mesa.rol_visible():
			_ver_hasta = 0.0
			mesa.ocultar_rol()
		else:
			_mostrar_mi_rol()   # solo en mi PC: los demás no ven nada
			_ver_hasta = 4.0
		get_viewport().set_input_as_handled()
		return
	match fase:
		"palabras":
			if k == KEY_E and intentar_boton():
				get_viewport().set_input_as_handled()
			elif (k == KEY_ENTER or k == KEY_KP_ENTER) and es_mi_turno():
				_srv_listo.rpc_id(1)
				get_viewport().set_input_as_handled()
		"debate":
			# Enter = "ya está, votemos". Cuando la mayoría lo pide, se corta el debate (pelu, 2026-12-28).
			if (k == KEY_ENTER or k == KEY_KP_ENTER) and vivos.has(yo()) and not _listos.has(yo()):
				_srv_a_votar.rpc_id(1)
				get_viewport().set_input_as_handled()
		"votar":
			if k == KEY_E and _mirando_a != 0:
				_srv_votar.rpc_id(1, _mirando_a)
				get_viewport().set_input_as_handled()


# --- Host ---------------------------------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func _srv_listo() -> void:
	if multiplayer.is_server() and fase == "palabras" and quien_llama() == jugador_de_turno():
		_siguiente_palabra()


func bloquea_eventos() -> bool:
	return super() or fase == "votar" or fase == "fin"


func boton_habilitado() -> bool:
	return super.boton_habilitado() and fase == "palabras" and vivos.has(yo())


func _al_apretar_boton(_id: int) -> void:
	if fase == "palabras":
		_siguiente_palabra()


@rpc("any_peer", "call_local", "reliable")
func _srv_votar(a: int) -> void:
	if not multiplayer.is_server() or fase != "votar" or esperando_a != 0:
		return
	var id := quien_llama()
	if not vivos.has(id) or not vivos.has(a) or a == id or votos.get(id, 0) == a:
		return
	_voto.rpc(id, a)
	# Termina cuando votaron todos o cuando alguien ya tiene la mayoría (si son 3 y 2 votan al
	# mismo, no hace falta esperar el minuto).
	if _todos_votaron() or _hay_mayoria():
		_contar_votos()


## Host: alguien tiene más de la mitad de los votos posibles.
func _hay_mayoria() -> bool:
	var cuenta := {}
	for v in votos.values():
		cuenta[v] = cuenta.get(v, 0) + 1
	for c in cuenta.values():
		if c * 2 > vivos.size():
			return true
	return false


@rpc("any_peer", "call_local", "reliable")
func _srv_a_votar() -> void:
	if not multiplayer.is_server() or fase != "debate" or esperando_a != 0:
		return
	var id := quien_llama()
	if not vivos.has(id):
		return
	_listos_votar.rpc(id)
	if _listos.size() * 2 > _presentes().size():
		_ir_a("votar", TIEMPO_VOTO, 0)


@rpc("authority", "call_local", "reliable")
func _listos_votar(id: int) -> void:
	_listos[id] = true
	if id != yo():
		mesa.aviso_temporal("%s quiere votar ya (%d/%d)" % [Red.nombre_de(id), _listos.size(), _presentes().size() / 2 + 1])
	_actualizar_aviso()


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
	var reloj := "" if fase == "leer" else "Q: cerrar"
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
	_actualizar_marcas()
	if votante == yo():
		Sonidos.tocar("acierto", -6.0)
	else:
		Sonidos.tocar("pasar", -6.0)
	_actualizar_aviso()


## Arriba de cada votado: cuántos votos tiene (lo ven todos). Arriba del que voté yo: "TU VOTO".
func _actualizar_marcas() -> void:
	var cuenta := {}
	for v in votos.values():
		cuenta[v] = cuenta.get(v, 0) + 1
	for id in _marcas.keys():
		if not cuenta.has(id):
			_marcas[id].queue_free()
			_marcas.erase(id)
	for id in cuenta:
		var q = mesa.personaje_de(id)
		if q == null:
			continue
		if not _marcas.has(id):
			_marcas[id] = _crear_marca(Color(1.0, 0.4, 0.3), 64)
		var m: Label3D = _marcas[id]
		m.text = "%d voto%s" % [cuenta[id], "" if cuenta[id] == 1 else "s"]
		m.global_position = q.posicion_ojos() + Vector3(0, 0.42, 0)
	var mio: int = votos.get(yo(), 0)
	if mio != 0 and mesa.personaje_de(mio):
		if _mi_marca == null:
			_mi_marca = _crear_marca(Color(1.0, 0.85, 0.3), 80)
			_mi_marca.text = "▼ TU VOTO ▼"
		_mi_marca.global_position = mesa.personaje_de(mio).posicion_ojos() + Vector3(0, 0.62, 0)
		_mi_marca.scale = Vector3.ONE * 1.6
		var tw := _mi_marca.create_tween()
		tw.tween_property(_mi_marca, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	elif _mi_marca:
		_mi_marca.queue_free()
		_mi_marca = null


func _crear_marca(color: Color, tam: int) -> Label3D:
	var l := Label3D.new()
	l.font_size = tam
	l.pixel_size = 0.0022
	l.outline_size = 18
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = color
	mesa.add_child(l)
	return l


func _borrar_marcas() -> void:
	for m in _marcas.values():
		if is_instance_valid(m):
			m.queue_free()
	_marcas.clear()
	if _mi_marca:
		_mi_marca.queue_free()
		_mi_marca = null


@rpc("authority", "call_local", "reliable")
func _resultado_voto(elegido: int, era: bool, cuenta: Dictionary) -> void:
	fase = "fin"
	mesa.set_turno_grande("")
	_borrar_marcas()
	for q in mesa.personajes.values():
		q.terminar_gesto()
	for id in cuenta:
		var q = mesa.personaje_de(id)
		if q:
			q.set_texto_anotador("%d voto%s" % [cuenta[id], "" if cuenta[id] == 1 else "s"], COLOR_AFUERA)
	if elegido == 0:
		mesa.cartel_final("Empate: no se va nadie", "Otra vuelta de palabras", 2.6)
		Sonidos.tocar("error", -6.0)
		return
	vivos.erase(elegido)
	var nombre := Red.nombre_de(elegido)
	mesa.cartel_final("%s se va..." % nombre, "¡ERA EL IMPOSTOR!" if era else "...y era inocente.", 3.0)
	var p = mesa.personaje_de(elegido)
	if p:
		p.explotar()
	if elegido == yo():
		Micro.morir_tras(p.INFLADO_SEG if p else 0.0)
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
			q.set_cartel("IMPOSTOR" if id == impostor else famoso, COLOR_AFUERA if id == impostor else COLOR_ACIERTO)
	var titulo := "¡Ganó el impostor!" if gano_impostor else "¡Ganaron los inocentes!"
	mesa.cartel_final(titulo, "El impostor era %s · el famoso: %s" % [Red.nombre_de(impostor), famoso], DEMORA_FINAL - 1.2)
	get_tree().call_group("bodegon", "set_animo", "gana", 5.0)
	Sonidos.tocar("fin")
