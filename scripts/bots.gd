extends Node
## Bots para probar solo (función de desarrollador: solo existen corriendo desde el editor de Godot).
## Los maneja el host: miran al que tiene el turno y juegan lo básico de cada minijuego para que la
## partida llegue al final. No hablan ni usan ítems. Ver Red.agregar_bot().

const ENVIO_SEG := 0.1           ## cada cuánto se manda a dónde miran
const PIENSA := Vector2(2.5, 5.0)  ## segundos que tardan en jugar cuando les toca

var _t := 0.0
var _envio := 0.0
var _situacion: Dictionary = {}  ## id -> qué le tocaba hacer la última vez que miré
var _actua_en: Dictionary = {}   ## id -> cuándo juega
var _mirada: Dictionary = {}     ## id -> Vector2(yaw, pitch) actual
var _objetivo: Dictionary = {}   ## id -> a quién mira
var _cambia_mirada: Dictionary = {}


func _process(delta: float) -> void:
	if not Red.soy_host():
		return
	var lista: Array = Red.bots()
	if lista.is_empty():
		return
	_t += delta
	var mesa = Juego.mesa
	if mesa == null:
		return
	var mj = mesa.minijuego if Juego.en_minijuego else null
	for id in lista:
		if mj != null and is_instance_valid(mj) and not mj.finalizado and mj.esperando_a == 0:
			_jugar(mj, id)
		_mover_mirada(mesa, mj, id, delta)
	_envio -= delta
	if _envio <= 0.0:
		_envio = ENVIO_SEG
		for id in lista:
			var m: Vector2 = _mirada.get(id, Vector2.ZERO)
			Red.enviar_estado_bot(id, m.x, m.y)


# --- Jugar -------------------------------------------------------------------------

func _tipo(mj) -> String:
	var ruta: String = mj.get_script().resource_path
	return ruta.get_file().get_basename()


## Qué le toca hacer al bot ahora ("" = nada). Si cambia, espera un rato y lo hace.
func _que_toca(mj, id: int) -> String:
	var turno: bool = mj.jugador_de_turno() == id
	match _tipo(mj):
		"numero_cabeza", "quien_soy":
			if not mj._puede_adivinar(id):
				return ""
			if mj._limite_id == id:
				return "limite"
			if turno and mj._limite_id == 0:
				return "turno%d" % mj.turno_idx
		"impostor":
			if mj.fase == "palabras" and turno and mj.vivos.has(id):
				return "palabra%d" % mj.turno_idx
			if mj.fase == "votar" and mj.vivos.has(id) and not mj.votos.has(id):
				return "votar"
		"ruleta":
			if mj.fase == "turno" and turno and mj.vivos.has(id):
				return "tiro%d" % mj.turno_idx
			if mj.fase == "cambio" and mj._ofertas.has(id):
				return "cambio%d" % mj._ofertas[id].size()
	return ""


func _jugar(mj, id: int) -> void:
	var s := _que_toca(mj, id)
	if s == "":
		_situacion.erase(id)
		return
	if _situacion.get(id, "") != s:
		_situacion[id] = s
		var espera := randf_range(PIENSA.x, PIENSA.y)
		if s == "votar":
			espera = randf_range(3.0, 12.0)
		elif s.begins_with("cambio"):
			espera = randf_range(1.0, 2.5)
		_actua_en[id] = _t + espera
		return
	if _t < float(_actua_en.get(id, INF)):
		return
	_actua_en[id] = INF
	_situacion.erase(id)   # si la jugada no cambió nada, lo vuelve a intentar al rato
	match _tipo(mj):
		"numero_cabeza":
			if s == "limite" or randf() < 0.45:
				var valor: int = mj._numeros[id] if randf() < 0.2 else randi_range(mj.minimo, mj.maximo)
				_adivinar(mj, id, valor)
			else:
				mj.como_bot(id, mj._srv_boton)
		"quien_soy":
			if s == "limite" or randf() < 0.45:
				var texto: String = mj._nombres[id]
				if randf() >= 0.2:
					var lista: Array = Famosos.cargar()
					texto = String(lista.pick_random()["nombre"]) if not lista.is_empty() else "Messi"
				_adivinar(mj, id, texto)
			else:
				mj.como_bot(id, mj._srv_boton)
		"impostor":
			if s == "votar":
				var otros: Array = mj.vivos.filter(func(o): return o != id)
				if not otros.is_empty():
					var a: int = otros.pick_random()
					_objetivo[id] = a
					mj.como_bot(id, mj._srv_votar.bind(a))
			elif mj.usa_boton:
				mj.como_bot(id, mj._srv_boton)
			else:
				mj.como_bot(id, mj._srv_listo)
		"ruleta":
			if s.begins_with("cambio"):
				mj.como_bot(id, mj._srv_cambio.bind(randi_range(-1, mj.MAX_ITEMS - 1), mj._ofertas[id].size()))
				return
			var otros: Array = mj.vivos.filter(func(o): return o != id and not Red.caido(o))
			var blanco: int = id if otros.is_empty() or randf() < 0.35 else otros.pick_random()
			_objetivo[id] = blanco
			mj.como_bot(id, mj._srv_disparar.bind(blanco))


## Agarra el papelito, "escribe" un rato y adivina.
func _adivinar(mj, id: int, valor) -> void:
	mj.como_bot(id, mj._srv_agarrar)
	await get_tree().create_timer(randf_range(1.5, 2.5)).timeout
	if is_instance_valid(mj) and not mj.finalizado:
		mj.como_bot(id, mj._srv_adivinar.bind(valor))


# --- Mirar -------------------------------------------------------------------------

func _mover_mirada(mesa, mj, id: int, delta: float) -> void:
	var p = mesa.personaje_de(id)
	if p == null or not ("_ojos_local" in p):
		return
	_cambia_mirada[id] = float(_cambia_mirada.get(id, 0.0)) - delta
	var turno: int = mj.jugador_de_turno() if mj != null and is_instance_valid(mj) else 0
	if float(_cambia_mirada[id]) <= 0.0:
		_cambia_mirada[id] = randf_range(1.5, 4.0)
		var otros: Array = Red.jugadores.keys().filter(func(o): return o != id)
		if turno != 0 and turno != id and randf() < 0.75:
			_objetivo[id] = turno
		elif not otros.is_empty():
			_objetivo[id] = otros.pick_random()
	var meta := Vector2(0.0, -0.25)
	var otro = mesa.personaje_de(int(_objetivo.get(id, 0)))
	if otro != null and otro != p and "_ojos_local" in otro:
		var ojo: Vector3 = p.global_transform * p._ojos_local
		var destino: Vector3 = otro.global_transform * otro._ojos_local
		var local: Vector3 = p.global_transform.affine_inverse().basis * (destino - ojo)
		if local.length() > 0.01:
			local = local.normalized()
			meta = Vector2(atan2(-local.x, -local.z), asin(clampf(local.y, -1.0, 1.0)))
	var actual: Vector2 = _mirada.get(id, meta)
	_mirada[id] = actual.lerp(meta, clampf(delta * 3.0, 0.0, 1.0))
