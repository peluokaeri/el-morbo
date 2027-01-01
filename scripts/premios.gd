extends Node
## Premio del ganador: el bartender le lleva una cerveza y un platito de maníes a la mesa.
##
## - El host decide el orden (cola) y avisa a todos; cada PC anima al bartender con el mismo
##   recorrido y los mismos tiempos, así todos lo ven igual.
## - Cerveza: mirarla + E = un sorbo (SORBOS por vaso). Al terminarla quedás en pedo un rato y,
##   no hay otra hasta que vuelvas a ganar.
## - Maníes: infinitos, pero de a MANIES_CARGA; tirás con clic izquierdo mirando a alguien y
##   después hay que esperar RECARGA_MANI_SEG a que se recarguen.
## Todo se borra al terminar la partida (lobby o ronda nueva).

const SORBOS := 3
const PEDO_CERVEZA_SEG := 12.0      ## en pedo al terminar el vaso
const MANIES_CARGA := 10
const PAUSA_MANI_SEG := 0.35        ## entre maní y maní
const RECARGA_MANI_SEG := 15.0      ## cuando te quedás sin maníes
const VUELO_MANI_SEG := 0.45

var mesa: Node3D
var sorpresas: Sorpresas            ## lo que le toca al azar además de la cerveza y los maníes

# --- Host ---
var _cola: Array = []               ## [{id, tipo}] tipo: "premio" o "recarga"
var _ocupado := false
var _servidos: Dictionary = {}      ## id -> true (ya tiene su premio)
var _tomando: Dictionary = {}       ## id -> true mientras toma
var _sorbos: Dictionary = {}        ## id -> sorbos que le quedan
var _balas: Dictionary = {}         ## id -> maníes que le quedan
var _prox_mani: Dictionary = {}     ## id -> tiempo (s) desde el que puede tirar
var _sin_premio: Dictionary = {}    ## todos: id -> true si la policía le sacó el premio
var _sorpresa_de: Dictionary = {}   ## id -> la sorpresa que le está llevando
var _gen := 0                       ## cambia al limpiar: invalida timers viejos

# --- Local ---
var _mis_manies := 0
var _mi_recarga := 0.0              ## > 0 mientras se recargan
var _mi_pausa := 0.0
var _lbl: Label


func _ready() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 5
	add_child(capa)
	_lbl = Tema.suelto("", 26)
	_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl.anchor_left = 1.0
	_lbl.anchor_right = 1.0
	_lbl.anchor_top = 1.0
	_lbl.anchor_bottom = 1.0
	_lbl.offset_left = -700
	_lbl.offset_right = -48
	_lbl.offset_top = -210
	_lbl.offset_bottom = -110
	_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_lbl.visible = false
	var lienzo := Lienzo.new()
	capa.add_child(lienzo)
	lienzo.add_child(_lbl)


func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


func _bartender() -> Node:
	return get_tree().get_first_node_in_group("bartender")


# --- Host: cola del bartender ------------------------------------------------

## Lo llaman los minijuegos (en el host) cuando alguien gana.
func gano(id: int) -> void:
	if not multiplayer.is_server() or _servidos.has(id):
		return
	var mj = mesa.minijuego if mesa else null
	if mj and mj.multados.has(id):
		return   # fue en cana: se queda sin premio
	_servidos[id] = true
	# Los ganadores nuevos van antes que las recargas.
	var i := 0
	while i < _cola.size() and _cola[i].tipo == "premio":
		i += 1
	_cola.insert(i, {"id": id, "tipo": "premio", "sorpresa": sorpresas.sortear(id)})
	_despachar()


## Desarrollo (panel F10): que gane esa sorpresa, aunque ya lo hayan servido.
func probar(id: int, sorpresa: String) -> void:
	_servidos.erase(id)
	sorpresas.forzar = sorpresa
	gano(id)


func _despachar() -> void:
	if _ocupado or _cola.is_empty():
		return
	var job: Dictionary = _cola.pop_front()
	var p = mesa.personaje_de(job.id)
	if p == null or p.explotado:
		_despachar()
		return
	_ocupado = true
	# La coima no se anuncia: para los demás, le trajo la cerveza y los maníes y nada más.
	var sorpresa: String = job.get("sorpresa", "")
	_sorpresa_de[job.id] = sorpresa
	_servir.rpc(job.id, job.tipo, "" if sorpresa == "coima" else sorpresa)


@rpc("authority", "call_local", "reliable")
func _servir(id: int, tipo: String, sorpresa: String) -> void:
	var b = _bartender()
	var p = mesa.personaje_de(id)
	if b == null or p == null:
		if multiplayer.is_server():
			_entrega_terminada()
		return
	var gen := _gen
	var vigente := func() -> bool:
		var q = mesa.personaje_de(id)
		return gen == _gen and q != null and not q.explotado and not _sin_premio.has(id)
	b.entregar(p.global_basis.z, tipo == "premio", vigente, func(cual: String, pos: Vector3):
		mesa.personaje_de(id).recibir(cual, pos)
	, func(cual: String, pos: Vector3):
		var q = mesa.personaje_de(id)
		if cual == "vaso":
			q.poner_cerveza(SORBOS)
		elif cual == "sorpresa":
			sorpresas.poner(id, sorpresa)
			if multiplayer.is_server():
				sorpresas.entregada(id)
		else:
			q.poner_manies(true)
			if id == Red.mi_id():
				_mis_manies = MANIES_CARGA
				_mi_recarga = 0.0
		q.llevar_a_la_mesa(cual, pos)
		if id == Red.mi_id():
			_aviso_local()
	, sorpresa)
	if multiplayer.is_server():
		_sorbos[id] = SORBOS
		_balas[id] = MANIES_CARGA
		b.entrega_terminada.connect(_entrega_terminada, CONNECT_ONE_SHOT)


## El bartender está yendo a entregarle algo a alguien (no cuenta cuando ya vuelve).
func trayendo() -> bool:
	var b = _bartender()
	return _ocupado and b != null and b.trayendo()


func _entrega_terminada() -> void:
	_ocupado = false
	for id in _sorpresa_de:
		if _sorpresa_de[id] == "coima" and not _sin_premio.has(id):
			sorpresas.entregada(id)
	_sorpresa_de.clear()
	_despachar()


# --- Tomar ---------------------------------------------------------------------

func puedo_tomar() -> bool:
	var p = mesa.personaje_de(Red.mi_id())
	return p != null and p.tiene_cerveza() and not p.tomando() and not p.explotado


func mirando_cerveza() -> bool:
	var p = mesa.personaje_de(Red.mi_id())
	if p == null or not p.tiene_cerveza():
		return false
	var cam: Camera3D = mesa.camara()
	var d: Vector3 = (p.posicion_cerveza() - cam.global_position).normalized()
	return d.angle_to(-cam.global_basis.z) < 0.22


func intentar_tomar() -> bool:
	if not puedo_tomar() or not mirando_cerveza():
		return false
	_srv_tomar.rpc_id(1)
	return true


@rpc("any_peer", "call_local", "reliable")
func _srv_tomar() -> void:
	if not multiplayer.is_server():
		return
	var id := Red.remitente()
	if id == 0:
		id = 1
	if _tomando.has(id) or int(_sorbos.get(id, 0)) <= 0:
		return
	_tomando[id] = true
	_sorbos[id] = int(_sorbos[id]) - 1
	var quedan: int = _sorbos[id]
	_tomar.rpc(id, quedan)
	var gen := _gen
	await get_tree().create_timer(2.6).timeout
	if gen != _gen:
		return
	_tomando.erase(id)
	if quedan <= 0:
		_en_pedo.rpc(id, PEDO_CERVEZA_SEG)
		# Ya no te trae otra sola: el bartender lleva algo únicamente cuando ganás el minijuego
		# que se está jugando (pelu, 2026-12-28).


## Host: la policía se lleva la cerveza y los maníes del que cae en cana (y no le traen más).
func confiscar(id: int) -> void:
	if not multiplayer.is_server():
		return
	_servidos[id] = true
	_sorbos.erase(id)
	_balas.erase(id)
	for i in range(_cola.size() - 1, -1, -1):
		if _cola[i].id == id:
			_cola.remove_at(i)
	_confiscado.rpc(id)
	_sorpresa_de.erase(id)
	sorpresas.quitar(id)


@rpc("authority", "call_local", "reliable")
func _confiscado(id: int) -> void:
	_sin_premio[id] = true
	var p = mesa.personaje_de(id)
	if p:
		p.sacar_premio()
	if id == Red.mi_id():
		_mis_manies = 0
		_mi_recarga = 0.0
		_aviso_local()


@rpc("authority", "call_local", "reliable")
func _tomar(id: int, quedan: int) -> void:
	var p = mesa.personaje_de(id)
	if p:
		p.tomar_cerveza(quedan)
	if id == Red.mi_id():
		_aviso_local()


@rpc("authority", "call_local", "reliable")
func _en_pedo(id: int, segundos: float) -> void:
	var p = mesa.personaje_de(id)
	if p:
		p.emborrachar(segundos)


# --- Maníes ----------------------------------------------------------------------

func tengo_manies() -> bool:
	var p = mesa.personaje_de(Red.mi_id())
	return p != null and p.tiene_manies() and not p.explotado


## Clic izquierdo: tira un maní hacia donde mirás (si mirás a alguien, le pega a él).
func intentar_tirar() -> bool:
	if not tengo_manies():
		return false
	if _mi_recarga > 0.0 or _mi_pausa > 0.0 or _mis_manies <= 0:
		return true
	var cam: Camera3D = mesa.camara()
	var objetivo := 0
	var mejor := 0.12
	for id in mesa.personajes:
		if id == Red.mi_id():
			continue
		var q = mesa.personajes[id]
		if q.explotado or not q.visible:
			continue
		var d: Vector3 = (q.posicion_ojos() - cam.global_position).normalized()
		var ang := d.angle_to(-cam.global_basis.z)
		if ang < mejor:
			mejor = ang
			objetivo = id
	var punto: Vector3 = cam.global_position - cam.global_basis.z * 3.0
	_mis_manies -= 1
	_mi_pausa = PAUSA_MANI_SEG
	if _mis_manies <= 0:
		_mi_recarga = RECARGA_MANI_SEG
	_aviso_local()
	_srv_tirar.rpc_id(1, objetivo, punto)
	return true


@rpc("any_peer", "call_local", "reliable")
func _srv_tirar(objetivo: int, punto: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var id := Red.remitente()
	if id == 0:
		id = 1
	var p = mesa.personaje_de(id)
	if p == null or not p.tiene_manies():
		return
	var t := _ahora()
	if t < float(_prox_mani.get(id, 0.0)):
		return
	var balas: int = _balas.get(id, MANIES_CARGA)
	if balas <= 0:
		balas = MANIES_CARGA   # ya pasó la recarga
	balas -= 1
	_balas[id] = balas
	_prox_mani[id] = t + (RECARGA_MANI_SEG - 0.3 if balas <= 0 else PAUSA_MANI_SEG - 0.1)
	_mani.rpc(id, objetivo, punto, balas)


@rpc("authority", "call_local", "reliable")
func _mani(de: int, a: int, punto: Vector3, quedan: int = 1) -> void:
	var p = mesa.personaje_de(de)
	if p == null:
		return
	if quedan <= 0:
		# Se quedó sin maníes: el platito queda vacío hasta que se recargan.
		p.set_manies_llenos(false)
		var gen := _gen
		get_tree().create_timer(RECARGA_MANI_SEG).timeout.connect(func():
			if gen == _gen and is_instance_valid(p):
				p.set_manies_llenos(true))
	var desde: Vector3 = p.posicion_mano_tiro()
	var hasta := punto
	var q = mesa.personaje_de(a) if a != 0 else null
	if q:
		hasta = q.posicion_ojos() + Vector3(0, 0.02, 0)
	else:
		# Sin blanco: cae sobre la mesa (o al piso) en esa dirección.
		var dir := (punto - desde).normalized()
		hasta = desde + Vector3(dir.x, 0, dir.z).normalized() * 1.2
		hasta.y = 0.8
	p.tirar_mani()
	Sonidos.tocar_en("mani_tiro", desde, -6.0)
	var m := Catalogo.objeto_mesa("mani")
	get_tree().current_scene.add_child(m)
	m.global_position = desde
	var alto := 0.25 + desde.distance_to(hasta) * 0.12
	var tw := m.create_tween()
	tw.tween_method(func(k: float):
		if is_instance_valid(m):
			m.global_position = desde.lerp(hasta, k) + Vector3(0, sin(k * PI) * alto, 0)
			m.rotation = Vector3(k * 19.0, k * 13.0, 0)
	, 0.0, 1.0, VUELO_MANI_SEG)
	tw.tween_callback(func():
		var q2 = mesa.personaje_de(a) if a != 0 else null
		if q2 and not q2.explotado:
			q2.rebote(desde)
			Sonidos.tocar_en("mani_pega", hasta, -2.0)
			if a == Red.mi_id():
				mesa.sacudir_camara(0.5)
			m.queue_free()
		else:
			Sonidos.tocar_en("mani_cae", hasta, -10.0)
			# queda un ratito sobre la mesa y desaparece
			get_tree().create_timer(6.0).timeout.connect(func():
				if is_instance_valid(m):
					m.queue_free()))


func _input(event: InputEvent) -> void:
	if mesa == null or mesa.en_lobby() or mesa.espectador or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var p = mesa.personaje_de(Red.mi_id())
	if p == null or p.explotado or p.sostiene_papel():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		if puedo_tomar() and mirando_cerveza():
			intentar_tomar()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if tengo_manies() and intentar_tirar():
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if mesa and not mesa.en_lobby():
		var yo = mesa.personaje_de(Red.mi_id())
		if yo and yo.has_method("resaltar_cerveza"):
			yo.resaltar_cerveza(puedo_tomar() and mirando_cerveza() and not mesa.espectador)
	if _mi_pausa > 0.0:
		_mi_pausa -= delta
	if _mi_recarga > 0.0:
		_mi_recarga -= delta
		if _mi_recarga <= 0.0:
			_mis_manies = MANIES_CARGA
		_aviso_local()


func _aviso_local() -> void:
	var p = mesa.personaje_de(Red.mi_id()) if mesa and not mesa.en_lobby() else null
	var extra := sorpresas.ayuda() if sorpresas else ""
	if p == null or (not p.tiene_manies() and not p.tiene_cerveza() and extra == ""):
		_lbl.visible = false
		return
	var t := ""
	if p.tiene_cerveza():
		t += "Cerveza: mirala y apretá E (%d de %d)" % [p.sorbos_cerveza(), SORBOS]
	if p.tiene_manies():
		if t != "":
			t += "\n"
		if _mi_recarga > 0.0:
			t += "Recargando maníes… %d s" % ceili(_mi_recarga)
		else:
			t += "Maníes: clic izquierdo (%d de %d)" % [_mis_manies, MANIES_CARGA]
	if extra != "":
		t = extra + ("\n" if t != "" else "") + t
	_lbl.text = t
	_lbl.visible = true


## Host: qué premios hay en la mesa, para el que vuelve o entra a mirar.
func estado(para: int) -> Dictionary:
	var servidos := {}
	for id in _sorbos:   # si todavía se lo están llevando, al que entra ya le aparece servido
		servidos[id] = [int(_sorbos[id]), int(_balas.get(id, MANIES_CARGA))]
	return {"servidos": servidos, "sin_premio": _sin_premio, "sorpresas": sorpresas.estado(para)}


func restaurar(e: Dictionary) -> void:
	_sin_premio = e["sin_premio"]
	for id in e["servidos"]:
		var p = mesa.personaje_de(id)
		if p == null or p.explotado:
			continue
		if int(e["servidos"][id][0]) > 0:
			p.poner_cerveza(int(e["servidos"][id][0]))
		p.poner_manies(true)
		if id == Red.mi_id():
			var quedan: int = e["servidos"][id][1]
			_mis_manies = quedan if quedan > 0 else MANIES_CARGA
	sorpresas.restaurar(e["sorpresas"])
	_aviso_local()


## Al terminar la partida se van los premios (y el bartender vuelve a lo suyo).
func limpiar() -> void:
	_gen += 1
	_cola.clear()
	_ocupado = false
	_servidos.clear()
	_sin_premio.clear()
	_tomando.clear()
	_sorbos.clear()
	_balas.clear()
	_sorpresa_de.clear()
	if sorpresas:
		sorpresas.limpiar()
	_prox_mani.clear()
	_mis_manies = 0
	_mi_recarga = 0.0
	if mesa:
		for p in mesa.personajes.values():
			p.sacar_premio()
	var b = _bartender()
	if b:
		b.cancelar_entrega()
	_lbl.visible = false
