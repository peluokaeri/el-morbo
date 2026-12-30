class_name Minijuego
extends Node
## Base de todos los minijuegos.
## Trae resuelto: orden de turnos en sentido horario, timer por turno,
## avisos para todos y el cierre con puntos. El host es la autoridad.
##
## Para hacer uno nuevo, extendé esta clase y sobreescribí lo que necesites:
##   _al_preparar()          -> en todas las PCs, al empezar (armar UI, etc.)
##   _al_iniciar_servidor()  -> solo en el host, cuando ya todos tienen el nodo
##   _al_cambiar_turno(id)   -> en todas las PCs
##   puede_jugar(id)         -> si a ese jugador le toca turno todavía
##   _al_salir(id)           -> en el host, cuando alguien se desconecta

signal turno_cambio(id: int)
signal aviso(texto: String)

const ESPERA_PREMIO_SEG := 10.0   ## cuánto se estira el final, como mucho, para que el bartender llegue

var mesa: Node = null
var orden: Array = []          ## peer ids en orden de turno (sentido horario)
var opciones: Dictionary = {}
var turno_idx := -1
var tiempo_turno := 0.0        ## segundos por turno; 0 = sin límite
var restante := 0.0
var finalizado := false
var _tiempo_vencido := false
## Botón rojo de turno: el que tiene el turno lo mira y aprieta E para pasar.
var usa_boton := false
var _boton_apretado := false   ## ya lo apretaron en este turno (esperando que pase)
## Allanamiento policial: los que hablaron de más pierden su próximo turno (host).
var presos: Dictionary = {}
## Los que fueron en cana en este minijuego (solo host). Si ganan, no hay premio del bartender y lo que
## ganaron en este minijuego no suma (así la policía también le pega al que ya adivinó).
const PRESO_SIN_TURNO_SEG := 30.0   ## preso que ya no tiene turnos: mudo este tiempo
var multados: Dictionary = {}
var salteados: Dictionary = {}     ## pierden el próximo turno sin quedar mudos (La cuenta, Lavar los platos)


func preparar(datos: Dictionary) -> void:
	orden = datos.get("orden", [])
	opciones = datos.get("opciones", {})
	_al_preparar()
	if multiplayer.is_server():
		_arrancar_tras(float(datos.get("intro", 0.0)))


## Host: espera la explicación del principio y recién ahí arranca.
func _arrancar_tras(segundos: float) -> void:
	if segundos > 0.0:
		await get_tree().create_timer(segundos).timeout
	else:
		await get_tree().process_frame
	if is_inside_tree() and not finalizado:
		_al_iniciar_servidor()


# --- Para sobreescribir ----------------------------------------------------

func _al_preparar() -> void:
	pass


func _al_iniciar_servidor() -> void:
	pasar_turno()


func _al_cambiar_turno(_id: int) -> void:
	pass


func _al_terminar_tiempo() -> void:
	avisar("Se le acabó el tiempo a %s." % Red.nombre_de(jugador_de_turno()))
	pasar_turno()


func _al_salir(_id: int) -> void:
	pass


func _sin_jugadores_disponibles() -> void:
	finalizar({})


func puede_jugar(_id: int) -> bool:
	return true


## ¿Ahora se puede pasar el turno con el botón? (por ejemplo, no en la última chance)
## Los eventos random no arrancan mientras esto dé true (por ejemplo, durante una votación).
func bloquea_eventos() -> bool:
	return finalizado


## ¿Puede caer la policía en este minijuego? (en el Impostor no tiene sentido perder turno)
func admite_policia() -> bool:
	return false


## Host: el evento de la policía se lleva preso a alguien.
func meter_preso(id: int) -> void:
	if not multiplayer.is_server() or finalizado or not orden.has(id):
		return
	presos[id] = true
	multados[id] = true
	_marcar_preso.rpc(id, true)
	if mesa and mesa.premios:
		mesa.premios.confiscar(id)
	# El que ya ganó (o ya no juega) no vuelve a tener turno para "perderlo": queda mudo un rato fijo.
	get_tree().create_timer(PRESO_SIN_TURNO_SEG).timeout.connect(func():
		if is_instance_valid(self) and not finalizado and presos.has(id) and not puede_jugar(id):
			soltar_preso(id))


## Host: pierde su próximo turno, sin mutearlo (eventos La cuenta y Lavar los platos).
func castigar_turno(id: int) -> void:
	if not multiplayer.is_server() or finalizado or not orden.has(id):
		return
	salteados[id] = true


## Host: el preso cumplió (perdió su turno o ya no juega).
func soltar_preso(id: int) -> void:
	if presos.has(id):
		presos.erase(id)
		_marcar_preso.rpc(id, false)


@rpc("authority", "call_local", "reliable")
func _noticia_preso(id: int) -> void:
	if mesa:
		if id == yo():
			mesa.aviso_temporal("Estás en cana: perdés este turno")
		else:
			mesa.aviso_temporal("%s está en cana: pierde el turno" % Red.nombre_de(id))
	Sonidos.tocar("sirena_corta", -6.0)


@rpc("authority", "call_local", "reliable")
func _marcar_preso(id: int, si: bool) -> void:
	if mesa and mesa.has_method("marcar_preso"):
		mesa.marcar_preso(id, si)


func boton_habilitado() -> bool:
	return usa_boton and not finalizado and not _boton_apretado and es_mi_turno()


## Host: lo que pasa cuando el del turno apretó el botón (después de que la mano llegó).
func _al_apretar_boton(_id: int) -> void:
	pasar_turno()


## Para llamar desde _unhandled_input con E: si estás mirando el botón y es tu turno, lo aprieta.
func intentar_boton() -> bool:
	if not boton_habilitado() or mesa == null or not mesa.mirando_boton():
		return false
	_boton_apretado = true
	_srv_boton.rpc_id(1)
	return true


# --- Helpers -------------------------------------------------------------

func yo() -> int:
	return multiplayer.get_unique_id()


func jugador_de_turno() -> int:
	if turno_idx >= 0 and turno_idx < orden.size():
		return orden[turno_idx]
	return 0


func es_mi_turno() -> bool:
	return jugador_de_turno() == yo()


## Solo host: mientras un bot juega, las funciones _srv_* creen que lo mandó él.
var bot_llamando := 0


func como_bot(id: int, f: Callable) -> void:
	bot_llamando = id
	f.call()
	bot_llamando = 0


## Quién mandó la RPC que se está ejecutando (sirve también si la llamó el host).
func quien_llama() -> int:
	if bot_llamando != 0:
		return bot_llamando
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else yo()


## Solo host: muestra un mensaje a todos.
func avisar(texto: String) -> void:
	if multiplayer.is_server():
		_aviso.rpc(texto)


@rpc("authority", "call_local", "reliable")
func _noticia_salteado(id: int) -> void:
	if mesa:
		if id == yo():
			mesa.aviso_temporal("Perdés este turno")
		else:
			mesa.aviso_temporal("%s pierde el turno" % Red.nombre_de(id))


## Solo host: pasa al próximo jugador que pueda jugar (sentido horario).
func pasar_turno() -> void:
	if not multiplayer.is_server() or finalizado:
		return
	var n := orden.size()
	var libres := 0
	for id in orden:
		if puede_jugar(id) and not presos.has(id):
			libres += 1
	for paso in range(1, n + 1):
		var idx := (turno_idx + paso) % n
		var id: int = orden[idx]
		if not puede_jugar(id):
			soltar_preso(id)
			salteados.erase(id)
			continue
		# El preso pierde este turno (salvo que sea el único que puede jugar).
		if presos.has(id) and libres > 0:
			soltar_preso(id)
			salteados.erase(id)
			_noticia_preso.rpc(id)
			continue
		if salteados.has(id) and libres > 1:
			salteados.erase(id)
			_noticia_salteado.rpc(id)
			continue
		salteados.erase(id)
		soltar_preso(id)
		_set_turno.rpc(idx)
		return
	_sin_jugadores_disponibles()


## Solo host: cierra el minijuego y reparte puntos (peer_id -> int).
## demora: segundos para que todos vean el resultado antes de volver a la mesa.
func finalizar(puntos: Dictionary, demora: float = 0.0) -> void:
	if not multiplayer.is_server() or finalizado:
		return
	finalizado = true
	_marcar_finalizado.rpc()
	for id in multados:
		if puntos.has(id):
			puntos[id] = 0
	if demora > 0.0:
		await get_tree().create_timer(demora).timeout
		# Si el bartender todavía está llevando un premio, se espera a que lo entregue: si no, se corta por la mitad.
		var espera := 0.0
		while espera < ESPERA_PREMIO_SEG and mesa and mesa.premios and mesa.premios.trayendo():
			await get_tree().create_timer(0.25).timeout
			espera += 0.25
	Juego.minijuego_terminado(puntos)


## Solo host: lo llama Juego cuando alguien se desconecta.
func jugador_salio(id: int) -> void:
	if not orden.has(id):
		return
	var era_su_turno := id == jugador_de_turno()
	_quitar_de_orden.rpc(id)
	if finalizado:
		return
	_al_salir(id)
	if not finalizado and era_su_turno:
		pasar_turno()


# --- RPC -----------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _set_turno(idx: int) -> void:
	turno_idx = idx
	_boton_apretado = false
	restante = tiempo_turno
	_tiempo_vencido = false
	var id := jugador_de_turno()
	if mesa:
		mesa.resaltar_turno(id)
	turno_cambio.emit(id)
	_al_cambiar_turno(id)


@rpc("any_peer", "call_local", "reliable")
func _srv_boton() -> void:
	if not multiplayer.is_server() or finalizado:
		return
	var id := quien_llama()
	if id != jugador_de_turno() or not usa_boton:
		return
	var turno_antes := turno_idx
	_apreto_boton.rpc(id)
	await get_tree().create_timer(1.0).timeout
	if not finalizado and turno_idx == turno_antes and jugador_de_turno() == id:
		_al_apretar_boton(id)


@rpc("authority", "call_local", "reliable")
func _apreto_boton(id: int) -> void:
	if id == yo():
		_boton_apretado = true
	var p = mesa.personaje_de(id) if mesa else null
	if p and mesa.boton:
		p.apretar_boton(mesa.boton.global_position)
		get_tree().create_timer(0.42).timeout.connect(func():
			if is_instance_valid(mesa) and mesa.boton:
				mesa.boton.apretar()
				Sonidos.tocar("boton", -3.0))


@rpc("authority", "call_local", "reliable")
func _aviso(texto: String) -> void:
	aviso.emit(texto)


@rpc("authority", "call_local", "reliable")
func _quitar_de_orden(id: int) -> void:
	var idx := orden.find(id)
	if idx < 0:
		return
	orden.remove_at(idx)
	if idx <= turno_idx:
		turno_idx -= 1  # así el próximo pasar_turno cae en quien corresponde


@rpc("authority", "call_local", "reliable")
func _marcar_finalizado() -> void:
	finalizado = true
	if mesa:
		mesa.resaltar_turno(0)


func _process(delta: float) -> void:
	if tiempo_turno <= 0.0 or turno_idx < 0 or finalizado:
		return
	restante = maxf(restante - delta, 0.0)
	if restante <= 0.0 and not _tiempo_vencido and multiplayer.is_server():
		_tiempo_vencido = true
		_al_terminar_tiempo()
