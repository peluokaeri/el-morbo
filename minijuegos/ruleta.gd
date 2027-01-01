extends Minijuego
## Ruleta rusa (al estilo Buckshot Roulette, con nuestras cosas).
##
## - Hasta 8 jugadores, VIDAS vidas cada uno (a la vista de todos, arriba de la cabeza).
## - Al cargar se muestra cuántas balas son de verdad y cuántas de fogueo; entran mezcladas.
## - En tu turno: E mirando a alguien = le disparás. F = te disparás a vos.
##   Si te disparás a vos y era de fogueo, seguís jugando; en cualquier otro caso pasa el turno.
## - Con cada carga se reparten ITEMS_POR_CARGA ítems a cada uno (máximo MAX_ITEMS). Se usan con 1-4.
##   Al que no le entran elige, uno por uno, si cambia alguno de los suyos por el nuevo (fase "cambio").
## - Tiro de verdad: si le quedan vidas, cae sobre la mesa, se cura y se levanta mareado.
##   Si era la última, le explota la cabeza en el acto (con medio segundo de cámara lenta).
## - Gana el último vivo.

const VIDAS := 3
const ITEMS_POR_CARGA := 2
const MAX_ITEMS := 4
const TIEMPO_CAMBIO := 15.0         ## para elegir qué cambiás; si no, te quedás con lo que tenías
const GRIS_FOGUEO := Color(0.56, 0.56, 0.57)  ## balas de fogueo: todas grises
const TIEMPO_TURNO := 60.0          ## si se te acaba, te disparás a vos
const MOSTRAR_BALAS_SEG := 4.5
const BALAS_MIN := 2
const BALAS_MAX := 6
const DEMORA_FINAL := 7.0
const ANGULO_APUNTAR := 0.2
const CAMARA_LENTA := 0.25          ## velocidad del juego en la cámara lenta del tiro final
const CAMARA_LENTA_SEG := 0.5       ## segundos reales
const ESCALA_REVOLVER := 1.9   ## tiene que coincidir con personaje.gd ESCALA_REVOLVER_MANO

const DURACION_ANIM := {           ## cuánto espera el host a que termine cada animación
	"anteojos": 3.2, "sifon": 3.0, "fernet": 2.6, "esposas": 1.8, "facon": 3.0,
	"llamada": 4.0, "moneda": 2.4, "mano_larga": 1.8, "empanada": 2.8,
}
const ANGULO_ITEM := 0.11

const ITEMS := {
	"anteojos": {"nombre": "Anteojos del abuelo", "accion": "Ponértelos", "ayuda": "Ves si la próxima bala es de verdad"},
	"sifon": {"nombre": "Sifón", "accion": "Tirar la soda", "ayuda": "Sacás la próxima bala (todos la ven)"},
	"fernet": {"nombre": "Fernet", "accion": "Tomarlo", "ayuda": "Recuperás una vida"},
	"esposas": {"nombre": "Esposas", "accion": "Esposar a alguien", "ayuda": "El que mirás (o el que sigue) pierde su turno"},
	"facon": {"nombre": "Facón", "accion": "Agarrarlo", "ayuda": "El próximo tiro saca dos vidas"},
	"llamada": {"nombre": "Llamada anónima", "accion": "Atender", "ayuda": "Te dicen qué es una bala de más adelante"},
	"moneda": {"nombre": "Moneda trucha", "accion": "Tirarla", "ayuda": "Da vuelta la próxima bala"},
	"mano_larga": {"nombre": "Mano larga", "accion": "Robarle a alguien", "ayuda": "Elegís un ítem del que mirás y te lo guardás"},
	"empanada": {"nombre": "Empanada dudosa", "accion": "Comerla", "ayuda": "Puede darte 2 vidas o sacarte una"},
}

var fase := ""                      ## "cargando", "cambio", "turno", "item", "disparo", "fin"
var vidas: Dictionary = {}          ## id -> vidas
var vivos: Array = []
var items: Dictionary = {}          ## id -> Array de claves
var esposados: Dictionary = {}      ## id -> true (pierde el próximo turno)
var _muertes: Array = []            ## host: en qué orden murieron (para los puntos)
var _cargador: Array = []           ## host: true = de verdad, en orden
var _facon := false                 ## host: el próximo tiro saca 2
var _mirando_a := 0
var _seg_mostrado := -1

# Visual
var _revolver: Node3D
var _fogonazo: OmniLight3D
var _balas_mesa: Node3D
var _vidas_lbl: Dictionary = {}     ## id -> Fosforos3D (las vidas, arriba de la cabeza)
var _slots: Dictionary = {}         ## id -> Array[Node3D] (los ítems sobre la mesa, en orden)
var _esposas_nodos: Dictionary = {} ## id -> esposas puestas (hasta que pierde el turno)
var _bala_vista := -1               ## anteojos: lo que me mostraron (solo en mi PC)
var _cortado := false               ## facón: caño cortado hasta el próximo tiro
var _cano: MeshInstance3D
var _punta: Node3D                  ## glb del revólver: la punta del caño (con la mira), se esconde al cortarlo
var _tambor: MeshInstance3D
var _item_mirado := -1              ## ítem mío que estoy mirando (en mi turno)
var _pendiente := -1                ## ítem que espera que elijas a quién (esposas, mano larga)
var _lienzo: Lienzo
var _etiqueta: UiEtiqueta       ## el ítem que mirás: qué hace y con qué tecla
var _aviso_item: PanelContainer
var _lbl_aviso: Label
var _hud: UiVidas
var _capa: CanvasLayer


func _al_preparar() -> void:
	tiempo_turno = 0.0
	usa_boton = false
	vivos = orden.duplicate()
	for id in orden:
		vidas[id] = VIDAS
		items[id] = []
		var p = mesa.personaje_de(id)
		if p:
			p.set_cartel("")
			p.set_intentos(0, 0)
			p.set_texto_anotador("")
			p.set_anotador_visible(false)
	var comida := mesa.find_child("Comida", true, false)
	if comida:
		comida.visible = false   # mesa limpia: solo el revólver y los ítems
	_armar_revolver()
	_armar_hud()
	for id in orden:
		_crear_marcadores(id)
	_actualizar_marcadores()
	Sonidos.tocar("mi_turno")


func _al_iniciar_servidor() -> void:
	turno_idx = randi() % orden.size() - 1   # pasar_turno suma uno
	_recargar(false)


func _exit_tree() -> void:
	_deshacer_tension()
	Engine.time_scale = 1.0
	if mesa == null:
		return
	mesa.set_turno_grande("")
	var comida := mesa.find_child("Comida", true, false)
	if comida:
		comida.visible = true
	for p in mesa.personajes.values():
		p.arma_modo = ""
		p.set_anotador_visible(true)
	for l in _vidas_lbl.values():
		if is_instance_valid(l):
			l.queue_free()
	for lista in _slots.values():
		for n in lista:
			if is_instance_valid(n):
				n.queue_free()
	for e in _esposas_nodos.values():
		if is_instance_valid(e):
			e.queue_free()
	for n in get_tree().get_nodes_in_group("ruleta_tmp"):
		n.queue_free()
	if is_instance_valid(_revolver):
		_revolver.queue_free()
	if is_instance_valid(_balas_mesa):
		_balas_mesa.queue_free()


func puede_jugar(id: int) -> bool:
	return vivos.has(id)


## En la ruleta perder el turno sería un premio (no te arriesgás), así que el preso
## dispara igual pero ese turno no puede usar objetos (pelu, 2026-12-23).
func admite_policia() -> bool:
	return true


var _sin_items := 0   ## host: el preso que en este turno no puede usar objetos


func bloquea_eventos() -> bool:
	return super() or fase in ["disparo", "cargando", "cambio"]


# --- Host: carga, turnos y tiros ----------------------------------------------------------

func _recargar(repite: bool) -> void:
	var n := randi_range(BALAS_MIN, BALAS_MAX)
	var buenas := randi_range(1, n - 1)
	_cargador.clear()
	for i in n:
		_cargador.append(i < buenas)
	_cargador.shuffle()
	var sobran := {}   # lo que no les entra: id -> Array de claves
	for id in vivos:
		var lista: Array = items[id]
		for i in ITEMS_POR_CARGA:
			var clave: String = ITEMS.keys()[randi() % ITEMS.size()]
			if lista.size() < MAX_ITEMS:
				lista.append(clave)
			elif not Red.caido(id):
				sobran[id] = sobran.get(id, []) + [clave]
	_cargado.rpc(n, buenas, items)
	await get_tree().create_timer(MOSTRAR_BALAS_SEG).timeout
	if finalizado:
		return
	if not sobran.is_empty():
		await _esperar_cambios(sobran)
		if finalizado:
			return
	_siguiente_turno(repite)


## Pasa al que sigue (o repite el mismo si se tiró a sí mismo con una de fogueo).
func _siguiente_turno(repite: bool) -> void:
	if finalizado:
		return
	repite = repite and vivos.has(jugador_de_turno()) and not Red.caido(jugador_de_turno())
	var falta := _falta_gente()
	if falta != 0:
		_pausar(falta, repite)
		return
	if repite:
		_set_fase.rpc("turno", vidas, vivos)
		_set_turno.rpc(turno_idx)
		return
	var n := orden.size()
	for paso in range(1, n * 2 + 1):   # dos vueltas: en la primera puede que solo se suelten esposados
		var idx := (turno_idx + paso) % n
		var id: int = orden[idx]
		if not vivos.has(id) or Red.caido(id):
			continue
		if esposados.has(id):
			esposados.erase(id)
			_esposas_sueltas.rpc(id)
			continue
		_sin_items = 0
		if presos.has(id) or salteados.has(id):
			var cana := presos.has(id)
			soltar_preso(id)
			salteados.erase(id)
			_sin_items = id
			_preso_sin_items.rpc(id, cana)
		_set_fase.rpc("turno", vidas, vivos)
		_set_turno.rpc(idx)
		return
	_set_fase.rpc("turno", vidas, vivos)
	_set_turno.rpc(turno_idx)


func _al_terminar_tiempo() -> void:
	if fase == "turno":
		var id := jugador_de_turno()
		_disparar(id, id)


@rpc("any_peer", "call_local", "reliable")
func _srv_disparar(blanco: int) -> void:
	if not multiplayer.is_server() or fase != "turno" or finalizado:
		return
	var id := quien_llama()
	if id != jugador_de_turno() or not vivos.has(blanco) or Red.caido(blanco):
		return
	_disparar(id, blanco)


func _disparar(tirador: int, blanco: int) -> void:
	if _cargador.is_empty():
		return
	fase = "disparo"
	var bala: bool = _cargador.pop_front()
	var dano := (2 if _facon else 1) if bala else 0
	_facon = false
	vidas[blanco] = maxi(int(vidas[blanco]) - dano, 0)
	var muere: bool = vidas[blanco] <= 0
	if muere:
		vivos.erase(blanco)
		_muertes.append(blanco)
	# Suspenso: entre el martillo y el tiro hay una espera distinta cada vez (la misma en todas las PCs)
	var espera := randf_range(0.7, 2.2)
	_disparo.rpc(tirador, blanco, bala, dano, vidas[blanco], espera)
	await get_tree().create_timer(2.6 + espera).timeout
	if finalizado:
		return
	if muere:
		await get_tree().create_timer(2.5).timeout
	elif bala:
		await get_tree().create_timer(1.5).timeout
	if finalizado:
		return
	if vivos.size() <= 1:
		_terminar()
		return
	var repite := tirador == blanco and not bala
	if _solo_fogueo():
		if not _cargador.is_empty():
			_aviso_todos.rpc("Quedaban solo balas de fogueo: se recarga")
		await _recargar(repite)
	else:
		_siguiente_turno(repite)


func _terminar() -> void:
	fase = "fin"
	var ganador: int = vivos[0] if not vivos.is_empty() else 0
	var puntos := {}
	for i in _muertes.size():
		puntos[_muertes[i]] = i
	if ganador != 0:
		puntos[ganador] = orden.size()
		if mesa.premios:
			mesa.premios.gano(ganador)
	_fin.rpc(ganador)
	await finalizar(puntos, DEMORA_FINAL)
	Juego.fin_de_minijuego()


func _al_salir(id: int) -> bool:
	vivos.erase(id)
	_ofertas.erase(id)
	if vivos.size() <= 1 and not finalizado:
		_terminar()
		return true
	return false


# --- Cortes (ver Minijuego) ---------------------------------------------------------------
# Mientras alguien está caído no se le puede tirar, robar ni esposar.

func en_carrera(id: int) -> bool:
	return vivos.has(id)


func al_caer(id: int) -> void:
	if id == jugador_de_turno() and _robo_resp == -2:
		_robo_resp = -1   # estaba eligiendo qué robar: uno al azar
	super(id)


func revisar_caidos() -> void:
	if fase == "turno":   # con un tiro o un ítem en marcha, se revisa cuando termina
		super()


func _saltear_caido() -> void:
	_siguiente_turno(false)


func _reanudar() -> void:
	_siguiente_turno(false)


func _estado_extra(_id: int) -> Dictionary:
	return {"fase": fase, "vidas": vidas, "vivos": vivos, "items": items, "esposados": esposados.keys(), "cortado": _facon,
		"ofertas": _ofertas, "cambio_resta": _cambio_resta}


func _al_restaurar(e: Dictionary) -> void:
	fase = e["fase"]
	vidas = e["vidas"]
	vivos = e["vivos"]
	items = e["items"]
	_set_cortado(e["cortado"])
	_actualizar_marcadores()
	if fase == "cambio":
		_ofrecer(e["ofertas"], e["cambio_resta"])
	for id in e["esposados"]:
		var q = mesa.personaje_de(id)
		if q:
			var par := _modelo_item("esposas")
			mesa.add_child(par)
			par.global_transform = Transform3D(_basis_de(id) * ESCALA_ITEM, q.posicion_munecas())
			_esposas_nodos[id] = par
	var p = mesa.personaje_de(jugador_de_turno())
	if p and fase in ["turno", "item"]:
		p.arma_modo = "baja"


# --- Host: ítems ------------------------------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func _srv_item(indice: int, mirando: int) -> void:
	if not multiplayer.is_server() or fase != "turno" or finalizado:
		return
	var id := quien_llama()
	if id != jugador_de_turno():
		return
	if id == _sin_items:
		if id == 1:
			_preso_sin_items(id)
		elif Red.alcanzable(id):
			_preso_sin_items.rpc_id(Red.par(id), id)
		return
	var lista: Array = items[id]
	if indice < 0 or indice >= lista.size():
		return
	var item: String = lista[indice]
	lista.remove_at(indice)
	fase = "item"
	await _usar_item(id, item, mirando, indice)
	if finalizado or fase == "disparo" or fase == "cargando" or fase == "fin":
		return
	if jugador_de_turno() == id and vivos.has(id):
		fase = "turno"
		_set_fase.rpc("turno", vidas, vivos)
		revisar_caidos()


## Host: aplica el ítem, avisa a todos (con lo que necesita la animación) y espera que termine.
## indice: de qué lugar de la mesa salió (-1 = recién robado con la mano larga).
func _usar_item(id: int, item: String, mirando: int, indice: int, robado_a: int = 0) -> void:
	var nombre := Red.nombre_de(id)
	var publico := "%s usó %s" % [nombre, ITEMS[item].nombre]
	if robado_a != 0:
		publico = "%s le robó %s a %s y lo usó" % [nombre, ITEMS[item].nombre, Red.nombre_de(robado_a)]
	var detalle := ""
	var secreto := ""
	var extra := {"robado_a": robado_a}
	match item:
		"anteojos":
			if not _cargador.is_empty():
				secreto = "La próxima bala es " + ("DE VERDAD" if _cargador[0] else "de fogueo")
				extra["bala_secreta"] = _cargador[0]
		"sifon":
			if not _cargador.is_empty():
				var bs: bool = _cargador.pop_front()
				detalle = "Salió una bala " + ("DE VERDAD" if bs else "de fogueo")
				extra["bala"] = bs
		"fernet":
			vidas[id] = mini(int(vidas[id]) + 1, VIDAS)
			detalle = "Recuperó una vida"
		"esposas":
			var obj := mirando if vivos.has(mirando) and mirando != id and not Red.caido(mirando) else _proximo_vivo(id)
			if obj != 0:
				esposados[obj] = true
				detalle = "%s pierde su próximo turno" % Red.nombre_de(obj)
				extra["obj"] = obj
		"facon":
			_facon = true
			detalle = "Le cortó el caño: el próximo tiro saca dos vidas"
		"llamada":
			if _cargador.size() > 1:
				var k := randi_range(1, _cargador.size() - 1)
				secreto = "La bala %d es %s" % [k + 1, "DE VERDAD" if _cargador[k] else "de fogueo"]
			else:
				secreto = "No hay balas de más adelante para contarte"
		"moneda":
			if not _cargador.is_empty():
				_cargador[0] = not _cargador[0]
			detalle = "La próxima bala se dio vuelta"
		"mano_larga":
			# Robar (pelu, 2026-12-28): la cámara del que roba se pone arriba de los ítems del otro,
			# elige uno y se lo guarda (no se usa en el momento).
			var vict := mirando if vivos.has(mirando) and mirando != id and not Red.caido(mirando) and not (items[mirando] as Array).is_empty() else 0
			if vict != 0:
				var suyos: Array = items[vict]
				_robo_resp = -2
				if id == yo():
					_elegir_robo(vict)
				elif Red.alcanzable(id):
					_elegir_robo.rpc_id(Red.par(id), vict)
				else:
					_robo_resp = randi() % suyos.size()
				var espera := 0.0
				while _robo_resp == -2 and espera < TIEMPO_ROBO and not finalizado:
					await get_tree().process_frame
					espera += get_process_delta_time()
				if finalizado:
					return
				_fin_robo.rpc(restante)
				var vi := _robo_resp if _robo_resp >= 0 and _robo_resp < suyos.size() else randi() % suyos.size()
				var robado: String = suyos[vi]
				suyos.remove_at(vi)
				extra["victima"] = vict
				extra["vindice"] = vi
				publico = "%s le robó %s a %s" % [nombre, ITEMS[robado].nombre, Red.nombre_de(vict)]
				detalle = "Se lo guarda para cuando quiera"
				_item_usado.rpc(id, item, indice, publico, detalle, vidas, items, extra)
				await get_tree().create_timer(DURACION_ANIM["mano_larga"]).timeout
				if finalizado:
					return
				(items[id] as Array).append(robado)
				_set_items.rpc(items)
				return
			detalle = "...pero no le robó nada a nadie (mirá a alguien con ítems)"
		"empanada":
			if randf() < 0.5:
				vidas[id] = mini(int(vidas[id]) + 2, VIDAS)
				detalle = "¡Estaba buenísima! +2 vidas"
				extra["bien"] = true
			else:
				vidas[id] = maxi(int(vidas[id]) - 1, 0)
				detalle = "Estaba en mal estado... pierde una vida"
				extra["bien"] = false
				if vidas[id] <= 0:
					vivos.erase(id)
					_muertes.append(id)
					_item_usado.rpc(id, item, indice, publico, detalle, vidas, items, extra)
					await get_tree().create_timer(1.6).timeout
					_muere_empanada.rpc(id)
					fase = "disparo"
					await get_tree().create_timer(3.5).timeout
					if finalizado:
						return
					if vivos.size() <= 1:
						_terminar()
					else:
						_siguiente_turno(false)
					return
	_item_usado.rpc(id, item, indice, publico, detalle, vidas, items, extra)
	if secreto != "":
		var es_bala := extra.has("bala_secreta")
		var bala_s: bool = extra.get("bala_secreta", false)
		if id == yo():
			_secreto(secreto, es_bala, bala_s)
		elif Red.alcanzable(id):
			_secreto.rpc_id(Red.par(id), secreto, es_bala, bala_s)
	await get_tree().create_timer(DURACION_ANIM.get(item, 2.0)).timeout
	# Sifón (sacó la última de verdad) o moneda (la dio vuelta): si ya no queda ninguna de verdad,
	# seguir jugando no tiene sentido (pelu): se recarga.
	if item in ["sifon", "moneda"] and _solo_fogueo() and not finalizado:
		if not _cargador.is_empty():
			_aviso_todos.rpc("Quedaban solo balas de fogueo: se recarga")
		fase = "cargando"
		await _recargar(true)


# --- Cambio de objetos al recargar -----------------------------------------------------------
# Al que ya tiene MAX_ITEMS le ofrecen los nuevos de a uno: mira uno suyo y lo cambia, o no lo quiere.
# Eligen todos a la vez (pelu, 2027-01-01).

var _ofertas: Dictionary = {}       ## id -> claves que le falta decidir (la primera es la que elige ahora)
var _ofertas_nodos: Dictionary = {} ## id -> Array[Node3D], en el mismo orden
var _cambio_resta := 0.0
var _traba_hasta := 0               ## después de elegir y al cerrarse el cambio, las teclas no hacen nada por un momento (que E no dispare)


## Host: los muestra y espera que elijan todos (o que se acabe el tiempo).
func _esperar_cambios(sobran: Dictionary) -> void:
	_ofrecer.rpc(sobran, TIEMPO_CAMBIO)
	while _cambio_resta > 0.0 and not finalizado:
		if _ofertas.keys().all(func(id): return Red.caido(id)):
			break
		await get_tree().process_frame
	if not finalizado:
		_cerrar_cambio.rpc()


@rpc("authority", "call_local", "reliable")
func _ofrecer(ofertas_: Dictionary, segundos: float) -> void:
	fase = "cambio"
	_ofertas = ofertas_
	_cambio_resta = segundos
	_seg_mostrado = -1
	for id in _ofertas:
		_ofertas_nodos[id] = []
		for clave in _ofertas[id]:
			var n := _modelo_item(clave)
			mesa.add_child(n)
			n.global_transform = Transform3D(_basis_de(id), _pos_oferta(id, 0, 1))
			n.scale = Vector3.ONE * 0.01
			_ofertas_nodos[id].append(n)
		_acomodar_ofertas(id)
	if _ofertas.has(yo()):
		Sonidos.tocar("mi_turno", -6.0)


## Los nuevos esperan en el aire, pasando la fila de los tuyos.
func _pos_oferta(id: int, i: int, n: int) -> Vector3:
	var p = mesa.personaje_de(id)
	if p == null:
		return Vector3.ZERO
	return p.posicion_anotador() + _basis_de(id) * Vector3((float(i) - (n - 1) / 2.0) * 0.24, 0.18 if i == 0 else 0.1, FILA - 0.25)


func _acomodar_ofertas(id: int) -> void:
	var lista: Array = _ofertas_nodos.get(id, [])
	for i in lista.size():
		var n: Node3D = lista[i]
		_apoyar(n, true)
		if n.get_node_or_null("Aro"):
			n.get_node("Aro").visible = i == 0 and id == yo()
		var tw: Tween = n.create_tween().set_parallel()
		tw.tween_property(n, "global_position", _pos_oferta(id, i, lista.size()), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "scale", Vector3.ONE * ESCALA_ITEM * (1.0 if i == 0 else 0.7), 0.3)


## indice: cuál de los suyos entrega (-1 = no quiere el nuevo). quedan: cuántos le faltaba decidir cuando
## apretó; si no coincide es una tecla repetida de la oferta anterior.
@rpc("any_peer", "call_local", "reliable")
func _srv_cambio(indice: int, quedan: int) -> void:
	if not multiplayer.is_server() or fase != "cambio" or finalizado:
		return
	var id := quien_llama()
	if not _ofertas.has(id) or (_ofertas[id] as Array).size() != quedan:
		return
	var mios: Array = items[id]
	var nuevo: String = _ofertas[id].pop_front()
	if _ofertas[id].is_empty():
		_ofertas.erase(id)
	if indice >= 0 and indice < mios.size():
		mios[indice] = nuevo
	else:
		indice = -1
	_cambiado.rpc(id, indice, items, _ofertas)


@rpc("authority", "call_local", "reliable")
func _cambiado(id: int, indice: int, items_: Dictionary, ofertas_: Dictionary) -> void:
	items = items_
	_ofertas = ofertas_
	_seg_mostrado = -1
	var lista: Array = _ofertas_nodos.get(id, [])
	if not lista.is_empty():
		var sale: Node3D = lista.pop_front()
		var mios: Array = _slots.get(id, [])
		if indice >= 0 and indice < mios.size():   # el nuevo ocupa el lugar del que se va
			var nuevo := sale
			sale = mios[indice]
			mios[indice] = nuevo
			nuevo.get_node("Aro").visible = false
		_achicar(sale)
	_refrescar_slots()
	_acomodar_ofertas(id)
	if id == yo():
		Sonidos.tocar("boton", -6.0)


@rpc("authority", "call_local", "reliable")
func _cerrar_cambio() -> void:
	fase = "cargando"
	_ofertas = {}
	for lista in _ofertas_nodos.values():
		for n in lista:
			_achicar(n)
	_ofertas_nodos.clear()
	_traba_hasta = Time.get_ticks_msec() + 800
	mesa.set_turno_grande("")


func _achicar(n: Node3D) -> void:
	if not is_instance_valid(n):
		return
	var tw: Tween = n.create_tween()
	tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.2)
	tw.tween_callback(n.queue_free)


func _paso_cambio(delta: float) -> void:
	_cambio_resta = maxf(_cambio_resta - delta, 0.0)
	var item := _item_que_miro()
	var seg := ceili(_cambio_resta)
	if item == _item_mirado and seg == _seg_mostrado:
		return
	_item_mirado = item
	_seg_mostrado = seg
	var reloj := " · 0:%02d" % seg
	if _ofertas.has(yo()):
		var d: Dictionary = ITEMS[_ofertas[yo()][0]]
		mesa.set_turno_grande("Te dan: " + d.nombre + reloj, "%s · Mirá cuál de los tuyos dejás · Q: No lo quiero" % d.ayuda, seg <= 5)
	else:
		mesa.set_turno_grande("Cambiando objetos" + reloj, "Falta%s %s" % ["" if _ofertas.size() == 1 else "n", ", ".join(_ofertas.keys().map(func(i): return Red.nombre_de(i)))] if not _ofertas.is_empty() else "", false)


func _input_cambio(k: int) -> void:
	if not _ofertas.has(yo()) or Time.get_ticks_msec() < _traba_hasta:
		return
	var cual := -2
	if k == KEY_Q:
		cual = -1
	elif k == KEY_E and _item_mirado >= 0:
		cual = _item_mirado
	elif k >= KEY_1 and k < KEY_1 + MAX_ITEMS:
		cual = k - KEY_1
	if cual != -2:
		_traba_hasta = Time.get_ticks_msec() + 400   # un doble toque no decide también por el siguiente
		_srv_cambio.rpc_id(1, cual, (_ofertas[yo()] as Array).size())
		get_viewport().set_input_as_handled()


# --- Robo con la mano larga ----------------------------------------------------------------

const TIEMPO_ROBO := 15.0           ## para elegir qué robar; si no, uno al azar
var _robo_resp := -2                ## host: lo que eligió el que roba (-2 = todavía nada)
var _robo_vict := 0                 ## en la PC del que roba: a quién le está eligiendo
var _robo_sel := 0
var _robo_signo := 1
var _robo_cam: Camera3D


## En la PC del que roba: la cámara va arriba de los ítems del otro.
@rpc("authority", "call_remote", "reliable")
func _elegir_robo(vict: int) -> void:
	_robo_vict = vict
	_robo_sel = 0
	var lista: Array = _slots.get(vict, [])
	if lista.is_empty():
		return
	var centro := Vector3.ZERO
	for n in lista:
		centro += n.get_meta("base", n.global_position)
	centro /= float(lista.size())
	var q = mesa.personaje_de(vict)
	var hacia_el: Vector3 = (q.global_position - centro) if q else Vector3.FORWARD
	hacia_el.y = 0.0
	_robo_cam = Camera3D.new()
	_robo_cam.fov = 50.0
	mesa.add_child(_robo_cam)
	# Arriba y un poco del lado de la mesa (de frente a los ítems, el dueño atrás)
	_robo_cam.global_position = centro - hacia_el.normalized() * 0.42 + Vector3(0, 0.72, 0)
	_robo_cam.look_at(centro, Vector3.UP)
	_robo_cam.make_current()
	# A/D tienen que ir para el lado que se ve en pantalla (la fila del otro está al revés)
	_robo_signo = -1 if _basis_de(vict).x.dot(_robo_cam.global_basis.x) < 0.0 else 1
	Sonidos.tocar("mi_turno", -6.0)
	mesa.set_turno_grande("Mano larga", "Elegí con A y D qué robarle a %s" % Red.nombre_de(vict))


@rpc("authority", "call_local", "reliable")
func _fin_robo(reloj: float) -> void:
	_seg_mostrado = -1   # que vuelva la comanda del turno
	restante = reloj   # mientras elegía, el reloj del host estaba parado
	if _robo_vict != 0:
		for n in _slots.get(absi(_robo_vict), []):
			if is_instance_valid(n) and n.get_node_or_null("Aro"):
				n.get_node("Aro").visible = false
	_robo_vict = 0
	if is_instance_valid(_robo_cam):
		_robo_cam.queue_free()
		if mesa.camara():
			mesa.camara().make_current()
	_robo_cam = null
	_aviso_ruleta("", 0.0)


@rpc("any_peer", "call_local", "reliable")
func _srv_robo(indice: int) -> void:
	if multiplayer.is_server() and quien_llama() == jugador_de_turno() and _robo_resp == -2:
		_robo_resp = indice


@rpc("authority", "call_local", "reliable")
func _set_items(items_: Dictionary) -> void:
	items = items_
	_refrescar_slots()
	_actualizar_hud()


func _input_robo(k: int) -> void:
	var lista: Array = _slots.get(_robo_vict, [])
	if lista.is_empty():
		return
	if k in [KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT]:
		var paso := _robo_signo if k in [KEY_D, KEY_RIGHT] else -_robo_signo
		_robo_sel = posmod(_robo_sel + paso, lista.size())
		Sonidos.tocar("tic", -8.0)
	elif k >= KEY_1 and k < KEY_1 + MAX_ITEMS and k - KEY_1 < lista.size():
		_robo_sel = k - KEY_1
		Sonidos.tocar("tic", -8.0)
	elif k == KEY_E or k == KEY_ENTER or k == KEY_KP_ENTER:
		_srv_robo.rpc_id(1, _robo_sel)
		_robo_vict = -_robo_vict   # ya eligió: no más teclas (la cámara vuelve con _fin_robo)


func _resaltar_robo() -> void:
	var vict := absi(_robo_vict)
	var lista: Array = _slots.get(vict, [])
	for i in lista.size():
		var n: Node3D = lista[i]
		if not is_instance_valid(n) or not n.has_meta("base"):
			continue
		var si := i == _robo_sel
		var aro = n.get_node_or_null("Aro")
		if aro:
			aro.visible = si
		n.global_position = n.global_position.lerp(n.get_meta("base") + Vector3(0, 0.06 if si else 0.0, 0), 0.25)
		if si:
			var clave: String = n.get_meta("clave")
			_mostrar_etiqueta(n, ITEMS[clave].ayuda, "E", "Robárselo")


## Host: en el tambor no queda ninguna de verdad (o está vacío).
func _solo_fogueo() -> bool:
	return not _cargador.has(true)


@rpc("authority", "call_local", "reliable")
func _aviso_todos(texto: String) -> void:
	_aviso_ruleta(texto, 3.0)


func _proximo_vivo(id: int) -> int:
	var i := orden.find(id)
	for paso in range(1, orden.size()):
		var otro: int = orden[(i + paso) % orden.size()]
		if vivos.has(otro) and not Red.caido(otro):
			return otro
	return 0


# --- RPC a todos -------------------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _set_fase(nueva: String, vidas_: Dictionary, vivos_: Array) -> void:
	fase = nueva
	vidas = vidas_
	vivos = vivos_
	if nueva == "turno":
		tiempo_turno = TIEMPO_TURNO
	_actualizar_marcadores()


func _al_cambiar_turno(id: int) -> void:
	_seg_mostrado = -1
	for p in mesa.personajes.values():
		p.arma_modo = ""
	var p = mesa.personaje_de(id)
	if p:
		p.arma_modo = "baja"
	if id == yo():
		Sonidos.tocar("mi_turno")
	else:
		Sonidos.tocar("turno", -8.0)
	_actualizar_banner()
	_actualizar_hud()


@rpc("authority", "call_local", "reliable")
func _cargado(n: int, buenas: int, items_: Dictionary) -> void:
	fase = "cargando"
	tiempo_turno = 0.0
	items = items_
	for p in mesa.personajes.values():
		p.arma_modo = ""
	mesa.set_turno_grande("")
	mesa.cartel_final("Se cargaron %d balas" % n, "%d de verdad  ·  %d de fogueo" % [buenas, n - buenas], MOSTRAR_BALAS_SEG - 0.5)
	Sonidos.tocar("recarga", -2.0)
	_mostrar_balas(buenas, n - buenas)
	_actualizar_marcadores()
	_actualizar_hud()


## Antes del gatillo baja la música, el ambiente y las luces; después vuelven.
func _tension(activa: bool) -> void:
	for bus in [Micro.BUS_MUSICA, Micro.BUS_AMBIENTE]:
		var i := AudioServer.get_bus_index(bus)
		if i < 0:
			continue
		if not AudioServer.has_meta("tension_" + bus):
			AudioServer.set_meta("tension_" + bus, AudioServer.get_bus_volume_db(i))
		var base: float = AudioServer.get_meta("tension_" + bus)
		var desde := AudioServer.get_bus_volume_db(i)
		var hasta := base - (28.0 if bus == Micro.BUS_MUSICA else 12.0) if activa else base
		var tw := create_tween()
		tw.tween_method(func(v: float): AudioServer.set_bus_volume_db(i, v), desde, hasta, 0.5 if activa else 1.2)
		if not activa:
			tw.tween_callback(func(): AudioServer.remove_meta("tension_" + bus))
	get_tree().call_group("bodegon", "set_animo", "tension" if activa else "normal")


## Si el minijuego se cierra en pleno suspenso, la música y las luces vuelven ya.
func _deshacer_tension() -> void:
	for bus in [Micro.BUS_MUSICA, Micro.BUS_AMBIENTE]:
		if AudioServer.has_meta("tension_" + bus):
			var i := AudioServer.get_bus_index(bus)
			if i >= 0:
				AudioServer.set_bus_volume_db(i, AudioServer.get_meta("tension_" + bus))
			AudioServer.remove_meta("tension_" + bus)
	if is_inside_tree():
		get_tree().call_group("bodegon", "set_animo", "normal")


@rpc("authority", "call_local", "reliable")
func _disparo(tirador: int, blanco: int, bala: bool, dano: int, vidas_blanco: int, espera: float = 0.0) -> void:
	fase = "disparo"
	tiempo_turno = 0.0
	mesa.set_turno_grande("")
	var p = mesa.personaje_de(tirador)
	var q = mesa.personaje_de(blanco)
	if p == null:
		return
	if tirador == blanco:
		p.arma_modo = "sien"
	else:
		p.arma_modo = "apunta"
		if q:
			p.arma_blanco = q.posicion_ojos()
	# Martillo y silencio (todos achinan los ojos esperando el tiro)
	for r in mesa.personajes.values():
		if r != p:
			r.reaccionar("tension", p.global_position)
	_tension(true)
	await get_tree().create_timer(0.9).timeout
	Sonidos.tocar_en("martillo", _boca_del_cano(), 0.0)
	Micro.atenuar_voces(-16.0, 1.0 + espera)
	# Latidos mientras se espera el tiro (cada vez más fuertes)
	var t_lat := 0.0
	var n_lat := 0
	while t_lat < 0.7 + espera:
		Sonidos.tocar("latido", -10.0 + n_lat * 2.5)
		n_lat += 1
		var paso := minf(0.62, 0.7 + espera - t_lat)
		await get_tree().create_timer(paso).timeout
		t_lat += paso
	_tension(false)
	if not is_instance_valid(p):
		return
	vidas[blanco] = vidas_blanco
	if not bala:
		_set_cortado(false)
		Sonidos.tocar_en("clic_seco", _boca_del_cano(), 2.0)
		p.set_expresion("eyes_wide", 1.0)
		if q and q != p:
			q.set_expresion("smile", 1.5)
		for r in mesa.personajes.values():
			if r != p and r != q:
				r.reaccionar("alivio", p.global_position)
		_actualizar_marcadores()
		await get_tree().create_timer(0.9).timeout
		if is_instance_valid(p) and fase == "disparo":
			p.arma_modo = "baja"
		return
	# ¡PUM!
	var muere := vidas_blanco <= 0
	var boca := _boca_del_cano()
	get_tree().create_timer(0.6).timeout.connect(func(): _set_cortado(false))
	Sonidos.tocar("disparo", 3.0)
	_flash(boca)
	_humo(boca, p.arma_transform.basis * Vector3(0, 0, -1))
	p.retroceso()
	for r in mesa.personajes.values():
		if r != q:
			r.reaccionar("tiro", boca)
	var mi_cerca := blanco == yo() or tirador == yo()
	mesa.sacudir_camara(1.0 if mi_cerca else 0.6)
	Sonidos.tocar("pitido", -4.0 if mi_cerca else -14.0)
	if q:
		var cabeza: Vector3 = q.posicion_ojos()
		var dir: Vector3 = (cabeza - boca).normalized()
		if muere:
			Engine.time_scale = CAMARA_LENTA
			get_tree().create_timer(CAMARA_LENTA_SEG, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)
			q.reventar_ya(dir)
			if blanco == yo():
				Micro.morir_tras(0.0)
				mesa._actualizar_controles()
				get_tree().create_timer(3.5).timeout.connect(func():
					if is_instance_valid(mesa) and Micro.muerto:
						mesa.set_espectador(true))
			mesa.cartel_final("%s quedó afuera" % Red.nombre_de(blanco), "", 2.6)
		else:
			q.recibir_tiro(dir)
			Gore.herida(mesa.contenedor_sangre(), cabeza, dir)
			for r in mesa.personajes.values():
				if r != q and not r.explotado and r.global_position.distance_to(q.global_position) < 1.6:
					r.manchar(cabeza, 0.5)
			if blanco == yo():
				mesa.salpicar_camara(0.6)
			if dano >= 2:
				mesa.cartel_final("¡FACÓN! -2 vidas", "", 1.6)
	_actualizar_marcadores()
	await get_tree().create_timer(0.8).timeout
	if is_instance_valid(p) and fase == "disparo" and not p.explotado:
		p.arma_modo = "baja"


@rpc("authority", "call_local", "reliable")
func _item_usado(id: int, item: String, indice: int, publico: String, detalle: String, vidas_: Dictionary, items_: Dictionary, extra: Dictionary) -> void:
	fase = "item"
	var vidas_antes := vidas.duplicate()
	vidas = vidas_
	# El objeto que se usa sale de su lugar en la mesa (los demás se reacomodan)
	var nodo: Node3D = _sacar_slot(id, indice)
	var victima: int = extra.get("victima", 0)
	var robado_nodo: Node3D = _sacar_slot(victima, int(extra.get("vindice", -1))) if victima != 0 else null
	items = items_
	extra["antes"] = (items.get(id, []) as Array).size()
	_refrescar_slots()
	_avisito(publico, detalle)
	_animar_item(id, item, nodo, extra, robado_nodo, vidas_antes)
	_actualizar_hud()


@rpc("authority", "call_local", "reliable")
func _secreto(texto: String, es_bala: bool = false, bala: bool = false) -> void:
	if es_bala:
		# Los anteojos: lo ves cuando sale la bala (lo muestra la animación)
		_bala_vista = 1 if bala else 0
		return
	await get_tree().create_timer(1.4).timeout   # cuando el tubo llega a la oreja
	_aviso_ruleta("Te dicen al oído: " + texto, 3.4)
	Sonidos.tocar("pasar", -4.0)


@rpc("authority", "call_local", "reliable")
func _esposas_sueltas(id: int) -> void:
	mesa.cartel_final("%s está esposado" % Red.nombre_de(id), "Pierde el turno", 1.8)
	var e: Node3D = _esposas_nodos.get(id)
	_esposas_nodos.erase(id)
	if is_instance_valid(e):
		Sonidos.tocar_en("esposas", e.global_position, -2.0)
		var tw: Tween = e.create_tween()
		tw.tween_interval(1.2)
		tw.tween_property(e, "scale", Vector3.ONE * 0.01, 0.3)
		tw.tween_callback(e.queue_free)


@rpc("authority", "call_local", "reliable")
func _muere_empanada(id: int) -> void:
	vivos.erase(id)
	vidas[id] = 0
	var p = mesa.personaje_de(id)
	if p:
		p.explotar()
	if id == yo():
		Micro.morir_tras(p.INFLADO_SEG if p else 0.0)
		get_tree().create_timer(3.5).timeout.connect(func():
			if is_instance_valid(mesa) and Micro.muerto:
				mesa.set_espectador(true))
	_actualizar_marcadores()


@rpc("authority", "call_local", "reliable")
func _fin(ganador: int) -> void:
	fase = "fin"
	tiempo_turno = 0.0
	for p in mesa.personajes.values():
		p.arma_modo = ""
	# Se levanta lo que sobró: ahí el bartender deja la cerveza y los maníes
	for id in items:
		items[id] = []
	_refrescar_slots()
	_actualizar_hud()
	mesa.set_turno_grande("")
	if ganador != 0:
		mesa.cartel_final("¡Ganó %s!" % Red.nombre_de(ganador), "El último que quedó vivo", DEMORA_FINAL - 1.0)
		var p = mesa.personaje_de(ganador)
		if p:
			p.celebrar()
	Sonidos.tocar("fin")


# --- Entrada local -------------------------------------------------------------------------

func _a_quien_miro() -> int:
	var cam: Camera3D = mesa.camara()
	if cam == null or mesa.mouse_libre():
		return 0
	var mejor := 0
	var mejor_ang := ANGULO_APUNTAR
	for id in vivos:
		if id == yo() or Red.caido(id):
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
	if _robo_vict > 0:
		_input_robo(event.keycode)
		get_viewport().set_input_as_handled()
		return
	if fase == "cambio" and not finalizado:
		_input_cambio(event.keycode)
		return
	if fase != "turno" or not es_mi_turno() or finalizado or Time.get_ticks_msec() < _traba_hasta:
		return
	var k: int = event.keycode
	var mios: Array = items.get(yo(), [])
	if k == KEY_E:
		if _pendiente >= 0:
			# esposas / mano larga esperando a quién
			if _item_mirado == _pendiente or _pendiente >= mios.size():
				_pendiente = -1
			elif _mirando_a != 0:
				_srv_item.rpc_id(1, _pendiente, _mirando_a)
				_pendiente = -1
			_actualizar_banner()
			get_viewport().set_input_as_handled()
		elif _item_mirado >= 0 and _item_mirado < mios.size():
			if mios[_item_mirado] in ["esposas", "mano_larga"]:
				_pendiente = _item_mirado
				Sonidos.tocar("boton", -8.0)
				_actualizar_banner()
			else:
				_srv_item.rpc_id(1, _item_mirado, 0)
			get_viewport().set_input_as_handled()
		elif _mirando_a != 0:
			_srv_disparar.rpc_id(1, _mirando_a)
			get_viewport().set_input_as_handled()
	elif k == KEY_F:
		_pendiente = -1
		_srv_disparar.rpc_id(1, yo())
		get_viewport().set_input_as_handled()
	elif k >= KEY_1 and k < KEY_1 + MAX_ITEMS:
		var i: int = k - KEY_1
		if i < mios.size():
			_pendiente = -1
			_srv_item.rpc_id(1, i, _a_quien_miro())
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	super(delta)
	if mesa == null:
		return
	if fase == "item":
		restante += delta   # mientras se ve la animación no corre el reloj
	_mover_revolver(delta)
	if fase == "turno":
		var mirando := _a_quien_miro() if es_mi_turno() else 0
		var item := _item_que_miro()
		if item >= 0 and _pendiente < 0:
			mirando = 0   # mirás el ítem, no a la persona
		if mirando != _mirando_a or item != _item_mirado:
			_mirando_a = mirando
			_item_mirado = item
			_actualizar_banner()
		var seg := ceili(restante)
		if seg != _seg_mostrado:
			_seg_mostrado = seg
			_actualizar_banner()
	elif fase == "cambio":
		_paso_cambio(delta)
	else:
		_item_mirado = -1
		_pendiente = -1
	_actualizar_resalte()
	if _robo_vict != 0:
		_resaltar_robo()
	# La mano izquierda acompaña al ítem que se está usando
	for id in _en_mano.keys():
		var n: Node3D = _en_mano[id]
		var p = mesa.personaje_de(id)
		if p and is_instance_valid(n):
			if n.has_meta("agarre"):
				var ag: Vector2 = n.get_meta("agarre")
				p.mano_izq_agarra(n.global_transform, ag.x * ESCALA_ITEM, ag.y * ESCALA_ITEM)
			else:
				p.mano_izq_hacia(n.global_position)
		else:
			_en_mano.erase(id)
	# Fósforos arriba de la cabeza (siguen al personaje)
	for id in _vidas_lbl:
		var p = mesa.personaje_de(id)
		var l: Node3D = _vidas_lbl[id]
		if p and is_instance_valid(l):
			l.global_position = p.posicion_ojos() + Vector3(0, 0.42, 0)


func _actualizar_banner() -> void:
	if fase != "turno" or _robo_vict != 0:
		return
	var id := jugador_de_turno()
	var reloj := "%d:%02d" % [int(restante) / 60, int(restante) % 60]
	if id == yo():
		var sub := "Tirale a alguien o tirate vos  ·  E: al que mirás  ·  F: a vos"
		if _pendiente >= 0:
			sub = "Mirá a quién"
			if _mirando_a != 0:
				sub += "  ·  E: usarlo con %s" % Red.nombre_de(_mirando_a)
		elif _item_mirado >= 0:
			sub = "Tirale a alguien o tirate vos  ·  F: a vos"
		elif _mirando_a != 0:
			sub = "Tirale a alguien o tirate vos  ·  E: tirarle a %s  ·  F: a vos" % Red.nombre_de(_mirando_a)
		mesa.set_turno_grande("TE TOCA · " + reloj, sub, restante < 10.0)
	else:
		mesa.set_turno_grande("Turno de %s · %s" % [Red.nombre_de(id), reloj], "Tiene el revólver", false)


# --- Visual ----------------------------------------------------------------------------------

func _armar_revolver() -> void:
	_revolver = Node3D.new()
	_revolver.name = "Revolver"
	mesa.add_child(_revolver)
	var metal := Geo.mat(Color(0.12, 0.12, 0.13), 0.35, 0.8)
	var madera := Geo.madera(Color(0.38, 0.18, 0.07), Color(0.18, 0.07, 0.02), 1, 0.5)
	var g := Node3D.new()
	g.scale = Vector3.ONE * ESCALA_REVOLVER
	_revolver.add_child(g)
	var modelo := _glb("revolver")
	if modelo:
		g.add_child(modelo)
		_tambor = modelo.find_child("Tambor", true, false) as MeshInstance3D
		_cano = modelo.find_child("Cano", true, false) as MeshInstance3D
		_punta = modelo.find_child("CanoPunta", true, false) as Node3D
	else:
		_revolver_a_mano(g, metal, madera)
	_fogonazo = OmniLight3D.new()
	_fogonazo.light_color = Color(1.0, 0.75, 0.35)
	_fogonazo.omni_range = 4.0
	_fogonazo.light_energy = 0.0
	mesa.add_child(_fogonazo)
	_revolver.position = Vector3(0, Bodegon.ALTO_MESA + 0.035, 0)
	_revolver.rotation = Vector3(0, 0, PI / 2)


## El revólver hecho con piezas (si falta el glb).
func _revolver_a_mano(g: Node3D, metal: Material, madera: Material) -> void:
	Geo.caja(g, Vector3(0.022, 0.032, 0.07), Vector3(0, 0, 0), metal)                      # armazón
	_tambor = Geo.cilindro(g, 0.02, 0.02, 0.036, Vector3(0, 0.002, -0.005), metal, Vector3(PI / 2, 0, 0), 6)   # tambor
	_cano = Geo.cilindro(g, 0.0075, 0.0075, 0.11, Vector3(0, 0.01, -0.085), metal, Vector3(PI / 2, 0, 0), 10) # caño
	Geo.caja(g, Vector3(0.006, 0.01, 0.006), Vector3(0, 0.02, -0.135), metal)               # mira
	Geo.caja(g, Vector3(0.008, 0.014, 0.012), Vector3(0, 0.022, 0.034), metal)              # martillo
	var culata := Geo.caja(g, Vector3(0.024, 0.075, 0.032), Vector3(0, -0.045, 0.045), madera)
	culata.rotation.x = 0.35
	Geo.toroide(g, 0.012, 0.016, Vector3(0, -0.022, 0.01), metal, Vector3(0, 0, PI / 2))      # guardamonte


func _mover_revolver(delta: float) -> void:
	if not is_instance_valid(_revolver):
		return
	var p = mesa.personaje_de(jugador_de_turno()) if fase in ["turno", "disparo", "item"] else null
	if p and p.tiene_arma_en_mano():
		_revolver.global_transform = p.arma_transform
	else:
		# Acostado en el medio de la mesa, girando despacito (como la botellita)
		var t := Transform3D(Basis(Vector3.UP, Time.get_ticks_msec() / 1000.0 * 0.25) * Basis(Vector3(0, 0, 1), PI / 2), Vector3(0, Bodegon.ALTO_MESA + 0.035, 0))
		_revolver.global_transform = _revolver.global_transform.interpolate_with(t, 1.0 - exp(-delta * 6.0))
	if _fogonazo.light_energy > 0.0:
		_fogonazo.light_energy = maxf(_fogonazo.light_energy - delta * 120.0, 0.0)


func _boca_del_cano() -> Vector3:
	if is_instance_valid(_revolver):
		return _revolver.global_transform * (Vector3(0, 0.01, -0.08 if _cortado else -0.15) * ESCALA_REVOLVER)
	return Vector3(0, 1, 0)


func _flash(donde: Vector3) -> void:
	_fogonazo.global_position = donde
	_fogonazo.light_energy = 14.0
	var bola := MeshInstance3D.new()
	var e := SphereMesh.new()
	e.radius = 0.06
	e.height = 0.12
	bola.mesh = e
	bola.material_override = Geo.emisivo(Color(1.0, 0.8, 0.35), 8.0)
	mesa.add_child(bola)
	bola.global_position = donde
	var tw: Tween = bola.create_tween()
	tw.tween_property(bola, "scale", Vector3.ONE * 2.2, 0.06)
	tw.tween_property(bola, "scale", Vector3.ONE * 0.01, 0.05)
	tw.tween_callback(bola.queue_free)


func _humo(donde: Vector3, dir: Vector3) -> void:
	var h := CPUParticles3D.new()
	h.amount = 40
	h.lifetime = 2.4
	h.one_shot = true
	h.explosiveness = 0.85
	h.direction = dir
	h.spread = 25.0
	h.initial_velocity_min = 0.4
	h.initial_velocity_max = 1.4
	h.damping_min = 1.5
	h.damping_max = 2.5
	h.gravity = Vector3(0, 0.25, 0)
	h.scale_amount_min = 1.0
	h.scale_amount_max = 3.0
	var curva := Curve.new()
	curva.add_point(Vector2(0, 0.4))
	curva.add_point(Vector2(1, 1.0))
	h.scale_amount_curve = curva
	var m := SphereMesh.new()
	m.radius = 0.04
	m.height = 0.08
	m.radial_segments = 8
	m.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.73, 0.7, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	m.material = mat
	h.mesh = m
	var col := Gradient.new()
	col.colors = PackedColorArray([Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)])
	h.color_ramp = col
	mesa.add_child(h)
	h.global_position = donde
	h.emitting = true
	get_tree().create_timer(3.0).timeout.connect(h.queue_free)


func _mostrar_balas(buenas: int, fogueo: int) -> void:
	if is_instance_valid(_balas_mesa):
		_balas_mesa.queue_free()
	_balas_mesa = Node3D.new()
	mesa.add_child(_balas_mesa)
	var roja := Geo.mat(Color(0.75, 0.06, 0.05), 0.4, 0.2)
	var gris := Geo.mat(GRIS_FOGUEO, 0.5, 0.1)
	var gris_culo := Geo.mat(GRIS_FOGUEO * 0.85, 0.45, 0.5)
	var laton := Geo.mat(Color(0.8, 0.62, 0.25), 0.3, 0.9)
	var n := buenas + fogueo
	for i in n:
		var b := Node3D.new()
		_balas_mesa.add_child(b)
		b.position = Vector3((float(i) - (n - 1) / 2.0) * 0.09, Bodegon.ALTO_MESA + 0.02, 0.25)
		var m := _glb("bala_verdad" if i < buenas else "bala_fogueo")
		if m:
			m.scale = Vector3.ONE * 1.33   # las de la carga se muestran un poco más grandes
			b.add_child(m)
		else:
			Geo.cilindro(b, 0.016, 0.016, 0.05, Vector3(0, 0.025, 0), roja if i < buenas else gris)
			Geo.cilindro(b, 0.018, 0.018, 0.012, Vector3(0, 0.006, 0), laton if i < buenas else gris_culo)
		b.scale = Vector3.ONE * 0.01
		var tw: Tween = b.create_tween()
		tw.tween_interval(i * 0.12)
		tw.tween_property(b, "scale", Vector3.ONE * 1.4, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(MOSTRAR_BALAS_SEG - 1.2 - i * 0.12)
		tw.tween_property(b, "scale", Vector3.ONE * 0.01, 0.2)
	# Que la fila mire a todos: gira de a poco
	var tr: Tween = _balas_mesa.create_tween().set_loops(0)
	tr.tween_property(_balas_mesa, "rotation:y", TAU, 6.0).from(0.0)
	var balas := _balas_mesa
	get_tree().create_timer(MOSTRAR_BALAS_SEG).timeout.connect(func():
		if is_instance_valid(balas):
			balas.queue_free())


func _crear_marcadores(id: int) -> void:
	var v := Fosforos3D.new()
	mesa.add_child(v)
	_vidas_lbl[id] = v


func _actualizar_marcadores() -> void:
	for id in _vidas_lbl:
		var n := int(vidas.get(id, 0))
		var l: Fosforos3D = _vidas_lbl[id]
		if not is_instance_valid(l):
			continue
		l.visible = vivos.has(id) and id != yo()   # las mías se ven abajo a la izquierda
		l.poner(n, VIDAS)
	_refrescar_slots()
	_actualizar_hud()


## Para la interfaz: cuántas vidas me quedan (0 si ya no juego).
func mis_vidas() -> int:
	return int(vidas.get(yo(), 0)) if vivos.has(yo()) else 0


func _armar_hud() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 4
	add_child(_capa)
	_lienzo = Lienzo.new()
	_capa.add_child(_lienzo)
	_hud = UiVidas.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hud.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hud.position += Vector2(44, -36)
	_hud.visible = false
	_lienzo.add_child(_hud)
	_etiqueta = UiEtiqueta.new()
	_lienzo.add_child(_etiqueta)
	# Aviso chico debajo del cartel de turno (para que se vea la animación del ítem)
	_aviso_item = Tema.papelito(26, 8)
	_aviso_item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aviso_item.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_aviso_item.offset_top = 166
	_aviso_item.offset_bottom = 166
	_aviso_item.grow_horizontal = Control.GROW_DIRECTION_BOTH
	Tema.a_medida(_aviso_item)
	Tema.torcer(_aviso_item, 0.7)
	_aviso_item.modulate.a = 0.0
	_lienzo.add_child(_aviso_item)
	_lbl_aviso = Tema.mano("", 30)
	_lbl_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso_item.add_child(_lbl_aviso)


@rpc("authority", "call_local", "reliable")
func _preso_sin_items(id: int, cana := true) -> void:
	var por := "Estás en cana" if cana else "Estás castigado"
	if id == yo():
		_aviso_ruleta("%s: este turno no podés usar objetos" % por, 3.5)
	elif cana:
		_aviso_ruleta("%s está en cana: este turno sin objetos" % Red.nombre_de(id), 3.0)
	else:
		_aviso_ruleta("%s: este turno sin objetos" % Red.nombre_de(id), 3.0)


func _aviso_ruleta(texto: String, seg: float = 2.6) -> void:
	if _aviso_item == null:
		return
	if texto != "":
		_lbl_aviso.text = texto
	if _aviso_item.has_meta("tw"):
		var viejo: Tween = _aviso_item.get_meta("tw")
		if viejo and viejo.is_valid():
			viejo.kill()
	_aviso_item.modulate.a = 1.0
	var tw := _aviso_item.create_tween()
	tw.tween_interval(seg)
	tw.tween_property(_aviso_item, "modulate:a", 0.0, 0.5)
	_aviso_item.set_meta("tw", tw)


func _actualizar_hud() -> void:
	if _hud == null:
		return
	# Tus propias vidas (las de arriba de la cabeza no las ves). Ver mis_vidas().
	_hud.visible = vivos.has(yo())
	_hud.poner(mis_vidas(), VIDAS)


# --- Ítems como objetos sobre la mesa --------------------------------------------------------

const ESCALA_ITEM := 1.5
const SEP_SLOT := 0.17
const SEP_SLOT_LLENA := 0.145   ## con la mesa llena (7 u 8) van más juntos y más chicos: si no, pisan los del de al lado
const FILA := -0.24   ## a qué distancia del papel va la fila (más cerca chocan con las manos)
## Cómo se apoya cada uno en la mesa: [giro, tamaño]. Es para que se reconozca desde tu silla (el teléfono
## muestra el disco, el facón va cruzado) y no se pisen. Al usarlo vuelve a su tamaño de siempre.
const EN_MESA := {
	"anteojos": [0.18, 0.92], "sifon": [0.0, 1.0], "fernet": [0.0, 1.1], "esposas": [0.5, 0.84],
	"facon": [-0.95, 0.72], "llamada": [PI - 0.3, 0.92], "moneda": [0.0, 1.1], "mano_larga": [-0.2, 0.88], "empanada": [0.15, 1.15],
}

var _en_mano: Dictionary = {}       ## id -> Node3D que la mano izquierda sigue
var _robado_nodo: Node3D            ## lo que trajo la mano larga (lo usa el próximo aviso)


func _avisito(titulo: String, sub: String) -> void:
	_aviso_ruleta(titulo + ("\n" + sub if sub != "" else ""), 2.8)
	Sonidos.tocar("boton", -6.0)


## Dónde va el ítem i de n delante de un jugador, sobre el mantel: todos en una fila.
func _pos_slot(id: int, i: int, n: int) -> Vector3:
	var p = mesa.personaje_de(id)
	if p == null:
		return Vector3.ZERO
	var sep := SEP_SLOT_LLENA if _mesa_llena() else SEP_SLOT
	return p.posicion_anotador() + _basis_de(id) * Vector3((float(i) - (n - 1) / 2.0) * sep, 0.0, FILA)


func _mesa_llena() -> bool:
	return orden.size() > 6


## Lo acomoda como va apoyado en la mesa, o lo deja derecho y de su tamaño para usarlo.
func _apoyar(n: Node3D, si: bool) -> void:
	var m: Node3D = n.get_node_or_null("Modelo")
	var clave: String = n.get_meta("clave")
	if m == null or not EN_MESA.has(clave) or n.get_meta("apoyado", false) == si:
		return
	n.set_meta("apoyado", si)
	var giro: float = EN_MESA[clave][0] if si else 0.0
	if clave == "llamada":
		giro = EN_MESA[clave][0]   # el teléfono te sigue mostrando el disco cuando atendés
	var tw: Tween = m.create_tween().set_parallel()
	tw.tween_property(m, "rotation:y", giro, 0.25)
	tw.tween_property(m, "scale", Vector3.ONE * (float(EN_MESA[clave][1]) * (0.86 if _mesa_llena() else 1.0) if si else 1.0), 0.25)


func _basis_de(id: int) -> Basis:
	var p = mesa.personaje_de(id)
	return p.global_basis.orthonormalized() if p else Basis()


func _sacar_slot(id: int, indice: int) -> Node3D:
	if not _slots.has(id):
		return null
	var lista: Array = _slots[id]
	if indice < 0 or indice >= lista.size():
		return null
	var n: Node3D = lista[indice]
	lista.remove_at(indice)
	var l = n.get_node_or_null("Numero")
	if l:
		l.queue_free()
	n.set_meta("fuera", true)
	_apoyar(n, false)
	return n


## Los modelos de la mesa siguen a la lista de ítems de cada uno (en orden).
func _refrescar_slots() -> void:
	if mesa == null:
		return
	for id in orden:
		var viejos: Array = _slots.get(id, [])
		var nuevos: Array = []
		var claves: Array = items.get(id, []) if vivos.has(id) else []
		for clave in claves:
			var usado: Node3D = null
			for n in viejos:
				if is_instance_valid(n) and n.get_meta("clave") == clave:
					usado = n
					break
			if usado:
				viejos.erase(usado)
			else:
				usado = _modelo_item(clave)
				mesa.add_child(usado)
				usado.global_transform = Transform3D(_basis_de(id), _pos_slot(id, nuevos.size(), claves.size()) + Vector3(0, 0.25, 0))
				usado.scale = Vector3.ONE * 0.01
			nuevos.append(usado)
		for n in viejos:
			_achicar(n)
		_slots[id] = nuevos
		for i in nuevos.size():
			var n: Node3D = nuevos[i]
			var destino := _pos_slot(id, i, claves.size())
			_apoyar(n, true)
			var tw: Tween = n.create_tween().set_parallel()
			tw.tween_property(n, "global_position", destino, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(n, "scale", Vector3.ONE * ESCALA_ITEM, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			n.set_meta("base", destino)
			# Sin número abajo de cada ítem (pelu, 2026-12-28): se elige mirándolo (se marca con el aro)
			# + E, o con su tecla de la lista de abajo a la izquierda.


func _material_resalte() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.85, 0.15)
	return m


## En mi turno (o eligiendo qué cambiar): qué ítem mío estoy mirando (-1 = ninguno). Gana si está más cerca de la mira que una persona.
func _item_que_miro() -> int:
	var cam: Camera3D = mesa.camara()
	var puedo := _ofertas.has(yo()) if fase == "cambio" else (fase == "turno" and es_mi_turno())
	if cam == null or mesa.mouse_libre() or not puedo:
		return -1
	var lista: Array = _slots.get(yo(), [])
	var mejor := -1
	var mejor_ang := ANGULO_ITEM
	for i in lista.size():
		var n: Node3D = lista[i]
		if not is_instance_valid(n):
			continue
		var al: Vector3 = (n.global_position + Vector3(0, 0.03, 0) - cam.global_position).normalized()
		var ang := (-cam.global_basis.z).angle_to(al)
		if ang < mejor_ang:
			mejor_ang = ang
			mejor = i
	return mejor


func _actualizar_resalte() -> void:
	var lista: Array = _slots.get(yo(), [])
	var marcado := _pendiente if _pendiente >= 0 else _item_mirado
	_etiqueta.esconder()
	for i in lista.size():
		var n: Node3D = lista[i]
		if not is_instance_valid(n) or not n.has_meta("base"):
			continue
		var aro: Node3D = n.get_node_or_null("Aro")
		var si := i == marcado
		if aro:
			aro.visible = si
		var alto := 0.07 if i == _pendiente else (0.025 if si else 0.0)
		n.global_position = n.global_position.lerp(n.get_meta("base") + Vector3(0, alto, 0), 0.25)
		if si:
			var clave: String = n.get_meta("clave")
			if i == _pendiente:
				_mostrar_etiqueta(n, "Mirá a quién y apretá E.", "E", "Mirando esto: cancelar")
			elif fase == "cambio":
				_mostrar_etiqueta(n, ITEMS[clave].ayuda, "E", "Cambiarlo por: " + ITEMS[_ofertas[yo()][0]].nombre)
			else:
				_mostrar_etiqueta(n, ITEMS[clave].ayuda, "E", ITEMS[clave].accion)


func _mostrar_etiqueta(n: Node3D, texto: String, tecla: String, accion: String) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(n.global_position):
		return
	_etiqueta.mostrar(ITEMS[n.get_meta("clave")].nombre, texto, tecla, accion, _lienzo.a_lienzo(cam.unproject_position(n.global_position + Vector3(0, 0.03, 0))))


# --- Modelos de los ítems --------------------------------------------------------------------

## Modelo hecho en Blender (modelos/ruleta/<nombre>.glb). null si no está.
func _glb(nombre: String) -> Node3D:
	var ruta := "res://modelos/ruleta/%s.glb" % nombre
	if not ResourceLoader.exists(ruta):
		return null
	var ps = Catalogo.modelo(ruta)
	if ps is PackedScene:
		var m: Node3D = ps.instantiate()
		m.name = "Modelo"
		return m
	return null


func _modelo_item(clave: String) -> Node3D:
	var n := Node3D.new()
	n.add_to_group("ruleta_tmp")
	n.set_meta("clave", clave)
	var modelo := _glb(clave)
	if modelo:
		n.add_child(modelo)
		if clave == "sifon":
			n.set_meta("agarre", Vector2(0.075, 0.029))
		elif clave == "fernet":
			n.set_meta("agarre", Vector2(0.04, 0.028))
		var aro_g := Geo.toroide(n, 0.06, 0.068, Vector3(0, 0.002, 0), _material_resalte())
		aro_g.name = "Aro"
		aro_g.visible = false
		return n
	var metal := Geo.mat(Color(0.75, 0.76, 0.8), 0.25, 0.9)
	var negro := Geo.mat(Color(0.05, 0.05, 0.06), 0.4)
	match clave:
		"anteojos":
			var marco := Geo.mat(Color(0.08, 0.06, 0.05), 0.3)
			var lente := Geo.mat(Color(0.25, 0.5, 0.8, 0.55), 0.05)
			lente.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			for lado in [-1.0, 1.0]:
				Geo.toroide(n, 0.02, 0.026, Vector3(lado * 0.03, 0.026, 0), marco, Vector3(PI / 2, 0, 0))
				Geo.cilindro(n, 0.021, 0.021, 0.003, Vector3(lado * 0.03, 0.026, 0), lente, Vector3(PI / 2, 0, 0))
				Geo.caja(n, Vector3(0.004, 0.004, 0.07), Vector3(lado * 0.056, 0.03, 0.035), marco)
			Geo.caja(n, Vector3(0.012, 0.004, 0.004), Vector3(0, 0.034, 0), marco)
		"sifon":
			n.set_meta("agarre", Vector2(0.075, 0.029))
			var vidrio := Geo.vidrio(Color(0.35, 0.6, 0.85, 0.5))
			Geo.cilindro(n, 0.028, 0.03, 0.13, Vector3(0, 0.065, 0), vidrio)
			Geo.cilindro(n, 0.024, 0.024, 0.1, Vector3(0, 0.055, 0), Geo.mat(Color(0.8, 0.9, 1.0, 0.35), 0.1))
			Geo.cilindro(n, 0.02, 0.026, 0.045, Vector3(0, 0.15, 0), metal)
			Geo.cilindro(n, 0.005, 0.005, 0.05, Vector3(0, 0.162, -0.03), metal, Vector3(PI / 2.4, 0, 0))
			Geo.caja(n, Vector3(0.01, 0.006, 0.05), Vector3(0, 0.18, 0.012), metal, Vector3(-0.3, 0, 0))
		"fernet":
			n.set_meta("agarre", Vector2(0.04, 0.028))
			var vidrio := Geo.vidrio(Color(0.9, 0.95, 1.0, 0.3))
			Geo.cilindro(n, 0.03, 0.026, 0.09, Vector3(0, 0.045, 0), vidrio)
			var liq := Geo.cilindro(n, 0.027, 0.024, 0.065, Vector3(0, 0.036, 0), Geo.mat(Color(0.12, 0.05, 0.02), 0.15))
			liq.name = "Liquido"
			var esp := Geo.cilindro(n, 0.027, 0.027, 0.012, Vector3(0, 0.074, 0), Geo.mat(Color(0.78, 0.6, 0.4), 0.8))
			esp.name = "Espuma"
			Geo.caja(n, Vector3(0.012, 0.012, 0.012), Vector3(0.008, 0.06, 0.005), Geo.vidrio(Color(0.9, 0.95, 1.0, 0.6)))
		"esposas":
			for lado in [-1.0, 1.0]:
				Geo.toroide(n, 0.02, 0.027, Vector3(lado * 0.035, 0.005, 0), metal)
			for k in 3:
				Geo.toroide(n, 0.003, 0.006, Vector3(-0.007 + k * 0.007, 0.005, 0), metal, Vector3(0, 0, PI / 2 * k))
		"facon":
			var hoja := Geo.caja(n, Vector3(0.13, 0.004, 0.022), Vector3(-0.055, 0.004, 0), metal)
			hoja.name = "Hoja"
			Geo.caja(n, Vector3(0.006, 0.006, 0.04), Vector3(0.012, 0.005, 0), Geo.mat(Color(0.85, 0.7, 0.3), 0.3, 0.9))
			Geo.cilindro(n, 0.011, 0.012, 0.075, Vector3(0.052, 0.011, 0), Geo.madera(Color(0.35, 0.18, 0.08), Color(0.15, 0.06, 0.02), 0), Vector3(0, 0, PI / 2))
			Geo.cilindro(n, 0.012, 0.012, 0.01, Vector3(0.093, 0.011, 0), Geo.mat(Color(0.85, 0.85, 0.9), 0.3, 0.9), Vector3(0, 0, PI / 2))
		"llamada":
			var rojo := Geo.mat(Color(0.6, 0.06, 0.05), 0.35)
			Geo.caja(n, Vector3(0.1, 0.045, 0.08), Vector3(0, 0.022, 0), rojo)
			Geo.cilindro(n, 0.028, 0.028, 0.006, Vector3(0, 0.03, -0.035), Geo.mat(Color(0.92, 0.9, 0.85), 0.5), Vector3(PI / 2.6, 0, 0))
			var tubo := Node3D.new()
			tubo.name = "Tubo"
			tubo.position = Vector3(0, 0.055, 0.005)
			n.add_child(tubo)
			Geo.caja(tubo, Vector3(0.11, 0.014, 0.018), Vector3(0, 0.01, 0), rojo)
			for lado in [-1.0, 1.0]:
				Geo.cilindro(tubo, 0.015, 0.017, 0.022, Vector3(lado * 0.05, 0.0, 0), rojo)
		"moneda":
			var oro := Geo.mat(Color(0.95, 0.72, 0.2), 0.25, 1.0)
			var c := Geo.cilindro(n, 0.034, 0.034, 0.006, Vector3(0, 0.003, 0), oro, Vector3.ZERO, 24)
			c.name = "Disco"
			Geo.toroide(n, 0.028, 0.034, Vector3(0, 0.004, 0), oro)
		"mano_larga":
			var goma := Geo.mat(Color(0.95, 0.8, 0.1), 0.5)
			Geo.caja(n, Vector3(0.06, 0.018, 0.065), Vector3(0, 0.01, 0), goma)
			for k in 4:
				Geo.cilindro(n, 0.008, 0.009, 0.045, Vector3(-0.022 + k * 0.0147, 0.01, -0.052), goma, Vector3(PI / 2, 0, 0))
			Geo.cilindro(n, 0.009, 0.01, 0.035, Vector3(0.038, 0.01, -0.01), goma, Vector3(PI / 2, 0, 0.9))
			Geo.cilindro(n, 0.03, 0.026, 0.05, Vector3(0, 0.012, 0.055), goma, Vector3(PI / 2, 0, 0))
		"empanada":
			var masa := Geo.mat(Color(0.86, 0.55, 0.2), 0.75)
			var cuerpo := Geo.esfera(n, 0.05, Vector3(0, 0.018, 0), masa, Vector3(1.0, 0.42, 0.62))
			cuerpo.name = "Cuerpo"
			for k in 9:
				var a := PI * (0.1 + 0.8 * k / 8.0)
				Geo.esfera(n, 0.009, Vector3(cos(a) * 0.047, 0.03 - sin(a) * 0.004, -sin(a) * 0.012 + 0.01), Geo.mat(Color(0.75, 0.42, 0.12), 0.7))
	# Aro amarillo para cuando lo mirás
	var aro := Geo.toroide(n, 0.06, 0.068, Vector3(0, 0.002, 0), _material_resalte())
	aro.name = "Aro"
	aro.visible = false
	return n


func _modelo_bala(de_verdad, base: Node3D) -> Node3D:
	var m := _glb("bala_misterio" if not (de_verdad is bool) else ("bala_verdad" if de_verdad else "bala_fogueo"))
	if m:
		base.add_child(m)
		return m
	var b := Node3D.new()
	var color := Color(0.15, 0.15, 0.17)
	var culo := Geo.mat(Color(0.8, 0.62, 0.25), 0.3, 0.9)
	if de_verdad is bool:
		color = Color(0.85, 0.06, 0.05) if de_verdad else GRIS_FOGUEO
		if not de_verdad:
			culo = Geo.mat(GRIS_FOGUEO * 0.85, 0.45, 0.5)   # la de fogueo, toda gris (pelu)
	Geo.cilindro(b, 0.012, 0.012, 0.04, Vector3(0, 0.02, 0), Geo.mat(color, 0.4, 0.2))
	Geo.esfera(b, 0.012, Vector3(0, 0.04, 0), Geo.mat(color, 0.4, 0.2), Vector3(1, 0.9, 1))
	Geo.cilindro(b, 0.014, 0.014, 0.008, Vector3(0, 0.004, 0), culo)
	base.add_child(b)
	return b


func _chispas(donde: Vector3, color: Color, cantidad: int = 24, dir: Vector3 = Vector3.UP, vel: float = 1.6) -> void:
	var c := CPUParticles3D.new()
	c.one_shot = true
	c.amount = cantidad
	c.lifetime = 0.45
	c.explosiveness = 0.9
	c.direction = dir
	c.spread = 55.0
	c.initial_velocity_min = vel * 0.6
	c.initial_velocity_max = vel
	c.gravity = Vector3(0, -6.0, 0)
	c.scale_amount_min = 0.5
	c.scale_amount_max = 1.0
	var m := SphereMesh.new()
	m.radius = 0.004
	m.height = 0.008
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	m.material = mat
	c.mesh = m
	mesa.add_child(c)
	c.global_position = donde
	c.emitting = true
	get_tree().create_timer(1.5).timeout.connect(c.queue_free)


func _pop_texto(donde: Vector3, texto: String, color: Color) -> void:
	var l := Label3D.new()
	l.font = preload("res://scripts/eventos.gd").fuente_con_emoji()
	l.text = texto
	l.font_size = 80
	l.pixel_size = 0.0014
	l.outline_size = 12
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mesa.add_child(l)
	l.global_position = donde
	var tw: Tween = l.create_tween().set_parallel()
	tw.tween_property(l, "global_position", donde + Vector3(0, 0.25, 0), 1.4).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 1.4).set_delay(0.5)
	tw.chain().tween_callback(l.queue_free)


func _set_cortado(si: bool) -> void:
	_cortado = si
	if is_instance_valid(_punta):
		_punta.visible = not si
		return
	if not is_instance_valid(_cano):
		return
	# caño entero: largo 0.11 centrado en z -0.085 (de -0.14 a -0.03); cortado queda la mitad de atrás
	_cano.scale = Vector3(1, 0.5 if si else 1.0, 1)
	_cano.position.z = -0.0575 if si else -0.085
	var mira = _cano.get_parent().get_child(_cano.get_index() + 1)
	if mira is Node3D:
		mira.visible = not si


# --- Animaciones (en todas las PCs) ---------------------------------------------------------

func _ir(n: Node3D, pos: Vector3, dur: float) -> Tween:
	var tw: Tween = n.create_tween()
	tw.tween_property(n, "global_position", pos, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tw


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


func _soltar(id: int, n: Node3D, encogiendo: bool = true) -> void:
	if _en_mano.get(id) == n:
		_en_mano.erase(id)
	if is_instance_valid(n) and encogiendo:
		var tw: Tween = n.create_tween()
		tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.25)
		tw.tween_callback(n.queue_free)


func _animar_item(id: int, item: String, nodo: Node3D, extra: Dictionary, robado_nodo: Node3D, vidas_antes: Dictionary) -> void:
	var p = mesa.personaje_de(id)
	if p == null:
		if is_instance_valid(nodo):
			nodo.queue_free()
		return
	if nodo == null and int(extra.get("robado_a", 0)) != 0 and is_instance_valid(_robado_nodo):
		nodo = _robado_nodo
		_robado_nodo = null
	if not is_instance_valid(nodo):
		nodo = _modelo_item(item)
		mesa.add_child(nodo)
		nodo.global_transform = Transform3D(_basis_de(id), _pos_slot(id, 0, 1))
		nodo.scale = Vector3.ONE * ESCALA_ITEM
	var aro = nodo.get_node_or_null("Aro")
	if aro:
		aro.visible = false
	var b := _basis_de(id)
	var mesa_y: float = p.posicion_anotador().y
	var frente: Vector3 = p.posicion_anotador() + b * Vector3(-0.12, 0.16, -0.12)
	_en_mano[id] = nodo
	match item:
		"fernet":
			await _ir(nodo, frente, 0.4).finished
			await _ir(nodo, p.posicion_boca(), 0.45).finished
			Sonidos.tocar_en("sorbo", nodo.global_position, -2.0)
			var tw: Tween = nodo.create_tween().set_parallel()
			var inclina := 0.9 if p.es_local else 1.5
			tw.tween_method(func(a: float): nodo.global_basis = b * Basis(Vector3.RIGHT, a) * ESCALA_ITEM, 0.0, inclina, 0.6)
			var liq = nodo.find_child("Liquido", true, false)
			if liq:
				tw.tween_property(liq, "scale:y", 0.05, 0.9).set_delay(0.2)
			for nom in ["Espuma", "Hielo"]:
				var extra_n = nodo.find_child(nom, true, false)
				if extra_n:
					tw.tween_property(extra_n, "scale", Vector3.ONE * 0.01, 0.5).set_delay(0.5)
			await _esperar(1.0)
			Sonidos.tocar_en("sorbo", nodo.global_position, -4.0)
			p.set_expresion("smile", 2.0)
			_pop_texto(p.posicion_ojos() + Vector3(0, 0.3, 0), "+1 vida", Color(1, 0.2, 0.25))
			Sonidos.tocar_en("vaso", nodo.global_position, -6.0)
			_actualizar_marcadores()
			_soltar(id, nodo)
		"empanada":
			await _ir(nodo, frente, 0.4).finished
			await _ir(nodo, p.posicion_boca(), 0.45).finished
			var cuerpo = nodo.find_child("Cuerpo", true, false)
			for k in 2:
				Sonidos.tocar_en("mordisco", nodo.global_position, 0.0)
				_chispas(nodo.global_position, Color(0.85, 0.6, 0.25), 10, Vector3.DOWN, 0.6)
				if cuerpo:
					nodo.create_tween().tween_property(nodo, "scale:x", ESCALA_ITEM * (0.62 - k * 0.3), 0.12)
				await _esperar(0.42)
			_soltar(id, nodo)
			if extra.get("bien", false):
				p.set_expresion("smile", 2.5)
				_pop_texto(p.posicion_ojos() + Vector3(0, 0.3, 0), "+2 vidas", Color(1, 0.2, 0.25))
			else:
				p.set_expresion("sad", 2.5)
				_pop_texto(p.posicion_ojos() + Vector3(0, 0.3, 0), "-1 vida", Color(0.4, 0.85, 0.3))
				p.emborrachar(2.0)
			_actualizar_marcadores()
		"facon":
			await _ir(nodo, frente, 0.3).finished
			var cano := _revolver.global_transform * (Vector3(0, 0.012, -0.1) * ESCALA_REVOLVER)
			var eje := (_revolver.global_basis * Vector3(0, 0, -1)).normalized()
			var cruz := (_revolver.global_basis * Vector3(1, 0, 0)).normalized()
			# hoja cruzada sobre el caño
			var arr := Vector3.UP if absf(cruz.y) < 0.9 else eje
			nodo.global_basis = Basis(cruz, arr, cruz.cross(arr)).orthonormalized() * ESCALA_ITEM
			var arriba := cano + Vector3(0, 0.03, 0) + cruz * 0.05
			await _ir(nodo, arriba, 0.4).finished
			Sonidos.tocar_en("serrucho", cano, 0.0)
			for k in 6:
				var tw: Tween = nodo.create_tween()
				tw.tween_property(nodo, "global_position", arriba - cruz * 0.06 - Vector3(0, 0.004 * k, 0), 0.1)
				tw.tween_property(nodo, "global_position", arriba + cruz * 0.02 - Vector3(0, 0.004 * k, 0), 0.1)
				_chispas(cano, Color(1.0, 0.7, 0.2), 14, Vector3.UP, 1.4)
				await tw.finished
			# ¡Se cae la punta del caño!
			var punta := Node3D.new()
			punta.add_to_group("ruleta_tmp")
			mesa.add_child(punta)
			punta.global_transform = Transform3D(_revolver.global_basis, _revolver.global_transform * (Vector3(0, 0.01, -0.1125) * ESCALA_REVOLVER))
			var gp := Node3D.new()
			gp.scale = Vector3.ONE * ESCALA_REVOLVER
			punta.add_child(gp)
			if is_instance_valid(_punta):
				var copia: Node3D = _punta.duplicate()
				copia.visible = true
				copia.position = Vector3.ZERO
				gp.add_child(copia)
			else:
				Geo.cilindro(gp, 0.0075, 0.0075, 0.055, Vector3.ZERO, Geo.mat(Color(0.12, 0.12, 0.13), 0.35, 0.8), Vector3(PI / 2, 0, 0), 10)
			_set_cortado(true)
			_chispas(punta.global_position, Color(1.0, 0.75, 0.25), 30, Vector3.UP, 2.0)
			Sonidos.tocar_en("clic_seco", punta.global_position, -2.0)
			var caida: Tween = punta.create_tween().set_parallel()
			var piso := Vector3(punta.global_position.x, mesa_y + 0.012, punta.global_position.z) + cruz * 0.05
			caida.tween_property(punta, "global_position", piso, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			caida.tween_property(punta, "rotation:z", punta.rotation.z + 2.5, 0.6)
			caida.chain().tween_interval(4.0)
			caida.chain().tween_property(punta, "scale", Vector3.ONE * 0.01, 0.4)
			caida.chain().tween_callback(punta.queue_free)
			p.set_expresion("squint", 1.5)
			await _ir(nodo, frente, 0.3).finished
			_soltar(id, nodo)
		"anteojos":
			await _ir(nodo, frente, 0.3).finished
			nodo.global_basis = b * ESCALA_ITEM
			await _ir(nodo, p.posicion_cara() - Vector3(0, 0.026 * ESCALA_ITEM, 0), 0.45).finished
			_en_mano.erase(id)
			if p.es_local:
				nodo.visible = false   # ya los tenés puestos (si no, las patillas tapan la pantalla)
			# la bala sube del tambor y se ve (de verdad solo en tu PC)
			var base := Node3D.new()
			base.add_to_group("ruleta_tmp")
			mesa.add_child(base)
			var tambor := _revolver.global_transform * (Vector3(0, 0.02, -0.005) * ESCALA_REVOLVER)
			base.global_position = tambor
			base.scale = Vector3.ONE * 0.01
			Sonidos.tocar_en("palanca", tambor, -2.0)
			await _esperar(0.05)
			var bala_node := _modelo_bala(null, base)
			var de_verdad = null
			if id == yo() and _bala_vista >= 0:
				de_verdad = _bala_vista == 1
				bala_node.queue_free()
				bala_node = _modelo_bala(de_verdad, base)
			var tw: Tween = base.create_tween().set_parallel()
			tw.tween_property(base, "global_position", tambor + Vector3(0, 0.11, 0), 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(base, "scale", Vector3.ONE * 2.0, 0.5)
			tw.tween_property(base, "rotation:y", TAU * 2.0, 2.0)
			await _esperar(0.6)
			if de_verdad != null:
				Sonidos.tocar("pasar", -4.0)
				_aviso_ruleta("Solo vos la ves: la próxima es " + ("DE VERDAD" if de_verdad else "de fogueo"), 2.4)
				_chispas(base.global_position, Color(1, 0.15, 0.1) if de_verdad else Color(0.7, 0.8, 1.0), 18, Vector3.UP, 0.8)
			_bala_vista = -1
			await _esperar(1.5)
			var tw2: Tween = base.create_tween().set_parallel()
			tw2.tween_property(base, "global_position", tambor, 0.4)
			tw2.tween_property(base, "scale", Vector3.ONE * 0.01, 0.4)
			tw2.chain().tween_callback(base.queue_free)
			Sonidos.tocar_en("recarga", tambor, -6.0)
			_soltar(id, nodo)
		"sifon":
			await _ir(nodo, frente, 0.35).finished
			var obj := _revolver.global_position + Vector3(0, 0.12, 0) - b * Vector3(0.12, 0, 0)
			await _ir(nodo, obj, 0.4).finished
			var tambor := _revolver.global_transform * (Vector3(0, 0.02, -0.005) * ESCALA_REVOLVER)
			Sonidos.tocar_en("chorro", tambor, 0.0)
			for k in 4:
				_chispas(nodo.global_position + Vector3(0, 0.05 * ESCALA_ITEM, 0), Color(0.9, 0.97, 1.0), 26, (tambor - nodo.global_position).normalized(), 2.2)
				await _esperar(0.12)
			# sale la bala volando y cae en la mesa (todos la ven)
			var base := Node3D.new()
			base.add_to_group("ruleta_tmp")
			mesa.add_child(base)
			base.global_position = tambor
			base.scale = Vector3.ONE * 1.8
			_modelo_bala(extra.get("bala", false), base)
			Sonidos.tocar_en("recarga", tambor, -2.0)
			var cae := tambor.lerp(p.posicion_anotador(), 0.45)
			cae.y = mesa_y + 0.002
			var tw: Tween = base.create_tween().set_parallel()
			tw.tween_method(func(t: float):
				base.global_position = tambor.lerp(cae, t) + Vector3(0, sin(t * PI) * 0.25, 0), 0.0, 1.0, 0.8)
			tw.tween_property(base, "rotation:x", TAU * 2.0 + PI / 2, 0.8)
			tw.chain().tween_callback(func(): Sonidos.tocar_en("clic_seco", cae, -6.0))
			tw.chain().tween_interval(4.0)
			tw.chain().tween_property(base, "scale", Vector3.ONE * 0.01, 0.3)
			tw.chain().tween_callback(base.queue_free)
			await _esperar(0.9)
			await _ir(nodo, frente, 0.35).finished
			_soltar(id, nodo)
		"esposas":
			var obj: int = extra.get("obj", 0)
			var q = mesa.personaje_de(obj)
			await _ir(nodo, frente, 0.3).finished
			_en_mano.erase(id)
			if q == null:
				_soltar(id, nodo)
				return
			var destino: Vector3 = q.posicion_munecas()
			var desde := nodo.global_position
			var tw: Tween = nodo.create_tween().set_parallel()
			tw.tween_method(func(t: float):
				nodo.global_position = desde.lerp(destino, t) + Vector3(0, sin(t * PI) * 0.3, 0), 0.0, 1.0, 0.7)
			tw.tween_property(nodo, "rotation:y", nodo.rotation.y + TAU * 2.0, 0.7)
			await tw.finished
			nodo.global_basis = _basis_de(obj) * ESCALA_ITEM
			Sonidos.tocar_en("esposas", destino, 2.0)
			q.set_expresion("angry", 2.0)
			_esposas_nodos[obj] = nodo
		"llamada":
			await _ir(nodo, frente, 0.3).finished
			Sonidos.tocar_en("ring", nodo.global_position, -2.0)
			var tubo: Node3D = nodo.find_child("Tubo", true, false)
			await _esperar(0.9)
			if tubo:
				var g := tubo.global_transform
				tubo.get_parent().remove_child(tubo)
				mesa.add_child(tubo)
				tubo.global_transform = g
				_en_mano[id] = tubo
				var oreja: Vector3 = p.posicion_oreja()
				var tw: Tween = tubo.create_tween().set_parallel()
				tw.tween_property(tubo, "global_position", oreja, 0.45).set_trans(Tween.TRANS_SINE)
				tw.tween_method(func(a: float): tubo.global_basis = b * Basis(Vector3.FORWARD, a) * ESCALA_ITEM, 0.0, -1.4, 0.45)
				await _esperar(2.2)
				_soltar(id, tubo)
			_en_mano.erase(id)
			_soltar(id, nodo)
		"moneda":
			await _ir(nodo, frente, 0.3).finished
			_en_mano.erase(id)
			var arriba := nodo.global_position + Vector3(0, 0.4, 0)
			Sonidos.tocar_en("moneda", nodo.global_position, 0.0)
			var tw: Tween = nodo.create_tween().set_parallel()
			tw.tween_property(nodo, "global_position", arriba, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(nodo, "rotation:x", TAU * 4.0, 0.9)
			tw.chain().tween_property(nodo, "global_position", _revolver.global_position + Vector3(0, 0.05, 0), 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			await tw.finished
			Sonidos.tocar_en("palanca", _revolver.global_position, -2.0)
			if is_instance_valid(_tambor):
				var giro: Tween = _tambor.create_tween()
				giro.tween_method(func(a: float): _tambor.rotation = Vector3(PI / 2, a, 0), 0.0, TAU * 3.0, 0.7).set_ease(Tween.EASE_OUT)
			_soltar(id, nodo)
		"mano_larga":
			var vict: int = extra.get("victima", 0)
			await _ir(nodo, frente, 0.25).finished
			_en_mano.erase(id)
			if vict == 0 or not is_instance_valid(robado_nodo):
				var tw: Tween = nodo.create_tween()
				tw.tween_property(nodo, "rotation:z", 0.6, 0.15)
				tw.tween_property(nodo, "rotation:z", -0.6, 0.15)
				tw.tween_property(nodo, "rotation:z", 0.0, 0.15)
				await tw.finished
				_soltar(id, nodo)
				return
			var donde := robado_nodo.global_position + Vector3(0, 0.03, 0)
			await _ir(nodo, donde, 0.5).finished
			Sonidos.tocar_en("vaso", donde, -4.0)
			var q = mesa.personaje_de(vict)
			if q:
				q.set_expresion("angry", 2.0)
			var vuelta := frente
			var tw: Tween = nodo.create_tween().set_parallel()
			tw.tween_property(nodo, "global_position", vuelta + Vector3(0, 0.03, 0), 0.6).set_trans(Tween.TRANS_SINE)
			tw.tween_property(robado_nodo, "global_position", vuelta, 0.6).set_trans(Tween.TRANS_SINE)
			await tw.finished
			_soltar(id, nodo)
			# Queda guardado en mi fila: cuando llega la lista nueva del host, se reacomoda en su lugar.
			if is_instance_valid(robado_nodo):
				var mios: Array = items.get(id, [])
				if mios.size() > int(extra.get("antes", 0)):
					robado_nodo.queue_free()   # ya llegó la lista nueva del host y armó su propio modelo
				else:
					if not multiplayer.is_server():
						mios.append(robado_nodo.get_meta("clave"))   # lo mismo que va a mandar el host
						items[id] = mios
					robado_nodo.remove_meta("fuera")
					robado_nodo.global_basis = _basis_de(id).scaled(Vector3.ONE * ESCALA_ITEM)
					var fila: Array = _slots.get(id, [])
					fila.append(robado_nodo)
					_slots[id] = fila
					if not multiplayer.is_server():
						_refrescar_slots()
						_actualizar_hud()
		_:
			_soltar(id, nodo)
