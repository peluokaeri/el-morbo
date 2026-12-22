extends Minijuego
## Ruleta rusa (al estilo Buckshot Roulette, con nuestras cosas).
##
## - Hasta 8 jugadores, VIDAS vidas cada uno (a la vista de todos, arriba de la cabeza).
## - Al cargar se muestra cuántas balas son de verdad y cuántas de fogueo; entran mezcladas.
## - En tu turno: E mirando a alguien = le disparás. F = te disparás a vos.
##   Si te disparás a vos y era de fogueo, seguís jugando; en cualquier otro caso pasa el turno.
## - Con cada carga se reparten ITEMS_POR_CARGA ítems a cada uno (máximo MAX_ITEMS). Se usan con 1-6.
## - Tiro de verdad: si le quedan vidas, cae sobre la mesa, se cura y se levanta mareado.
##   Si era la última, le explota la cabeza en el acto (con medio segundo de cámara lenta).
## - Gana el último vivo.

const VIDAS := 3
const ITEMS_POR_CARGA := 2
const MAX_ITEMS := 6
const TIEMPO_TURNO := 60.0          ## si se te acaba, te disparás a vos
const MOSTRAR_BALAS_SEG := 4.5
const BALAS_MIN := 2
const BALAS_MAX := 6
const DEMORA_FINAL := 7.0
const ANGULO_APUNTAR := 0.2
const CAMARA_LENTA := 0.25          ## velocidad del juego en la cámara lenta del tiro final
const CAMARA_LENTA_SEG := 0.5       ## segundos reales
const ESCALA_REVOLVER := 1.6   ## tiene que coincidir con personaje.gd ESCALA_REVOLVER_MANO

const ITEMS := {
	"anteojos": {"nombre": "Anteojos del abuelo", "icono": "👓", "ayuda": "Ves si la próxima bala es de verdad"},
	"sifon": {"nombre": "Sifón", "icono": "💦", "ayuda": "Sacás la próxima bala (todos la ven)"},
	"fernet": {"nombre": "Fernet", "icono": "🥃", "ayuda": "Recuperás una vida"},
	"esposas": {"nombre": "Esposas", "icono": "🔗", "ayuda": "El que mirás (o el que sigue) pierde su turno"},
	"facon": {"nombre": "Facón", "icono": "🔪", "ayuda": "El próximo tiro saca dos vidas"},
	"llamada": {"nombre": "Llamada anónima", "icono": "📞", "ayuda": "Te dicen qué es una bala de más adelante"},
	"moneda": {"nombre": "Moneda trucha", "icono": "🪙", "ayuda": "Da vuelta la próxima bala"},
	"mano_larga": {"nombre": "Mano larga", "icono": "✋", "ayuda": "Le robás un ítem al que mirás y lo usás"},
	"empanada": {"nombre": "Empanada dudosa", "icono": "🥟", "ayuda": "50%: +2 vidas · 50%: perdés una"},
}

var fase := ""                      ## "cargando", "turno", "disparo", "fin"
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
var _vidas_lbl: Dictionary = {}     ## id -> Label3D (corazones arriba de la cabeza)
var _items_lbl: Dictionary = {}     ## id -> Label3D (íconos en la mesa)
var _hud: Label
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
	_armar_revolver()
	_armar_hud()
	for id in orden:
		_crear_marcadores(id)
	_actualizar_marcadores()
	Sonidos.tocar("mi_turno")


func _al_iniciar_servidor() -> void:
	turno_idx = randi() % orden.size() - 1   # pasar_turno suma uno
	_recargar()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if mesa == null:
		return
	mesa.set_turno_grande("")
	for p in mesa.personajes.values():
		p.arma_modo = ""
		p.set_anotador_visible(true)
	for l in _vidas_lbl.values() + _items_lbl.values():
		if is_instance_valid(l):
			l.queue_free()
	if is_instance_valid(_revolver):
		_revolver.queue_free()
	if is_instance_valid(_balas_mesa):
		_balas_mesa.queue_free()


func puede_jugar(id: int) -> bool:
	return vivos.has(id)


func bloquea_eventos() -> bool:
	return finalizado or fase == "disparo" or fase == "cargando"


# --- Host: carga, turnos y tiros ----------------------------------------------------------

func _recargar() -> void:
	var n := randi_range(BALAS_MIN, BALAS_MAX)
	var buenas := randi_range(1, n - 1)
	_cargador.clear()
	for i in n:
		_cargador.append(i < buenas)
	_cargador.shuffle()
	for id in vivos:
		var lista: Array = items[id]
		for i in ITEMS_POR_CARGA:
			if lista.size() < MAX_ITEMS:
				lista.append(ITEMS.keys()[randi() % ITEMS.size()])
	_cargado.rpc(n, buenas, items)
	await get_tree().create_timer(MOSTRAR_BALAS_SEG).timeout
	if finalizado:
		return
	_siguiente_turno(false)


## Pasa al que sigue (o repite el mismo si se tiró a sí mismo con una de fogueo).
func _siguiente_turno(repite: bool) -> void:
	if finalizado:
		return
	if repite and vivos.has(jugador_de_turno()):
		_set_fase.rpc("turno", vidas, vivos)
		_set_turno.rpc(turno_idx)
		return
	var n := orden.size()
	for paso in range(1, n + 1):
		var idx := (turno_idx + paso) % n
		var id: int = orden[idx]
		if not vivos.has(id):
			continue
		if esposados.has(id):
			esposados.erase(id)
			_esposas_sueltas.rpc(id)
			continue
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
	if id != jugador_de_turno() or not vivos.has(blanco):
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
	_disparo.rpc(tirador, blanco, bala, dano, vidas[blanco])
	await get_tree().create_timer(2.6).timeout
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
	if _cargador.is_empty():
		await _recargar_y_seguir(repite)
	else:
		_siguiente_turno(repite)


func _recargar_y_seguir(repite: bool) -> void:
	var n := randi_range(BALAS_MIN, BALAS_MAX)
	var buenas := randi_range(1, n - 1)
	_cargador.clear()
	for i in n:
		_cargador.append(i < buenas)
	_cargador.shuffle()
	for id in vivos:
		var lista: Array = items[id]
		for i in ITEMS_POR_CARGA:
			if lista.size() < MAX_ITEMS:
				lista.append(ITEMS.keys()[randi() % ITEMS.size()])
	_cargado.rpc(n, buenas, items)
	await get_tree().create_timer(MOSTRAR_BALAS_SEG).timeout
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
	Juego.volver_al_lobby()


func _al_salir(id: int) -> void:
	vivos.erase(id)
	if vivos.size() <= 1 and not finalizado:
		_terminar()


# --- Host: ítems ------------------------------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func _srv_item(indice: int, mirando: int) -> void:
	if not multiplayer.is_server() or fase != "turno" or finalizado:
		return
	var id := quien_llama()
	if id != jugador_de_turno():
		return
	var lista: Array = items[id]
	if indice < 0 or indice >= lista.size():
		return
	var item: String = lista[indice]
	lista.remove_at(indice)
	_usar_item(id, item, mirando)


func _usar_item(id: int, item: String, mirando: int, robado_a: int = 0) -> void:
	var nombre := Red.nombre_de(id)
	var publico := "%s usó %s %s" % [nombre, ITEMS[item].icono, ITEMS[item].nombre]
	if robado_a != 0:
		publico = "%s le robó %s %s a %s y lo usó" % [nombre, ITEMS[item].icono, ITEMS[item].nombre, Red.nombre_de(robado_a)]
	var detalle := ""
	var secreto := ""
	match item:
		"anteojos":
			if not _cargador.is_empty():
				secreto = "La próxima bala es " + ("DE VERDAD" if _cargador[0] else "de fogueo")
		"sifon":
			if not _cargador.is_empty():
				var b: bool = _cargador.pop_front()
				detalle = "Salió una bala " + ("DE VERDAD" if b else "de fogueo")
		"fernet":
			vidas[id] = mini(int(vidas[id]) + 1, VIDAS)
			detalle = "Recuperó una vida"
		"esposas":
			var obj := mirando if vivos.has(mirando) and mirando != id else _proximo_vivo(id)
			if obj != 0:
				esposados[obj] = true
				detalle = "%s pierde su próximo turno" % Red.nombre_de(obj)
		"facon":
			_facon = true
			detalle = "El próximo tiro saca dos vidas"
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
			var vict := mirando if vivos.has(mirando) and mirando != id and not (items[mirando] as Array).is_empty() else 0
			if vict == 0:
				detalle = "...pero no le robó nada a nadie (mirá a alguien con ítems)"
			else:
				var suyos: Array = items[vict]
				var i := randi() % suyos.size()
				var robado: String = suyos[i]
				suyos.remove_at(i)
				_item_usado.rpc(id, item, publico, "", vidas, items)
				_usar_item(id, robado, mirando, vict)
				return
		"empanada":
			if randf() < 0.5:
				vidas[id] = mini(int(vidas[id]) + 2, VIDAS)
				detalle = "¡Estaba buenísima! +2 vidas"
			else:
				vidas[id] = maxi(int(vidas[id]) - 1, 0)
				detalle = "Estaba en mal estado... pierde una vida"
				if vidas[id] <= 0:
					vivos.erase(id)
					_muertes.append(id)
					_item_usado.rpc(id, item, publico, detalle, vidas, items)
					_muere_empanada.rpc(id)
					fase = "disparo"
					await get_tree().create_timer(3.5).timeout
					if vivos.size() <= 1:
						_terminar()
					else:
						_siguiente_turno(false)
					return
	_item_usado.rpc(id, item, publico, detalle, vidas, items)
	if secreto != "":
		if id == yo():
			_secreto(secreto)
		else:
			_secreto.rpc_id(id, secreto)
	if item == "sifon" and _cargador.is_empty():
		fase = "cargando"
		await get_tree().create_timer(1.5).timeout
		await _recargar_y_seguir(true)


func _proximo_vivo(id: int) -> int:
	var i := orden.find(id)
	for paso in range(1, orden.size()):
		var otro: int = orden[(i + paso) % orden.size()]
		if vivos.has(otro):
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


@rpc("authority", "call_local", "reliable")
func _disparo(tirador: int, blanco: int, bala: bool, dano: int, vidas_blanco: int) -> void:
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
	# Martillo y silencio
	await get_tree().create_timer(0.9).timeout
	Sonidos.tocar_en("martillo", _boca_del_cano(), 0.0)
	Micro.atenuar_voces(-16.0, 1.0)
	await get_tree().create_timer(0.7).timeout
	if not is_instance_valid(p):
		return
	vidas[blanco] = vidas_blanco
	if not bala:
		Sonidos.tocar_en("clic_seco", _boca_del_cano(), 2.0)
		p.set_expresion("eyes_wide", 1.0)
		if q and q != p:
			q.set_expresion("smile", 1.5)
		_actualizar_marcadores()
		await get_tree().create_timer(0.9).timeout
		if is_instance_valid(p) and fase == "disparo":
			p.arma_modo = "baja"
		return
	# ¡PUM!
	var muere := vidas_blanco <= 0
	var boca := _boca_del_cano()
	Sonidos.tocar("disparo", 3.0)
	_flash(boca)
	_humo(boca, p.arma_transform.basis * Vector3(0, 0, -1))
	p.retroceso()
	var mi_cerca := blanco == yo() or tirador == yo()
	mesa.sacudir_camara(1.0 if mi_cerca else 0.6)
	Sonidos.tocar("pitido", -4.0 if mi_cerca else -14.0)
	if q:
		var cabeza: Vector3 = q.posicion_ojos()
		var dir: Vector3 = (cabeza - boca).normalized()
		if muere:
			Engine.time_scale = CAMARA_LENTA
			get_tree().create_timer(CAMARA_LENTA_SEG, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)
			q.reventar_ya()
			if blanco == yo():
				Micro.morir_tras(0.0)
				mesa._actualizar_controles()
				get_tree().create_timer(3.5).timeout.connect(func():
					if is_instance_valid(mesa) and Micro.muerto:
						mesa.set_espectador(true))
			mesa.cartel_final("%s quedó afuera" % Red.nombre_de(blanco), "", 2.6)
		else:
			q.recibir_tiro()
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
func _item_usado(id: int, item: String, publico: String, detalle: String, vidas_: Dictionary, items_: Dictionary) -> void:
	vidas = vidas_
	items = items_
	mesa.cartel_final(publico, detalle, 2.4)
	Sonidos.tocar("boton", -4.0)
	var p = mesa.personaje_de(id)
	if p:
		match item:
			"fernet":
				p.set_expresion("smile", 2.0)
			"empanada":
				p.set_expresion("frown" if detalle.contains("mal") else "smile", 2.0)
	_actualizar_marcadores()
	_actualizar_hud()


@rpc("authority", "call_local", "reliable")
func _secreto(texto: String) -> void:
	mesa.cartel_final("🤫 Solo para vos", texto, 3.2)
	Sonidos.tocar("pasar", -4.0)


@rpc("authority", "call_local", "reliable")
func _esposas_sueltas(id: int) -> void:
	mesa.cartel_final("%s está esposado" % Red.nombre_de(id), "Pierde el turno", 1.8)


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
	if fase != "turno" or not es_mi_turno() or finalizado:
		return
	var k: int = event.keycode
	if k == KEY_E and _mirando_a != 0:
		_srv_disparar.rpc_id(1, _mirando_a)
		get_viewport().set_input_as_handled()
	elif k == KEY_F:
		_srv_disparar.rpc_id(1, yo())
		get_viewport().set_input_as_handled()
	elif k >= KEY_1 and k <= KEY_6:
		var i: int = k - KEY_1
		if i < (items.get(yo(), []) as Array).size():
			_srv_item.rpc_id(1, i, _a_quien_miro())
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	super(delta)
	if mesa == null:
		return
	_mover_revolver(delta)
	if fase == "turno":
		var mirando := _a_quien_miro() if es_mi_turno() else 0
		if mirando != _mirando_a:
			_mirando_a = mirando
			_actualizar_banner()
		var seg := ceili(restante)
		if seg != _seg_mostrado:
			_seg_mostrado = seg
			_actualizar_banner()
	# Corazones arriba de la cabeza (siguen al personaje)
	for id in _vidas_lbl:
		var p = mesa.personaje_de(id)
		var l: Label3D = _vidas_lbl[id]
		if p and is_instance_valid(l):
			l.global_position = p.posicion_ojos() + Vector3(0, 0.42, 0)


func _actualizar_banner() -> void:
	if fase != "turno":
		return
	var id := jugador_de_turno()
	var reloj := "%d:%02d" % [int(restante) / 60, int(restante) % 60]
	if id == yo():
		var sub := "E mirando a alguien: le disparás  ·  F: te disparás a vos  ·  1-6: ítems"
		if _mirando_a != 0:
			sub = "E: dispararle a %s  ·  F: a vos  ·  1-6: ítems" % Red.nombre_de(_mirando_a)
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
	Geo.caja(g, Vector3(0.022, 0.032, 0.07), Vector3(0, 0, 0), metal)                      # armazón
	Geo.cilindro(g, 0.02, 0.02, 0.036, Vector3(0, 0.002, -0.005), metal, Vector3(PI / 2, 0, 0), 6)   # tambor
	Geo.cilindro(g, 0.0075, 0.0075, 0.11, Vector3(0, 0.01, -0.085), metal, Vector3(PI / 2, 0, 0), 10) # caño
	Geo.caja(g, Vector3(0.006, 0.01, 0.006), Vector3(0, 0.02, -0.135), metal)               # mira
	Geo.caja(g, Vector3(0.008, 0.014, 0.012), Vector3(0, 0.022, 0.034), metal)              # martillo
	var culata := Geo.caja(g, Vector3(0.024, 0.075, 0.032), Vector3(0, -0.045, 0.045), madera)
	culata.rotation.x = 0.35
	Geo.toroide(g, 0.012, 0.016, Vector3(0, -0.022, 0.01), metal, Vector3(0, 0, PI / 2))      # guardamonte
	_fogonazo = OmniLight3D.new()
	_fogonazo.light_color = Color(1.0, 0.75, 0.35)
	_fogonazo.omni_range = 4.0
	_fogonazo.light_energy = 0.0
	mesa.add_child(_fogonazo)
	_revolver.position = Vector3(0, Bodegon.ALTO_MESA + 0.035, 0)
	_revolver.rotation = Vector3(0, 0, PI / 2)


func _mover_revolver(delta: float) -> void:
	if not is_instance_valid(_revolver):
		return
	var p = mesa.personaje_de(jugador_de_turno()) if fase in ["turno", "disparo"] else null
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
		return _revolver.global_transform * (Vector3(0, 0.01, -0.15) * ESCALA_REVOLVER)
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
	var tw := bola.create_tween()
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
	var gris := Geo.mat(Color(0.55, 0.6, 0.7), 0.5, 0.1)
	var laton := Geo.mat(Color(0.8, 0.62, 0.25), 0.3, 0.9)
	var n := buenas + fogueo
	for i in n:
		var b := Node3D.new()
		_balas_mesa.add_child(b)
		b.position = Vector3((float(i) - (n - 1) / 2.0) * 0.09, Bodegon.ALTO_MESA + 0.02, 0.25)
		Geo.cilindro(b, 0.016, 0.016, 0.05, Vector3(0, 0.025, 0), roja if i < buenas else gris)
		Geo.cilindro(b, 0.018, 0.018, 0.012, Vector3(0, 0.006, 0), laton)
		b.scale = Vector3.ONE * 0.01
		var tw := b.create_tween()
		tw.tween_interval(i * 0.12)
		tw.tween_property(b, "scale", Vector3.ONE * 1.4, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(MOSTRAR_BALAS_SEG - 1.2 - i * 0.12)
		tw.tween_property(b, "scale", Vector3.ONE * 0.01, 0.2)
	# Que la fila mire a todos: gira de a poco
	var tr := _balas_mesa.create_tween().set_loops(0)
	tr.tween_property(_balas_mesa, "rotation:y", TAU, 6.0).from(0.0)
	var balas := _balas_mesa
	get_tree().create_timer(MOSTRAR_BALAS_SEG).timeout.connect(func():
		if is_instance_valid(balas):
			balas.queue_free())


func _crear_marcadores(id: int) -> void:
	var fuente: Font = preload("res://scripts/eventos.gd").fuente_con_emoji()
	var v := Label3D.new()
	v.font = fuente
	v.font_size = 64
	v.pixel_size = 0.0012
	v.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	v.modulate = Color(0.95, 0.1, 0.12)
	v.outline_size = 10
	v.outline_modulate = Color(0.1, 0, 0)
	v.no_depth_test = false
	mesa.add_child(v)
	_vidas_lbl[id] = v
	var p = mesa.personaje_de(id)
	var it := Label3D.new()
	it.font = fuente
	it.font_size = 56
	it.pixel_size = 0.0011
	it.modulate = Color(0.15, 0.08, 0.05)
	it.outline_size = 0
	it.double_sided = true
	mesa.add_child(it)
	if p:
		it.global_transform = Transform3D(p.global_basis * Basis(Vector3.RIGHT, -PI / 2), p.posicion_anotador() + Vector3(0, 0.01, 0))
	_items_lbl[id] = it


func _actualizar_marcadores() -> void:
	for id in _vidas_lbl:
		var n := int(vidas.get(id, 0))
		var l: Label3D = _vidas_lbl[id]
		if not is_instance_valid(l):
			continue
		l.visible = vivos.has(id)
		var t := ""
		for i in VIDAS:
			t += "♥" if i < n else "♡"
		l.text = t
	for id in _items_lbl:
		var l: Label3D = _items_lbl[id]
		if not is_instance_valid(l):
			continue
		var t := ""
		for it in items.get(id, []):
			t += ITEMS[it].icono + " "
		l.text = t.strip_edges()
		l.visible = vivos.has(id)


func _armar_hud() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 4
	add_child(_capa)
	_hud = Label.new()
	_hud.add_theme_font_override("font", preload("res://scripts/eventos.gd").fuente_con_emoji())
	_hud.add_theme_font_size_override("font_size", 18)
	_hud.add_theme_color_override("font_color", Color(1, 0.93, 0.78))
	_hud.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_hud.add_theme_constant_override("outline_size", 6)
	_hud.anchor_top = 1.0
	_hud.anchor_bottom = 1.0
	_hud.offset_left = 16
	_hud.offset_top = -230
	_hud.offset_right = 620
	_hud.offset_bottom = -14
	_hud.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_capa.add_child(_hud)


func _actualizar_hud() -> void:
	if _hud == null:
		return
	var mios: Array = items.get(yo(), [])
	if not vivos.has(yo()):
		_hud.text = ""
		return
	var t := "Tus ítems%s:\n" % (" (1-6 en tu turno)" if not mios.is_empty() else "")
	if mios.is_empty():
		t += "  (ninguno)"
	for i in mios.size():
		var it: Dictionary = ITEMS[mios[i]]
		t += "  %d  %s %s: %s\n" % [i + 1, it.icono, it.nombre, it.ayuda]
	_hud.text = t.strip_edges()
