extends Node
## Más eventos (pelu, 2026-12-28). Hijo "Uno" de Eventos en todas las PC; el host decide.
## En el sorteo: Modorra, La silla coja y Feliz cumpleaños (le tocan a uno).
## Sorpresas: Se quema la parrilla (se ve el humo) y El vendedor. El gol se sacó (pelu, 2026-12-29).
## Cada uno se juega en la PC del que le tocó y avisa al host cómo le fue.

const PJ := preload("res://scripts/personaje.gd")

const MODORRA_SEG := 30.0
const MODORRA_CIERRA := 0.09        ## cuánto se cierran los ojos por segundo (al principio)
const MODORRA_ABRE := 0.0016        ## cuánto abre cada pixel de mouse
const MODORRA_DUERME := 8.0
const MODORRA_ENVIO := 0.1          ## cada cuánto les cuenta a los demás cómo tiene los ojos
const MODORRA_CABEZA := 0.35        ## cuánto se le va la cabeza con los ojos casi cerrados
const SILLA_SEG := 25.0
const SILLA_PISO := 10.0            ## segundos mirando desde el piso
const SILLA_LADEO := 0.35           ## radianes cuando está por caerse
## Qué tan difícil es: subir o bajar SOLO este número (de a 0.1). Con 1.0, probado con jugadores
## simulados: el muy atento casi no se cae, el común se cae más o menos la mitad de las veces y el
## distraído casi siempre (pelu, 2026-12-30: antes era muy difícil caerse). Para volver a medirlo:
## herramientas-prueba/volver/silla.py
const SILLA_DIFICULTAD := 1.0
const SILLA_ARRANQUE := 4.0         ## segundos hasta que las ráfagas llegan a toda fuerza
const SILLA_INESTABLE := 1.5        ## cuánto te tira para el lado al que ya estás ladeado
const SILLA_RAFAGA := 1.2
const SILLA_RAFAGA_MIN := 0.4       ## la más floja, contra 1 la más fuerte
const SILLA_CADA := 0.8             ## ráfagas nuevas por segundo
const SILLA_TECLA := 1.8
const SILLA_FRENO := 1.7
const CUMPLE_SEG := 12.0
const CUMPLE_VELAS := 5
const CUMPLE_SOPLO := 0.35          ## segundos soplando el micrófono por vela
const CUMPLE_TORTAZO := 8.0
const PARRILLA_SEG := 40.0          ## tope: si no lo sacan entre todos, se va solo acá
const PARRILLA_LLENA := 4.0         ## segundos hasta que tapa todo (pelu, 2026-12-30: no llegaba a tapar)
const PARRILLA_VUELVE := 0.04       ## cuánto vuelve por segundo a una zona ya soplada...
const PARRILLA_CONTAGIO := 0.08     ## ...más esto por el humo que le queda al resto: hay que seguir soplando
const PARRILLA_SOPLO := 0.5         ## cuánto limpia de SU zona cada segundo que sopla uno
const PARRILLA_MOUSE := 0.45        ## sacudir el mouse limpia esta parte de lo que limpia soplar
const PARRILLA_LIMPIO := 0.1        ## cuando todos están por debajo de esto, se terminó
const PARRILLA_AFUERA := 0.5        ## cuánto les tapa a los muertos, que miran de afuera
const VENDEDOR_SEG := 30.0           ## si no le decís que no, se queda hasta acá
const VENDEDOR_NOES := 3             ## veces que hay que negar con la cabeza
const VENDEDOR_ESCALA := 0.2          ## tamaño de rata de verdad: unos 25 cm parada (pelu, 2026-12-28)
const VENDEDOR_VEL := 0.9            ## m/s por el piso (corre como rata)
const VENDEDOR_VEL_MESA := 0.35      ## m/s arriba de la mesa
const VENDEDOR_VEL_OFENDIDO := 1.1
const VENDEDOR_PUERTA := Vector3(4.3, 0.0, 1.7)
const VENDEDOR_ADENTRO := Vector3(3.3, 0.0, 1.7)
const VENDEDOR_ALTO_MESA := 0.785    ## arriba del mantel (la tela está a 0,782)
const VENDEDOR_R_PISO := 2.05        ## radio por el que rodea la mesa (afuera de las sillas)
const VENDEDOR_R_BORDE := 1.0        ## donde cae al subirse (borde del mantel)
const VENDEDOR_R_PARADA := 0.74      ## frente al que le vende: entre la comida (< 0.62) y las manos
const VENDEDOR_ENTRE_SILLAS := 0.42  ## radianes al costado de la víctima por donde se mete
const VENDEDOR_SALTO := 0.6          ## segundos que dura el salto a la mesa
const VENDEDOR_R_PIE := 1.38         ## desde dónde salta: afuera del mantel, que cuelga hasta 1,21
const VENDEDOR_R_MANTEL := 1.24      ## radio que no se puede cruzar por debajo de la tapa
const NEGAR_AMPLITUD := 0.14         ## radianes de ida y vuelta que cuentan como "no"

var mesa: Node3D
var eventos: Node
var corriendo := ""
var _gen := 0

var _de := 0                        ## a quién le tocó (modorra, silla, cumple)
var _resultado := ""                ## host: lo que avisó el que le tocó

# Modorra
var _parpados: UiParpados
var _ojos := 0.0
var _durmiendo := 0.0
var _modorra_t := 0.0
var _ojos_envio := 0.0
var _bot_duerme := -1.0             ## host: segundo en que el bot se deja dormir (-1 = aguanta)
var _bot_aguanta := 0.6             ## host: con los ojos así de cerrados, el bot se sacude
var _bot_sacude := false

# Silla
var _x := 0.0
var _v := 0.0
var _empuje := 0.0
var _silla_envio := 0.0
var _caido_hasta := 0.0
var _silla_t := 0.0
var _equilibrio: Control             ## la barrita de equilibrio (UiEquilibrio, del hilo de la interfaz)

# Cumple
var _torta: Node3D
var _velas := 0
var _soplo := 0.0
var _tortazo: Node3D
var _crema: UiCrema

# Vendedor
var _voz: VozRata
var _rata_espera := 0.0             ## lo que le queda de saludo en la puerta
var _rata_saludo := ""
var _rata_contesta := 0.0           ## host: hasta cuándo está contestando el último "no"
var _rata: Node3D
var _rata_anim: AnimationPlayer
var _rata_ruta: PackedVector3Array = PackedVector3Array()
var _rata_vel := 0.0
var _rata_llego := false
var _rata_salto := -1.0             ## >= 0 mientras salta (0 a 1)
var _rata_desde := Vector3.ZERO
var _rata_volver: PackedVector3Array = PackedVector3Array()   ## el mismo camino al revés
var _rata_parada := Vector3.ZERO
var _noes := 0
var _neg_dir := 0
var _neg_ext := 0.0
var _neg_medias := 0

# Parrilla
var _humo: HumoMesa
var _zonas: Dictionary = {}         ## id -> cuánto humo tiene en su zona (0 a 1); lo lleva el host
var _zonas_vistas: Dictionary = {}  ## lo mismo, suavizado, para dibujar
var _soplido_t: Dictionary = {}     ## id -> hasta cuándo no vuelve a sonar su soplido
var _humo_3d: CPUParticles3D
var _parrilla_t := 0.0
var _mi_soplo := 0.0                ## local: segundos soplados desde el último envío
var _soplo_envio := 0.0
var _soplos: Dictionary = {}        ## host: id -> segundos que sopló desde el último cuadro
var _humo_envio := 0.0


# Quién tiene el micrófono prendido y abierto (lo avisa cada uno al host). Los bots, sí.
var _con_micro: Dictionary = {}


func _ready() -> void:
	_voz = VozRata.new()
	_voz.name = "VozRata"
	add_child(_voz)
	Micro.estado_cambio.connect(_avisar_micro)
	_avisar_micro.call_deferred()


func _avisar_micro() -> void:
	if is_inside_tree() and multiplayer.has_multiplayer_peer():
		_srv_micro.rpc_id(1, Micro.activo and Micro.abierto)


@rpc("any_peer", "call_local", "reliable")
func _srv_micro(si: bool) -> void:
	if multiplayer.is_server():
		var de := Red.remitente()
		_con_micro[de if de != 0 else 1] = si


func _puede_soplar(id: int) -> bool:
	if Red.es_bot(id):
		return true
	return bool(_con_micro.get(id, false))


func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


func _vivos() -> Array:
	var r: Array = []
	for id in mesa.personajes:
		if not mesa.personajes[id].explotado and Red.presente(id):
			r.append(id)
	return r


func _yo() -> int:
	return Red.mi_id()


func admite(clave: String) -> bool:
	if mesa == null or mesa.minijuego == null:
		return false
	match clave:
		"modorra", "silla", "parrilla":
			return _vivos().size() >= 1
		"cumple":
			return _vivos().any(func(i): return _puede_soplar(i))
		"vendedor":
			return _vivos().size() >= 1 and ResourceLoader.exists("res://modelos/eventos/rata_vendedora.glb")
	return false


## Host: corre el evento entero y vuelve cuando termina.
func correr(clave: String) -> void:
	if not multiplayer.is_server():
		return
	_gen += 1
	var gen := _gen
	var vivos := _vivos()
	if vivos.is_empty():
		return
	match clave:
		"modorra", "silla", "cumple":
			if clave == "cumple":
				# Solo se sopla con el micrófono: no le toca al que no tiene o está muteado.
				vivos = vivos.filter(func(i): return _puede_soplar(i))
				if vivos.is_empty():
					return
			var id: int = eventos.elegir(vivos, clave)
			_resultado = ""
			_inicio.rpc(clave, id)
			var dur: float = {"modorra": MODORRA_SEG, "silla": SILLA_SEG, "cumple": CUMPLE_SEG}[clave]
			if Red.es_bot(id):
				_bot(clave, id, dur, gen)
			var hasta := _ahora() + dur
			while _ahora() < hasta and _resultado == "":
				await _esperar(0.25)
				if gen != _gen:
					return
				if not Red.presente(id) or (mesa.personaje_de(id) and mesa.personaje_de(id).explotado):
					break
			if clave == "cumple":
				_cumple_fin.rpc(id, _resultado == "sopló")
				await _esperar(CUMPLE_TORTAZO if _resultado != "sopló" else 2.5)
			elif clave == "silla" and _resultado == "cayó":
				await _esperar(maxf(_caido_hasta - _ahora(), 0.0))
			if gen != _gen:
				return
			_fin.rpc(clave, id)
		"vendedor":
			await _vendedor_host(gen, eventos.elegir(vivos, clave))
		"parrilla":
			_parrilla.rpc(true)
			var desde := _ahora()
			var limpio := false
			while _ahora() - desde < PARRILLA_SEG and not limpio:
				await _esperar(0.25)
				if gen != _gen:
					return
				for id in _zonas:
					if Red.es_bot(id) and _parrilla_t > PARRILLA_LLENA and randf() < 0.35:
						_soplos[id] = float(_soplos.get(id, 0.0)) + 0.25   # los bots también soplan
				limpio = _parrilla_t > PARRILLA_LLENA + 1.0 and _zonas.values().all(func(h): return h <= PARRILLA_LIMPIO)
			_parrilla_fin.rpc(limpio)


## Host: los bots juegan solos (a veces les va mal).
func _bot(clave: String, id: int, dur: float, gen: int) -> void:
	match clave:
		"modorra":
			# Los ojos se los lleva el host cuadro a cuadro (_ojos_bot), así se ve cómo pelea.
			_bot_duerme = randf_range(6.0, dur - 10.0) if randf() < 0.4 else -1.0
		"silla":
			if randf() < 0.5:
				await _esperar(randf_range(5.0, dur - 3.0))
				if gen == _gen:
					_srv_aviso("cayó", id)
		"cumple":
			await _esperar(randf_range(4.0, dur + 2.0))
			if gen == _gen and corriendo == "cumple":
				_srv_aviso("sopló", id)


@rpc("any_peer", "call_local", "reliable")
func _avisar(que: String) -> void:
	if not multiplayer.is_server():
		return
	var de := Red.remitente()
	_srv_aviso(que, de if de != 0 else 1)


func _srv_aviso(que: String, de: int) -> void:
	if de != _de or corriendo == "":
		return
	match que:
		"durmió":
			_dormido.rpc(de)
		"cayó":
			if _resultado == "":
				_resultado = "cayó"
				_caido_hasta = _ahora() + SILLA_PISO
				_se_cayo.rpc(de)
		"sopló":
			if _resultado == "":
				_resultado = "sopló"


func limpiar() -> void:
	_gen += 1
	_terminar_local()
	_parrilla_local(false)
	_sacar_rata()
	corriendo = ""


func _mostrar_equilibrio(si: bool) -> void:
	if si and _equilibrio == null and ResourceLoader.exists("res://scripts/ui_equilibrio.gd"):
		_equilibrio = load("res://scripts/ui_equilibrio.gd").new()
		mesa.ui_lienzo().add_child(_equilibrio)
	if _equilibrio:
		if si:
			_equilibrio.mostrar()
			_equilibrio.poner(_x)
		else:
			_equilibrio.ocultar()


func _terminar_local() -> void:
	_mostrar_equilibrio(false)
	# El de la mesa, no personaje_de(): si ya volvieron al lobby, ese da la figura de pie.
	var p = mesa.personajes.get(_de) if mesa and _de != 0 else null
	if p:
		if p.sueno > 0.0 or p.parpados > 0.0:
			var td: Tween = p.create_tween().set_parallel()
			td.tween_property(p, "sueno", 0.0, 0.35).set_trans(Tween.TRANS_SINE)
			td.tween_property(p, "parpados", 0.0, 0.25)
		if p.caido > 0.0:
			# Se levanta de un envión junto con la silla y se acomoda con un bamboleo.
			var tw: Tween = p.create_tween()
			tw.tween_property(p, "caido", 0.0, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(p, "ladeo", -0.12 * p.caido_lado, 0.2)
			tw.tween_property(p, "ladeo", 0.05 * p.caido_lado, 0.25)
			tw.tween_property(p, "ladeo", 0.0, 0.3).set_trans(Tween.TRANS_SINE)
		else:
			p.create_tween().tween_property(p, "ladeo", 0.0, 0.4).set_trans(Tween.TRANS_SINE)
	if _parpados:
		_parpados.poner(0.0)
	_ojos = 0.0
	_durmiendo = 0.0
	if is_instance_valid(_torta):
		_torta.queue_free()
	_torta = null
	_sacar_tortazo()
	_de = 0


# --- Inicio y fin comunes --------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _inicio(clave: String, id: int) -> void:
	corriendo = clave
	_de = id
	var mio := id == _yo()
	var nombre := Red.nombre_de(id)
	match clave:
		"modorra":
			_ojos = 0.0
			_durmiendo = 0.0
			_modorra_t = 0.0
			_ojos_envio = 0.0
			_bot_sacude = false
			if mio:
				if _parpados == null:
					_parpados = UiParpados.new()
					mesa.ui_lienzo().add_child(_parpados)
				mesa.ui_lienzo().move_child(_parpados, 0)
				eventos.poner_indicador("Modorra: mové el mouse o te dormís", 0.0)
			else:
				eventos.poner_indicador("%s se está quedando dormido" % nombre, 0.0)
		"silla":
			_x = randf_range(-0.05, 0.05)
			_v = 0.0
			_empuje = 0.0
			_silla_t = 0.0
			if mio:
				_mostrar_equilibrio(true)
				eventos.poner_indicador("La silla coja: equilibrio con A y D", 0.0)
			else:
				eventos.poner_indicador("A %s le tocó la silla coja" % nombre, 0.0)
		"cumple":
			_velas = CUMPLE_VELAS
			_soplo = 0.0
			_poner_torta(id)
			Sonidos.tocar("acierto", -4.0)
			if mio:
				eventos.poner_indicador("¡Soplá las velitas al micrófono!", 0.0)
			else:
				eventos.poner_indicador("%s sopla las velitas" % nombre, 0.0)


@rpc("authority", "call_local", "reliable")
func _fin(_clave: String, _id: int) -> void:
	_terminar_local()
	corriendo = ""
	eventos.poner_indicador("", 0.0)


func _process(delta: float) -> void:
	if mesa == null:
		return
	match corriendo:
		"modorra":
			_modorra(delta)
		"silla":
			_silla(delta)
		"cumple":
			_cumple(delta)
	if is_instance_valid(_rata):
		_vendedor_paso(delta)
	if corriendo == "parrilla":
		_parrilla_paso(delta)


# --- Modorra -----------------------------------------------------------------------------

## _ojos es cuánto sueño tiene, 0 a 1. Lo lleva la PC del que le tocó (el host si es un bot) y se lo
## manda al resto, para que todos le vean los párpados bajar y abrirse cuando se sacude (pelu, 2027-01-01).
func _modorra(delta: float) -> void:
	var p = mesa.personaje_de(_de)
	if p == null:
		return
	_modorra_t += delta
	var mio := _de == _yo()
	if _durmiendo > 0.0:
		_durmiendo = maxf(_durmiendo - delta, 0.0)
		p.sueno = move_toward(p.sueno, 1.0, delta * 1.5)
		if randf() < delta * 0.5:
			Sonidos.tocar_en("ronquido", p.posicion_ojos(), -6.0)
		_ojos = 1.0 if _durmiendo > 0.0 else 0.0
		_poner_ojos(p, delta)
		return
	if mio or (Red.es_bot(_de) and multiplayer.is_server()):
		# Cada vez se cierran más rápido.
		_ojos = clampf(_ojos + delta * MODORRA_CIERRA * (1.0 + _modorra_t / 12.0), 0.0, 1.0)
		if not mio:
			_ojos_bot(delta)
		_ojos_envio -= delta
		if _ojos_envio <= 0.0:
			_ojos_envio = MODORRA_ENVIO
			_ojos_de.rpc(_ojos)
	_poner_ojos(p, delta)
	p.sueno = maxf(move_toward(p.sueno, 0.0, delta * 2.0), p.parpados * MODORRA_CABEZA)
	if _ojos >= 1.0:
		if mio:
			_avisar.rpc_id(1, "durmió")
			_durmiendo = MODORRA_DUERME   # para no avisar dos veces mientras llega la respuesta
		elif Red.es_bot(_de) and multiplayer.is_server():
			_bot_duerme = -1.0
			_srv_aviso("durmió", _de)


func _poner_ojos(p, delta: float) -> void:
	p.parpados = lerpf(p.parpados, _ojos, 1.0 - exp(-delta * 12.0))
	if _parpados:
		_parpados.poner(_ojos if _de == _yo() else 0.0)


## Host: el bot cabecea y se sacude, salvo que le haya llegado la hora de dormirse.
func _ojos_bot(delta: float) -> void:
	if _bot_sacude:
		_ojos = maxf(_ojos - delta * 1.6, 0.0)
		_bot_sacude = _ojos > 0.12
	elif _ojos > _bot_aguanta and (_bot_duerme < 0.0 or _modorra_t < _bot_duerme):
		_bot_sacude = true
		_bot_aguanta = randf_range(0.45, 0.85)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _ojos_de(x: float) -> void:
	var de := Red.remitente()
	if corriendo == "modorra" and _durmiendo <= 0.0 and (de == _de or (de == 1 and Red.es_bot(_de))):
		_ojos = clampf(x, 0.0, 0.99)   # dormirse del todo lo avisa el host (_dormido)


## Local: el mouse te despierta (lo llama la mesa).
func al_mover(rel: Vector2) -> void:
	if corriendo == "modorra" and _de == _yo() and _durmiendo <= 0.0:
		_ojos = maxf(_ojos - rel.length() * MODORRA_ABRE, 0.0)


@rpc("authority", "call_local", "reliable")
func _dormido(id: int) -> void:
	if corriendo != "modorra" or id != _de:
		return
	_durmiendo = MODORRA_DUERME
	var p = mesa.personaje_de(id)
	if p:
		Sonidos.tocar_en("ronquido", p.posicion_ojos(), -3.0)
	if id == _yo():
		mesa.aviso_temporal("Te dormiste")
	else:
		mesa.aviso_temporal("%s se durmió en la mesa" % Red.nombre_de(id))


# --- La silla coja -----------------------------------------------------------------------

func _silla(delta: float) -> void:
	var p = mesa.personaje_de(_de)
	if p == null or p.explotado:
		return
	if p.caido > 0.0 or _resultado == "cayó":
		p.caido = move_toward(p.caido, 1.0, delta * 1.7)   # acelera al caer (Personaje._suave_caida)
		return
	if _de == _yo():
		# Ráfagas que te tiran para un lado; A y D te enderezan. Arranca suave (las primeras ráfagas
		# son chicas) y da tiempo a reaccionar (pelu, 2026-12-29: se caía enseguida al mirar a otro lado).
		_silla_t += delta
		var fuerza := clampf(_silla_t / SILLA_ARRANQUE, 0.15, 1.0)
		if randf() < delta * SILLA_CADA:
			_empuje = randf_range(SILLA_RAFAGA_MIN, 1.0) * (1.0 if randf() < 0.5 else -1.0) * fuerza
		var tecla := 0.0
		if Input.is_physical_key_pressed(KEY_A) and not mesa.mouse_libre():
			tecla -= 1.0
		if Input.is_physical_key_pressed(KEY_D) and not mesa.mouse_libre():
			tecla += 1.0
		_v += ((_x * SILLA_INESTABLE * fuerza + _empuje * SILLA_RAFAGA) * SILLA_DIFICULTAD + tecla * SILLA_TECLA) * delta
		_v *= 1.0 - SILLA_FRENO * delta
		_x += _v * delta
		p.ladeo = _x * SILLA_LADEO
		if _equilibrio:
			_equilibrio.poner(_x)
		_silla_envio -= delta
		if _silla_envio <= 0.0:
			_silla_envio = 0.1
			_ladeo_de.rpc(_x)
		if absf(_x) >= 1.0:
			_avisar.rpc_id(1, "cayó")
			_x = signf(_x) * 0.99
			_v = 0.0
	else:
		p.ladeo = lerpf(p.ladeo, _x * SILLA_LADEO, minf(delta * 10.0, 1.0))


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _ladeo_de(x: float) -> void:
	if Red.remitente() == _de:
		_x = clampf(x, -1.0, 1.0)


@rpc("authority", "call_local", "reliable")
func _se_cayo(id: int) -> void:
	var p = mesa.personaje_de(id)
	if id == _yo():
		_mostrar_equilibrio(false)
	if p and not p.explotado:
		p.caido_lado = 1.0 if _x >= 0.0 else -1.0
		p.caido = maxf(p.caido, 0.01)   # en todas las PC (antes solo el host sabía que se cayó)
		Sonidos.tocar_en("mani_pega", p.posicion_ojos(), 0.0)
		Sonidos.tocar_en("risa", p.posicion_ojos(), -8.0)
	if id == _yo():
		mesa.aviso_temporal("Te caíste de la silla")
		mesa.sacudir_camara(0.8)
		eventos.poner_indicador("Mirás desde el piso", 0.0)
	else:
		mesa.aviso_temporal("%s se cayó de la silla" % Red.nombre_de(id))


# --- Feliz cumpleaños --------------------------------------------------------------------

func _poner_torta(id: int) -> void:
	if is_instance_valid(_torta):
		_torta.queue_free()
	_torta = null
	var p = mesa.personaje_de(id)
	if p == null or not ResourceLoader.exists("res://modelos/eventos/torta.glb"):
		return
	_torta = Catalogo.modelo("res://modelos/eventos/torta.glb").instantiate()
	mesa.add_child(_torta)
	var local := Vector3(0.0, PJ.MESA_Y - 0.035, p._z_mano - 0.12)
	_torta.global_transform = Transform3D(p.global_basis.orthonormalized(), p.global_transform * local)


func _cumple(delta: float) -> void:
	if _de != _yo() or _velas <= 0 or _resultado != "":
		return
	if Micro.soplando():
		_soplo += delta
		if _soplo >= CUMPLE_SOPLO:
			_soplo = 0.0
			_apagar_vela()


## La torta se sopla solo con el micrófono (pelu, 2026-12-29): Espacio ya no sopla.
func intentar_soplar() -> bool:
	return false


func _apagar_vela() -> void:
	_vela.rpc(_velas)
	if _velas <= 1:
		_avisar.rpc_id(1, "sopló")


@rpc("any_peer", "call_local", "reliable")
func _vela(n: int) -> void:
	var de := Red.remitente()
	if de != 0 and de != _de:
		return
	_velas = mini(_velas, n - 1)
	if is_instance_valid(_torta):
		Sonidos.tocar_en("soplo", _torta.global_position, -2.0)
		var llama: Node3D = _torta.find_child("Llama_%d" % n, true, false)
		if llama:
			llama.visible = false


@rpc("authority", "call_local", "reliable")
func _cumple_fin(id: int, soplo: bool) -> void:
	eventos.poner_indicador("", 0.0)
	if soplo:
		for i in range(1, CUMPLE_VELAS + 1):
			var l: Node3D = _torta.find_child("Llama_%d" % i, true, false) if is_instance_valid(_torta) else null
			if l:
				l.visible = false
		Sonidos.tocar("acierto", -2.0)
		mesa.aviso_temporal("¡Feliz cumple, %s!" % Red.nombre_de(id) if id != _yo() else "¡Feliz cumple!")
		return
	# No llegó: tortazo en la cara.
	if is_instance_valid(_torta):
		_torta.queue_free()
	_torta = null
	var p = mesa.personaje_de(id)
	if p:
		Sonidos.tocar_en("mani_pega", p.posicion_ojos(), 2.0)
		Sonidos.tocar_en("risa", p.posicion_ojos(), -6.0)
	if id == _yo():
		mesa.aviso_temporal("¡Tortazo!")
		_crema = UiCrema.new()
		mesa.ui_lienzo().add_child(_crema)
		mesa.ui_lienzo().move_child(_crema, 0)
		_crema.tirar(CUMPLE_TORTAZO)
	elif p and p._cabeza_att and ResourceLoader.exists("res://modelos/eventos/tortazo.glb"):
		mesa.aviso_temporal("Tortazo para %s" % Red.nombre_de(id))
		_tortazo = Catalogo.modelo("res://modelos/eventos/tortazo.glb").instantiate()
		p._cabeza_att.add_child(_tortazo)
		_tortazo.position = p._papel.position if p._papel else Vector3(0, 0.12, 0.15)
		_tortazo.position.y -= 0.05


func _sacar_tortazo() -> void:
	if is_instance_valid(_tortazo):
		_tortazo.queue_free()
	_tortazo = null
	if is_instance_valid(_crema):
		_crema.queue_free()
	_crema = null


## De dónde sale el humo de la parrilla (al lado de la radio, atrás del mostrador).
func _radio() -> Vector3:
	var esc := get_tree().current_scene
	var r: Node3D = esc.find_child("Radio", true, false) if esc else null
	return r.global_position if r else Vector3(-2.75, 1.04, -2.0)


# --- Se quema la parrilla (sorpresa: se ve el humo) ---------------------------------------

@rpc("authority", "call_local", "reliable")
func _parrilla(si: bool) -> void:
	corriendo = "parrilla" if si else ""
	_parrilla_local(si)


@rpc("authority", "call_local", "reliable")
func _parrilla_fin(entre_todos: bool) -> void:
	corriendo = ""
	_parrilla_local(false)
	if entre_todos:
		mesa.aviso_temporal("¡Sacaron el humo entre todos!")


func _parrilla_local(si: bool) -> void:
	_zonas.clear()
	_zonas_vistas.clear()
	_soplido_t.clear()
	_soplos.clear()
	_mi_soplo = 0.0
	_parrilla_t = 0.0
	if si:
		if mesa == null:
			return
		if _humo_3d == null:
			_humo_3d = _columna_de_humo()
		_humo_3d.emitting = true
		_poner_humo().empezar(_humo_3d.global_position)
		if multiplayer.is_server():
			for id in _vivos():
				_zonas[id] = 0.0
		eventos.poner_indicador("Se quema la parrilla: ¡soplá al micrófono para despejar tu lugar!", 0.0)
	else:
		if _humo_3d:
			_humo_3d.emitting = false
		if _humo:
			_humo.terminar()
		if eventos:
			eventos.poner_indicador("", 0.0)


func _poner_humo() -> HumoMesa:
	if _humo == null:
		_humo = HumoMesa.new()
		mesa.add_child(_humo)
	return _humo


## La columna que sale de la cocina, atrás del mostrador.
func _columna_de_humo() -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.emitting = false
	c.amount = 40
	c.lifetime = 4.0
	c.direction = Vector3(0.6, 1.0, 0.4)
	c.spread = 35.0
	c.initial_velocity_min = 0.4
	c.initial_velocity_max = 0.9
	c.gravity = Vector3(0.05, 0.12, 0.08)
	c.scale_amount_min = 0.6
	c.scale_amount_max = 1.6
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.28, 0.27, 0.4)
	m.albedo_texture = _bocanada()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	q.material = m
	c.mesh = q
	mesa.add_child(c)
	c.global_position = _radio() + Vector3(0.6, -0.2, -0.3)
	return c


## Mientras está el cartel de reglas: deja listo el humo para que no se trabe al empezar.
func precalentar() -> void:
	if corriendo == "":
		_poner_humo().precalentar()
	for id in mesa.personajes:
		mesa.personajes[id].preparar_lentes()   # Modorra: los anteojos que resbalan


## Una bocanada redonda y difusa para las partículas del humo.
static func _bocanada() -> GradientTexture2D:
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.width = 128
	g.height = 128
	return g


## Cada PC: lo que sopla (o sacude el mouse) se le manda al host, que lleva cuánto humo tiene cada uno.
## Cada soplido limpia solo la zona del que sopla (pelu, 2026-12-30), y el humo de los demás vuelve:
## hay que seguir soplando hasta que esté limpio para todos.
func _parrilla_paso(delta: float) -> void:
	var yo = mesa.personaje_de(_yo())
	var vivo: bool = yo != null and not yo.explotado
	if vivo:
		if Micro.soplando():
			_mi_soplo += delta
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var mov := Input.get_last_mouse_velocity().length()
			if mov > 50.0:
				_mi_soplo += delta * minf(mov * 0.0002, PARRILLA_MOUSE)
	_soplo_envio -= delta
	if _soplo_envio <= 0.0:
		_soplo_envio = 0.2
		if _mi_soplo > 0.0:
			_srv_soplo.rpc_id(1, _mi_soplo)
			_mi_soplo = 0.0
	if multiplayer.is_server():
		_parrilla_host(delta)
	var lista: Array = []
	for id in _zonas:
		var p = mesa.personaje_de(id)
		if p == null:
			continue
		var antes := float(_zonas_vistas.get(id, 0.0))
		var v := lerpf(antes, _zonas[id], minf(delta * 6.0, 1.0))
		_zonas_vistas[id] = v
		lista.append([p.global_position, v])
		# Se lo escucha soplar: su zona se está limpiando.
		if antes - v > delta * 0.15 and _ahora() > float(_soplido_t.get(id, 0.0)):
			_soplido_t[id] = _ahora() + randf_range(0.7, 1.1)
			Sonidos.tocar_en("soplo", p.posicion_ojos(), -9.0)
	_humo.poner(lista, 1.0 if vivo else PARRILLA_AFUERA)


func _parrilla_host(delta: float) -> void:
	_parrilla_t += delta
	var vivos := _vivos()
	for id in _zonas.keys():
		if not vivos.has(id):
			_zonas.erase(id)   # se fue o explotó: no hay que esperarlo
	var suma := 0.0
	for id in _zonas:
		suma += _zonas[id]
	var resto := suma / maxi(_zonas.size(), 1)
	for id in vivos:
		if not _zonas.has(id):
			_zonas[id] = resto   # volvió a entrar: tiene que soplar como todos
	for id in _zonas:
		var sube := PARRILLA_VUELVE + PARRILLA_CONTAGIO * resto
		var saca := PARRILLA_SOPLO
		if _parrilla_t < PARRILLA_LLENA:   # mientras se llena casi no se le puede ganar: tiene que llegar a tapar
			sube = 1.0 / PARRILLA_LLENA
			saca *= 0.2
		_zonas[id] = clampf(_zonas[id] + sube * delta - float(_soplos.get(id, 0.0)) * saca, 0.0, 1.0)
	_soplos.clear()
	_humo_envio -= delta
	if _humo_envio <= 0.0:
		_humo_envio = 0.15
		_humo_de.rpc(_zonas)


@rpc("any_peer", "call_local", "unreliable_ordered")
func _srv_soplo(seg: float) -> void:
	if multiplayer.is_server() and corriendo == "parrilla":
		var de := Red.remitente()
		de = de if de != 0 else 1
		_soplos[de] = float(_soplos.get(de, 0.0)) + clampf(seg, 0.0, 0.5)


@rpc("authority", "call_remote", "unreliable_ordered")
func _humo_de(zonas: Dictionary) -> void:
	if corriendo == "parrilla":
		_zonas = zonas


# --- El vendedor (sorpresa: suena la puerta y entra la rata) -----------------------------
# Rata chiquita (pelu): entra por la puerta, corre por el piso, se sube a la mesa de un salto y
# se para frente al que le quiere vender, con la valija abierta. Todos la ven igual.

func _vendedor_host(gen: int, id: int) -> void:
	_noes = 0
	_rata_contesta = 0.0
	var saludo := _voz.elegir("llega")
	_vendedor_inicio.rpc(id, saludo)
	_charla_rata(gen)
	if Red.es_bot(id):
		_bot_dice_no(gen, id)
	var hasta := _ahora() + VENDEDOR_SEG + VozRata.duracion(saludo)
	while _ahora() < hasta and _noes < VENDEDOR_NOES:
		await _esperar(0.25)
		if gen != _gen:
			return
		if not Red.presente(id) or (mesa.personaje_de(id) and mesa.personaje_de(id).explotado):
			break
	_vendedor_se_va.rpc(_voz.elegir("ofendida"))
	# Hasta que salga por la puerta (o un tope, por las dudas).
	var tope := _ahora() + 25.0
	while is_instance_valid(_rata) and _ahora() < tope:
		await _esperar(0.25)
		if gen != _gen:
			return
	if gen == _gen:
		_vendedor_fin.rpc()


func _bot_dice_no(gen: int, id: int) -> void:
	await _esperar(randf_range(14.0, 18.0))
	while gen == _gen and corriendo == "vendedor":
		_srv_no(id)
		await _esperar(randf_range(1.5, 3.5))


## Host: qué dice la rata y cuándo. No se calla nunca: apenas termina una frase, arranca otra.
func _charla_rata(gen: int) -> void:
	if VozRata.frases().is_empty():
		return
	var sigue := func() -> bool: return gen == _gen and is_instance_valid(_rata)
	# Entra saludando y grita otra vez mientras corre.
	while sigue.call() and corriendo == "vendedor" and (_rata_espera > 0.0 or not _rata_llego):
		await _esperar(0.1)
		if sigue.call() and corriendo == "vendedor" and not _rata_llego and _rata_espera <= 0.0 and _rata_ruta.size() > 0 \
				and _rata.global_position.distance_to(VENDEDOR_ADENTRO) > 1.0 and _rata.global_position.x < VENDEDOR_ADENTRO.x:
			_rata_dice.rpc(_voz.elegir("llega"))
			break
	while sigue.call() and corriendo == "vendedor" and not _rata_llego:
		await _esperar(0.1)
	# En la mesa: el pregón, ofrece dos veces y después apura. Con cada "no" deja menos silencio.
	var dichas := 0
	while sigue.call() and corriendo == "vendedor":
		if _noes < VENDEDOR_NOES and not _voz.hablando():
			await _esperar(randf_range(0.7, 1.5) / (1.0 + 0.6 * _noes) if dichas > 0 else 0.0)
			if not sigue.call() or corriendo != "vendedor":
				break
			if _noes < VENDEDOR_NOES and not _voz.hablando():   # en el medio le pudieron decir que no
				var frase := _voz.elegir("mesa") if dichas == 0 else ""
				if frase == "":
					frase = _voz.elegir("ofrece" if dichas < 3 else "tarda")
				_rata_dice.rpc(frase)
				dichas += 1
		await _esperar(0.1)
	# Se va: la ofensa al darse vuelta (va en _vendedor_se_va) y otra distinta caminando a la puerta.
	await _esperar(2.8)
	while sigue.call() and _voz.hablando():
		await _esperar(0.1)
	await _esperar(0.8)
	if sigue.call() and corriendo == "vendedor_sale":
		_rata_dice.rpc(_voz.elegir("yendo"))


@rpc("authority", "call_local", "reliable")
func _rata_dice(frase: String) -> void:
	if is_instance_valid(_rata):
		_voz.decir(frase)


@rpc("any_peer", "call_local", "reliable")
func _decir_no() -> void:
	if multiplayer.is_server():
		var de := Red.remitente()
		_srv_no(de if de != 0 else 1)


func _srv_no(de: int) -> void:
	if corriendo != "vendedor" or de != _de or _noes >= VENDEDOR_NOES:
		return
	# Hasta que no termina de contestarte, el próximo "no" no cuenta: hay que bancársela.
	if _ahora() < _rata_contesta:
		return
	_noes += 1
	var frase := _voz.elegir("no%d" % _noes) if _noes < VENDEDOR_NOES else ""
	_rata_contesta = _ahora() + VozRata.duracion(frase)
	_vendedor_no.rpc(_noes, frase)


## El camino: puerta, alrededor de la mesa por afuera, entre dos sillas, salto, y sobre la mesa.
func _camino_rata(p: Node3D) -> PackedVector3Array:
	var ap := atan2(p.global_position.x, p.global_position.z)
	var a0 := atan2(VENDEDOR_ADENTRO.x, VENDEDOR_ADENTRO.z)
	# Se mete por el lado de la víctima que queda más cerca de la puerta.
	var lado := signf(wrapf(a0 - ap, -PI, PI))
	if lado == 0.0:
		lado = 1.0
	var a1 := ap + lado * VENDEDOR_ENTRE_SILLAS
	var r := PackedVector3Array([VENDEDOR_ADENTRO])
	var da := wrapf(a1 - a0, -PI, PI)
	var pasos := maxi(int(absf(da) / 0.25), 1)
	for i in range(1, pasos + 1):
		var a := a0 + da * float(i) / pasos
		r.append(Vector3(sin(a), 0, cos(a)) * VENDEDOR_R_PISO)
	var entre := Vector3(sin(a1), 0, cos(a1))
	r.append(entre * VENDEDOR_R_PIE)                                              # al pie de la mesa, afuera del mantel
	r.append(entre * VENDEDOR_R_BORDE + Vector3(0, VENDEDOR_ALTO_MESA, 0))        # salto
	# Sobre la mesa: por el anillo libre hasta quedar frente a la víctima.
	var b0 := a1
	var pasos_m := 4
	for i in range(1, pasos_m + 1):
		var k := float(i) / pasos_m
		var a := lerpf(b0, ap, k)
		var rr := lerpf(VENDEDOR_R_BORDE - 0.12, VENDEDOR_R_PARADA, k)
		r.append(Vector3(sin(a), 0, cos(a)) * rr + Vector3(0, VENDEDOR_ALTO_MESA, 0))
	return r


@rpc("authority", "call_local", "reliable")
func _vendedor_inicio(id: int, saludo: String) -> void:
	corriendo = "vendedor"
	_de = id
	_noes = 0
	_neg_dir = 0
	_neg_medias = 0
	_rata_llego = false
	_rata_salto = -1.0
	_sacar_rata()
	var p = mesa.personaje_de(id)
	if p == null:
		return
	Sonidos.tocar_en("ring", VENDEDOR_PUERTA + Vector3(0, 2.0, 0), -2.0)
	Sonidos.tocar_en("clic_seco", VENDEDOR_PUERTA + Vector3(0, 1.0, 0), -4.0)
	_rata = _cargar_rata()
	if _rata == null:
		return
	mesa.add_child(_rata)
	_voz.poner_en(_rata)
	_rata_espera = 0.0
	_rata.global_position = VENDEDOR_PUERTA
	_rata.rotation.y = atan2(VENDEDOR_ADENTRO.x - VENDEDOR_PUERTA.x, VENDEDOR_ADENTRO.z - VENDEDOR_PUERTA.z)
	_rata_ruta = _camino_rata(p)
	_rata_parada = _rata_ruta[_rata_ruta.size() - 1]
	_rata_volver = _rata_ruta.duplicate()
	_rata_volver.reverse()
	_rata_volver.remove_at(0)
	_rata_volver.append(VENDEDOR_PUERTA)
	_rata_vel = VENDEDOR_VEL
	_rata_anim_play("caminar", _vel_anim(VENDEDOR_VEL, VENDEDOR_VEL))
	if VozRata.duracion(saludo) > 0.0:
		# Se planta en la puerta a saludar, mirando a la mesa. Cada compu calcula la misma pausa.
		_rata_espera = VozRata.duracion(saludo)
		_rata_saludo = saludo
	if id == _yo():
		eventos.poner_indicador("Se te acerca un vendedor…", 0.0)


## Velocidad de la animación para que los pies no patinen (la animación camina a 0,5 m/s sin escalar).
func _vel_anim(vel: float, base_anim: float) -> float:
	var base := (0.5 if base_anim == VENDEDOR_VEL else 0.79) * VENDEDOR_ESCALA
	return clampf(vel / base, 0.5, 12.0)


func _cargar_rata() -> Node3D:
	var ruta := "res://modelos/eventos/rata_vendedora.glb"
	if not ResourceLoader.exists(ruta):
		return null
	var n: Node3D = Catalogo.modelo(ruta).instantiate()
	n.scale = Vector3.ONE * VENDEDOR_ESCALA
	_rata_anim = n.find_child("AnimationPlayer", true, false)
	if _rata_anim:
		for nombre in ["parado_idle", "caminar", "ofrecer", "insistir", "caminar_ofendido", "hablar"]:
			if _rata_anim.has_animation(nombre):
				_rata_anim.get_animation(nombre).loop_mode = Animation.LOOP_LINEAR
	return n


func _rata_anim_play(nombre: String, vel := 1.0) -> void:
	if _rata_anim and _rata_anim.has_animation(nombre):
		_rata_anim.play(nombre, 0.18, vel)


## Los "hum" del bartender, solo mientras no haya frases grabadas.
func _hum_rata(nombre: String, donde: Vector3, db: float) -> void:
	if VozRata.frases().is_empty():
		Sonidos.tocar_en(nombre, donde, db)


func _cara_rata(forma: String, v: float) -> void:
	if not is_instance_valid(_rata):
		return
	for m in _rata.find_children("*", "MeshInstance3D", true, false):
		var i: int = m.find_blend_shape_by_name(forma)
		if i >= 0:
			m.set_blend_shape_value(i, v)


func _vendedor_paso(delta: float) -> void:
	var p = mesa.personaje_de(_de)
	if _rata_salto >= 0.0:
		_saltar(delta)
	elif _rata_espera > 0.0 and _rata.global_position.distance_to(VENDEDOR_ADENTRO) < 0.01:
		if _rata_saludo != "":
			_voz.decir(_rata_saludo)
			_rata_saludo = ""
			_rata_anim_play("hablar")
		_rata.rotation.y = lerp_angle(_rata.rotation.y, atan2(-_rata.global_position.x, -_rata.global_position.z), minf(delta * 8.0, 1.0))
		_rata_espera -= delta
		if _rata_espera <= 0.0:
			_rata_anim_play("caminar", _vel_anim(VENDEDOR_VEL, VENDEDOR_VEL))
	elif _rata_ruta.size() > 0:
		var obj := _rata_ruta[0]
		if absf(obj.y - _rata.global_position.y) > 0.3:
			# Cambio de altura: salto corto (sube a la mesa o baja al piso).
			_rata_salto = 0.0
			_rata_desde = _rata.global_position
			_rata_anim_play("parado_idle", 1.0)
			return
		var d := obj - _rata.global_position
		d.y = 0.0
		var vel := _rata_vel if _rata.global_position.y < 0.3 else minf(_rata_vel, VENDEDOR_VEL_MESA)
		var paso := vel * delta
		if d.length() <= paso:
			_rata.global_position = obj
			_rata_ruta.remove_at(0)
		else:
			_rata.global_position += d.normalized() * paso
		if d.length() > 0.005:
			_rata.rotation.y = lerp_angle(_rata.rotation.y, atan2(d.x, d.z), minf(delta * 10.0, 1.0))   # la rata mira a +Z
		if _rata_ruta.is_empty():
			if corriendo == "vendedor" and not _rata_llego:
				_al_llegar()
			elif corriendo != "vendedor":
				_sacar_rata()
				return
	elif p and corriendo == "vendedor":
		# Parada frente a la víctima, mirándola.
		var a: Vector3 = p.posicion_ojos() - _rata.global_position
		_rata.rotation.y = lerp_angle(_rata.rotation.y, atan2(a.x, a.z), minf(delta * 5.0, 1.0))
		_negar(delta)


## Un salto en arco de una altura a la otra.
func _saltar(delta: float) -> void:
	var obj := _rata_ruta[0]
	_rata_salto = minf(_rata_salto + delta / VENDEDOR_SALTO, 1.0)
	var k := _rata_salto
	# Subiendo: primero para arriba (afuera del mantel) y después para adentro.
	# Bajando: primero para afuera y después cae. Así nunca cruza la mesa.
	var sube := obj.y > _rata_desde.y
	var h: float
	var v: float
	if sube:
		v = sin(clampf(k / 0.55, 0.0, 1.0) * PI * 0.5)
		h = smoothstep(0.45, 1.0, k)
	else:
		h = smoothstep(0.0, 0.5, k)
		var c := clampf((k - 0.45) / 0.55, 0.0, 1.0)
		v = c * c
	var pos := _rata_desde.lerp(obj, h)
	pos.y = lerpf(_rata_desde.y, obj.y, v) + sin(k * PI) * 0.06
	# Seguro: mientras está más abajo que la tapa, no entra al radio del mantel.
	var plano := Vector2(pos.x, pos.z)
	if pos.y < VENDEDOR_ALTO_MESA - 0.01 and plano.length() < VENDEDOR_R_MANTEL:
		plano = plano.normalized() * VENDEDOR_R_MANTEL
		pos.x = plano.x
		pos.z = plano.y
	_rata.global_position = pos
	var d := obj - _rata_desde
	_rata.rotation.y = atan2(d.x, d.z)
	if k >= 1.0:
		_rata_salto = -1.0
		_rata_ruta.remove_at(0)
		Sonidos.tocar_en("mani_cae", obj, -10.0)
		var vel := _rata_vel if obj.y < 0.3 else minf(_rata_vel, VENDEDOR_VEL_MESA)
		_rata_anim_play("caminar_ofendido" if corriendo != "vendedor" else "caminar", _vel_anim(vel, VENDEDOR_VEL if corriendo == "vendedor" else VENDEDOR_VEL_OFENDIDO))
		if _rata_ruta.is_empty() and corriendo == "vendedor" and not _rata_llego:
			_al_llegar()


func _al_llegar() -> void:
	_rata_llego = true
	if _rata_anim:
		_rata_anim.play("abrir_valija", 0.18)
		_rata_anim.queue("ofrecer")
	_cara_rata("smile", 0.8)
	_voz.acercar(true, _de == _yo(), 0)
	_hum_rata("hum_si", _rata.global_position + Vector3(0, 0.2, 0), -4.0)
	if _de == _yo():
		eventos.poner_indicador("Negá con la cabeza para que se vaya", 0.0)
		_neg_ext = mesa._yaw
	else:
		eventos.poner_indicador("Le quieren vender medias a %s" % Red.nombre_de(_de), 0.0)


## Local: mirar a un lado y al otro cuenta como un "no".
func _negar(_delta: float) -> void:
	if _de != _yo() or _noes >= VENDEDOR_NOES:
		return
	var y: float = mesa._yaw
	var dif := y - _neg_ext
	if _neg_dir == 0:
		if absf(dif) > NEGAR_AMPLITUD:
			_neg_dir = int(signf(dif))
			_neg_ext = y
	elif signf(dif) == _neg_dir:
		_neg_ext = y   # sigue para el mismo lado
	elif absf(dif) > NEGAR_AMPLITUD:
		_neg_dir = -_neg_dir
		_neg_ext = y
		_neg_medias += 1
		if _neg_medias % 2 == 0:
			_decir_no.rpc_id(1)


@rpc("authority", "call_local", "reliable")
func _vendedor_no(n: int, frase: String) -> void:
	_noes = n
	if n >= VENDEDOR_NOES or not is_instance_valid(_rata):
		return
	# Cada "no" insiste un paso más cerca.
	_rata_anim_play("insistir")
	_cara_rata("eyes_wide", 0.8)
	_cara_rata("sad", 0.5)
	var p = mesa.personaje_de(_de)
	if p and _rata_ruta.is_empty():
		var hacia: Vector3 = p.global_position - _rata.global_position
		hacia.y = 0.0
		_rata.global_position += hacia.normalized() * 0.05
	_voz.acercar(true, _de == _yo(), n)
	_voz.decir(frase)
	_hum_rata("hum_que", _rata.global_position + Vector3(0, 0.2, 0), -2.0)


@rpc("authority", "call_local", "reliable")
func _vendedor_se_va(frase: String) -> void:
	corriendo = "vendedor_sale"
	eventos.poner_indicador("", 0.0)
	if not is_instance_valid(_rata):
		return
	_cara_rata("smile", 0.0)
	_cara_rata("sad", 0.0)
	_cara_rata("eyes_wide", 0.0)
	_cara_rata("angry", 0.8)
	_cara_rata("frown", 1.0)
	_rata_espera = 0.0
	_voz.decir(frase)
	_hum_rata("hum_no", _rata.global_position + Vector3(0, 0.2, 0), 0.0)
	if _rata_anim:
		_rata_anim.play("ofendido", 0.18)
	await _esperar(2.5)
	if not is_instance_valid(_rata):
		return
	# Vuelve por donde vino: desde donde esté parada hasta la puerta.
	_rata_ruta = _rata_volver.duplicate()
	_rata_salto = -1.0
	_rata_vel = VENDEDOR_VEL_OFENDIDO
	_voz.acercar(false, false, 0)
	_rata_anim_play("caminar_ofendido", _vel_anim(VENDEDOR_VEL_MESA, VENDEDOR_VEL_OFENDIDO))


@rpc("authority", "call_local", "reliable")
func _vendedor_fin() -> void:
	if corriendo.begins_with("vendedor"):
		corriendo = ""
	_sacar_rata()
	_de = 0


func _sacar_rata() -> void:
	if is_instance_valid(_rata):
		_rata.queue_free()
	_rata = null
	_rata_ruta = PackedVector3Array()
	_rata_salto = -1.0


# --- Para el que vuelve o entra a mirar en medio de un evento ---------------------------

func estado() -> Dictionary:
	var p = mesa.personaje_de(_de) if mesa and _de != 0 else null
	return {"corriendo": corriendo, "de": _de, "lleno": _parrilla_t >= PARRILLA_LLENA, "zonas": _zonas, "ojos": _ojos, "durmiendo": _durmiendo, "piso": p.caido_lado if p and p.caido > 0.0 else 0.0}


## Si está la rata vendedora, el que entra no la ve: se va sola en un rato.
func restaurar(e: Dictionary) -> void:
	match e["corriendo"]:
		"modorra", "silla", "cumple":
			_inicio(e["corriendo"], e["de"])
			var p = mesa.personaje_de(e["de"])
			if e["corriendo"] == "modorra":
				_ojos = e["ojos"]
				_durmiendo = e["durmiendo"]
			if p and not p.explotado and float(e["piso"]) != 0.0:   # ya se había caído de la silla
				p.caido_lado = e["piso"]
				p.caido = 0.9
				if e["de"] == _yo():
					_mostrar_equilibrio(false)
					eventos.poner_indicador("Mirás desde el piso", 0.0)
		"parrilla":
			_parrilla(true)
			_zonas = e["zonas"]
			_zonas_vistas = _zonas.duplicate()   # el humo ya estaba: que no aparezca de a poco
			if e["lleno"]:
				_humo.ya_estaba()
