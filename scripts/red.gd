extends Node
## Red: conexión host/cliente. El host es la autoridad de todo: decide números, turnos y puntajes.
## Dos formas de entrar:
##  - Sala con código (Epic Online Services, plugin EOSG): login anónimo por Device ID, el host crea
##    una sala MESA-1234 y los demás la buscan por el código. Conecta P2P (o por relay de Epic).
##  - Por IP (ENet), para Tailscale/ZeroTier o la misma PC.

signal conectado                      ## Entré a la mesa (como host o cliente aceptado).
signal desconectado(motivo: String)   ## Salí de la partida (motivo vacío = salí yo).
signal error_conexion(motivo: String) ## No pude entrar.
signal jugadores_cambiaron
signal progreso(texto: String)          ## Mensajes mientras conecta con Epic.
signal version_distinta(version_host: String, url: String)  ## La sala tiene otra versión del juego.

const PUERTO := 7777
const MAX_JUGADORES := 8
const VERSION := "0.10.44"  ## Todos tienen que tener la misma versión del juego.
const BUCKET := "elmorbo"
const PREFIJO_CODIGO := "MESA-"   ## antes MORBO- (el bucket de Epic sigue siendo "elmorbo")
## Credenciales de Epic: este archivo NO va al repo (está en .gitignore). Se exporta junto al juego.
const ARCHIVO_CRED := "res://eos_credenciales.cfg"

enum Modo { NADA, IP, EPIC }
var modo := Modo.NADA
var codigo_sala := ""
var _entrada_pedida := false
var _conectando := false

## id -> {"nombre": String, "asiento": int, "personaje": String}
## El id es el número de red con el que se sentó y no cambia más, aunque se le corte y vuelva a entrar
## con otro número de red: ese queda en "par" (ver par() y remitente()). "caido": true = se le cortó y
## se le guarda el lugar en la partida.
var jugadores: Dictionary = {}
## Los que entraron con la partida empezada: miran y juegan en la próxima. id -> {nombre, personaje}.
var mirones: Dictionary = {}
const ESPERA_CAIDO_SEG := 180.0  ## lo que se le guarda el lugar en la partida al que se le cortó
const SIN_SENAL_SEG := 2.0       ## sin noticias de alguien durante esto = se le cortó (la red tarda más en darse cuenta)
var _caido_t: Dictionary = {}    ## Solo host. id -> segundos desde que se le cortó
var _senal: Dictionary = {}      ## Solo host. número de red -> cuándo llegó lo último
var _logico: Dictionary = {}     ## número de red -> id, de los que volvieron a entrar
var _mi_id := 0                  ## mi id si volví a una partida en curso (0 = mi número de red)
var _adentro := false            ## ya me dieron la bienvenida (la mesa ya está armada)
var _ausentes: Dictionary = {}  ## Solo host. nombre en minúscula -> {asiento, personaje, puntos}: se cayeron.
var mi_nombre := ""


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	HMultiplayer.joined.connect(_on_connected_to_server)
	HMultiplayer.ended.connect(_on_eos_terminado)
	add_child(preload("res://scripts/bots.gd").new())


# --- API pública -----------------------------------------------------------

func hostear(nombre: String) -> void:
	cerrar()
	mi_nombre = nombre
	var peer := ENetMultiplayerPeer.new()
	# Lugar de sobra: el que se cayó puede volver antes de que la red suelte su conexión vieja.
	# El tope de la mesa lo pone _recibir.
	var err := peer.create_server(PUERTO, MAX_JUGADORES + 3)
	if err != OK:
		error_conexion.emit("No pude abrir el puerto %d. ¿Ya hay otra partida abierta en esta PC?" % PUERTO)
		return
	multiplayer.multiplayer_peer = peer
	modo = Modo.IP
	_empezar_como_host()


func _empezar_como_host() -> void:
	jugadores = {1: {"nombre": mi_nombre, "asiento": 0, "personaje": _personaje_preferido(0)}}
	conectado.emit()
	jugadores_cambiaron.emit()


func unirse(ip: String, nombre: String) -> void:
	cerrar()
	mi_nombre = nombre
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip.strip_edges(), PUERTO)
	if err != OK:
		error_conexion.emit("No pude crear la conexión. ¿La IP está bien escrita?")
		return
	multiplayer.multiplayer_peer = peer
	modo = Modo.IP


# --- Salas con código (Epic) ----------------------------------------------------

## ¿Están las credenciales de Epic? Sin ellas solo se puede jugar por IP.
func epic_configurado() -> bool:
	return _credenciales() != null


## Link para bajar la última versión (Proyecto > Configuración > morbo/descarga_url).
func url_descarga() -> String:
	return String(ProjectSettings.get_setting("morbo/descarga_url", ""))


func crear_sala(nombre: String) -> void:
	if _conectando:
		return
	cerrar()
	mi_nombre = nombre
	_conectando = true
	if not await _preparar_epic(nombre):
		_conectando = false
		return
	codigo_sala = _codigo_nuevo()
	progreso.emit("Creando la sala...")
	HMultiplayer.transport = HMultiplayer.Transport.EOS
	var ok: bool = await HMultiplayer.host_async({
		"max_players": MAX_JUGADORES,
		"bucket_id": BUCKET,
		"attributes": {"codigo": codigo_sala, "version": VERSION, "descarga": url_descarga()},
	})
	_conectando = false
	if not ok:
		codigo_sala = ""
		error_conexion.emit("No se pudo crear la sala (%s)." % EOS.result_str(HMultiplayer.last_result))
		return
	modo = Modo.EPIC
	_empezar_como_host()


func unirse_codigo(texto: String, nombre: String) -> void:
	if _conectando:
		return
	var codigo := normalizar_codigo(texto)
	if codigo == "":
		error_conexion.emit("El código tiene que ser tipo MESA-1234.")
		return
	cerrar()
	mi_nombre = nombre
	_conectando = true
	if not await _preparar_epic(nombre):
		_conectando = false
		return
	progreso.emit("Buscando la sala %s..." % codigo)
	var salas: Array = []
	for intento in 3:  # una sala recién creada tarda unos segundos en aparecer en las búsquedas
		salas = await HLobbies.search_by_attribute_async({"codigo": codigo})
		if not salas.is_empty() or not _conectando:
			break
		await get_tree().create_timer(2.5).timeout
	if not _conectando:
		return
	if salas.is_empty():
		_conectando = false
		error_conexion.emit("No encontré la sala %s. Revisá el código, o esperá unos segundos si recién la crearon." % codigo)
		return
	var sala = salas[0]
	var v := String(sala.get_attribute_value("version", ""))
	if v != VERSION:
		_conectando = false
		_avisar_version(v, String(sala.get_attribute_value("descarga", "")))
		return
	progreso.emit("Entrando a la sala %s..." % codigo)
	HMultiplayer.transport = HMultiplayer.Transport.EOS
	modo = Modo.EPIC
	codigo_sala = codigo
	var ok: bool = await HMultiplayer.join_async(sala)
	_conectando = false
	if not ok and modo == Modo.EPIC:
		modo = Modo.NADA
		codigo_sala = ""
		error_conexion.emit("No pude entrar a la sala (%s)." % EOS.result_str(HMultiplayer.last_result))


## "4821", "mesa 4821", "MESA-4821" (o el viejo "MORBO-4821") -> "MESA-4821". Vacío si no sirve.
static func normalizar_codigo(texto: String) -> String:
	var digitos := ""
	for c in texto:
		if c >= "0" and c <= "9":
			digitos += c
	return PREFIJO_CODIGO + digitos if digitos.length() == 4 else ""


func _codigo_nuevo() -> String:
	return PREFIJO_CODIGO + "%04d" % randi_range(0, 9999)


func _preparar_epic(nombre: String) -> bool:
	if not HPlatform.is_ready():
		var creds = _credenciales()
		if creds == null:
			error_conexion.emit("Falta configurar Epic en esta copia del juego (eos_credenciales.cfg). Mientras tanto se puede jugar por IP.")
			return false
		progreso.emit("Conectando con Epic...")
		if not await HPlatform.setup_eos_async(creds):
			error_conexion.emit("No pude iniciar Epic Online Services (%s)." % EOS.result_str(HPlatform.last_result))
			return false
	if not HAuth.is_logged_in():
		progreso.emit("Iniciando sesión (anónima)...")
		if not await HAuth.login_anonymous_async(nombre):
			error_conexion.emit("No pude iniciar sesión en Epic (%s). ¿Hay internet?" % EOS.result_str(HAuth.last_result))
			return false
	HMultiplayer.display_name = nombre
	# Siempre por los servidores de Epic (relay): así nadie ve la IP de los demás.
	# Cuesta un poco más de demora, pero para un grupo de amigos en stream vale la pena.
	if not HP2P.set_relay_control(EOS.P2P.RelayControl.ForceRelays):
		push_warning("No pude forzar el relay de Epic: %s" % EOS.result_str(HP2P.last_result))
	return true


func _credenciales():
	var c := HCredentials.new()
	var cfg := ConfigFile.new()
	if cfg.load(ARCHIVO_CRED) == OK:
		for k in ["product_id", "sandbox_id", "deployment_id", "client_id", "client_secret"]:
			c.set(k, String(cfg.get_value("epic", k, "")).strip_edges())
	else:
		c = HCredentials.from_project_settings()
	c.product_name = "La cuenta, por favor"
	c.product_version = VERSION
	if c.product_id == "" or c.sandbox_id == "" or c.deployment_id == "" or c.client_id == "" or c.client_secret == "":
		return null
	return c


func _avisar_version(version_host: String, url: String) -> void:
	if url == "":
		url = url_descarga()
	if version_host.naturalnocasecmp_to(VERSION) > 0:
		error_conexion.emit("Hay una versión nueva del juego (%s, vos tenés %s). Cerrá el juego, abrí el launcher y tocá Actualizar." % [version_host, VERSION])
	else:
		error_conexion.emit("El host tiene una versión vieja (%s, vos tenés %s). Que actualice el juego." % [version_host, VERSION])
	version_distinta.emit(version_host, url)  # después del error, así el menú muestra el botón de descarga


func _on_eos_terminado(motivo) -> void:
	if modo != Modo.EPIC or motivo == HMultiplayer.EndReason.LEFT or not en_partida():
		return
	cerrar()
	desconectado.emit("Se cortó la conexión con la sala. Si sigue abierta, entrá de nuevo con el mismo nombre y seguís jugando.")


## Salir de la partida por voluntad propia.
func salir() -> void:
	cerrar()
	desconectado.emit("")


func cerrar() -> void:
	_conectando = false
	_entrada_pedida = false
	if modo == Modo.EPIC or HMultiplayer.is_active():
		HMultiplayer.leave_async()
	else:
		var peer := multiplayer.multiplayer_peer
		if peer != null and not (peer is OfflineMultiplayerPeer):
			peer.close()
	modo = Modo.NADA
	codigo_sala = ""
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	jugadores = {}
	mirones = {}
	_ausentes = {}
	_caido_t = {}
	_senal = {}
	_logico = {}
	_mi_id = 0
	_adentro = false
	Juego.reiniciar()


func en_partida() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer)


func soy_host() -> bool:
	return en_partida() and multiplayer.is_server()


func mi_id() -> int:
	return _mi_id if _mi_id != 0 else multiplayer.get_unique_id()


## Número de red de un jugador, para usar en rpc_id(). (El id no sirve: el que volvió tiene otro.)
func par(id: int) -> int:
	return int(jugadores.get(id, {}).get("par", id))


## Quién mandó la RPC que se está ejecutando (su id de jugador; 0 = yo mismo).
## Usar siempre esto en vez de multiplayer.get_remote_sender_id().
func remitente() -> int:
	return _id_de(multiplayer.get_remote_sender_id())


func _id_de(num: int) -> int:
	if _logico.has(num):
		return _logico[num]
	if jugadores.has(num) and par(num) != num:
		return -1   # la conexión vieja de alguien que ya volvió con otra
	return num


## Se le cortó en plena partida y se le está guardando el lugar.
func caido(id: int) -> bool:
	return bool(jugadores.get(id, {}).get("caido", false))


## Está en la partida y conectado (los bots, siempre).
func presente(id: int) -> bool:
	return jugadores.has(id) and not caido(id)


## Se le puede mandar una RPC a su PC (no soy yo, no es un bot y está conectado).
func alcanzable(id: int) -> bool:
	return id != mi_id() and not es_bot(id) and (presente(id) or mirones.has(id))


func _poner_jugadores(lista: Dictionary, miran: Dictionary) -> void:
	jugadores = lista
	mirones = miran
	_indexar()
	jugadores_cambiaron.emit()


func _indexar() -> void:
	_logico = {}
	for id in jugadores:
		if jugadores[id].has("par"):
			_logico[int(jugadores[id]["par"])] = id


## Solo host: manda la lista a todos (y se entera él mismo).
func _avisar_jugadores() -> void:
	_indexar()
	_sync_jugadores.rpc(jugadores, mirones)
	jugadores_cambiaron.emit()


func personaje_de(id: int) -> String:
	if jugadores.has(id):
		return jugadores[id].get("personaje", Catalogo.ORDEN[0])
	return Catalogo.ORDEN[0]


## Cambiar mi personaje (se puede entre rondas). Se guarda como preferido.
func elegir_personaje(clave: String) -> void:
	if not Catalogo.existe(clave):
		return
	var cfg := ConfigFile.new()
	cfg.load("user://config.cfg")
	cfg.set_value("menu", "personaje", clave)
	cfg.save("user://config.cfg")
	if en_partida():
		_pedir_personaje.rpc_id(1, clave)


func _personaje_preferido(asiento: int) -> String:
	var cfg := ConfigFile.new()
	cfg.load("user://config.cfg")
	var c: String = cfg.get_value("menu", "personaje", "")
	if Catalogo.existe(c):
		return c
	return Catalogo.por_defecto(maxi(asiento, 0)) if asiento >= 0 else ""


@rpc("any_peer", "call_local", "reliable")
func _pedir_personaje(clave: String) -> void:
	if not multiplayer.is_server() or not Catalogo.existe(clave) or not Juego.en_lobby:  # solo en el lobby
		return
	var id := remitente()
	if id == 0:
		id = 1
	if not jugadores.has(id):
		return
	jugadores[id]["personaje"] = clave
	_avisar_jugadores()


## Voz: paquetes de audio comprimido (canal 1, para no trabar los mensajes del juego).
func enviar_voz(bytes: PackedByteArray) -> void:
	if en_partida() and jugadores.size() > 1:
		_voz.rpc(bytes)


@rpc("any_peer", "call_remote", "unreliable", 1)
func _voz(bytes: PackedByteArray) -> void:
	Micro.recibir_voz(remitente(), bytes)


## Voz de los muertos y de los que miran de afuera: cada PC la hace sonar solo si el suyo también
## está muerto o mirando (Micro.muerto). Los vivos la tiran: así nadie sopla desde el más allá.
func enviar_voz_muertos(bytes: PackedByteArray) -> void:
	if en_partida() and jugadores.size() + mirones.size() > 1:
		_voz_muertos.rpc(bytes)


@rpc("any_peer", "call_remote", "unreliable", 1)
func _voz_muertos(bytes: PackedByteArray) -> void:
	Micro.recibir_voz_muerto(remitente(), bytes)


## Susurro: la voz va a un solo jugador (el de al lado).
func enviar_susurro(a: int, bytes: PackedByteArray) -> void:
	if en_partida() and jugadores.has(a) and alcanzable(a):
		_susurro.rpc_id(par(a), bytes)


@rpc("any_peer", "call_remote", "unreliable", 1)
func _susurro(bytes: PackedByteArray) -> void:
	Micro.recibir_susurro(remitente(), bytes)


## Avisa a todos que empezaste (a = id) o dejaste (a = 0) de susurrar: se ve el 🤫.
func avisar_susurro(a: int) -> void:
	if en_partida():
		_estado_susurro.rpc(a)


@rpc("any_peer", "call_local", "reliable")
func _estado_susurro(a: int) -> void:
	var id := remitente()
	if id == 0:
		id = mi_id()
	Micro.set_susurro(id, a)


# --- Bots (para probar solo) ---------------------------------------------------
## Jugadores de mentira que maneja el host: ocupan una silla y juegan lo básico.
## Sus ids están por encima del máximo que puede tener alguien de verdad: Godot (ENet y Epic) da
## ids al azar entre 2 y 2147483647. Antes era 2000000000 y a veces a un amigo le tocaba un id más
## alto: el host lo tomaba por bot, jugaba por él (disparaba solo en la ruleta) y le pisaba la
## mirada 10 veces por segundo (la cámara y el personaje temblaban). Partida de 2026-12-28.
const BOT_BASE := 3000000000


## Solo para pelu, que prueba desde el editor de Godot: en el juego exportado (el .exe
## de los amigos) no existen, ni con un atajo.
func bots_permitidos() -> bool:
	return OS.has_feature("editor")


func es_bot(id: int) -> bool:
	return id >= BOT_BASE and bots_permitidos()


func bots() -> Array:
	var r: Array = []
	for id in jugadores:
		if es_bot(id):
			r.append(id)
	return r


## Solo host, en el lobby: sienta un bot en la próxima silla libre.
func agregar_bot() -> void:
	if not bots_permitidos() or not soy_host() or not Juego.en_lobby:
		return
	var asiento := _asiento_libre()
	if asiento < 0:
		return
	var n := 1
	while jugadores.has(BOT_BASE + n):
		n += 1
	var usados: Array = []
	for d in jugadores.values():
		usados.append(d["personaje"])
	var libres: Array = Catalogo.ORDEN.filter(func(c): return not usados.has(c))
	var pj: String = libres.pick_random() if not libres.is_empty() else Catalogo.por_defecto(asiento)
	var id := BOT_BASE + n
	jugadores[id] = {"nombre": "Bot %d" % n, "asiento": asiento, "personaje": pj, "bot": true}
	_avisar_jugadores()


## Solo host, en el lobby: saca el último bot que entró.
func sacar_bot() -> void:
	if not soy_host() or not Juego.en_lobby:
		return
	var lista := bots()
	if lista.is_empty():
		return
	lista.sort()
	var id: int = lista[-1]
	jugadores.erase(id)
	Juego.jugador_salio(id)
	_avisar_jugadores()


## Solo host: hacia dónde mira un bot (a todos, como el estado de un jugador de verdad).
func enviar_estado_bot(id: int, yaw: float, pitch: float) -> void:
	if soy_host():
		_estado_bot.rpc(id, yaw, pitch)


@rpc("authority", "call_local", "unreliable")
func _estado_bot(id: int, yaw: float, pitch: float) -> void:
	if id < BOT_BASE:
		return   # nunca pisar la mirada de alguien de verdad
	var mesa = Juego.mesa
	if mesa != null:
		mesa.recibir_estado(id, yaw, pitch, 0.0)


func nombre_de(id: int) -> String:
	if jugadores.has(id):
		return jugadores[id]["nombre"]
	if mirones.has(id):
		return mirones[id]["nombre"]
	return "???"


## Ids ordenados por asiento: este es el orden de turnos (sentido horario).
func ids_por_asiento() -> Array:
	var ids := jugadores.keys()
	ids.sort_custom(func(a, b): return jugadores[a]["asiento"] < jugadores[b]["asiento"])
	return ids


## IPs de esta PC que sirven para que los amigos se conecten (primero Tailscale/ZeroTier).
func mis_ips() -> Array:
	var vpn: Array = []
	var otras: Array = []
	for ip in IP.get_local_addresses():
		if ip.contains(":") or ip.begins_with("127.") or ip.begins_with("169.254."):
			continue
		if ip.begins_with("100.") or ip.begins_with("10.147.") or ip.begins_with("172.2"):
			vpn.append(ip)
		else:
			otras.append(ip)
	return vpn + otras


## Manda a todos hacia dónde miro y cuánto abro la boca (lo llama la Mesa).
## Va por Red (que existe siempre) para no fallar si alguien todavía no cargó la mesa.
func enviar_estado(yaw: float, pitch: float, boca: float) -> void:
	if en_partida() and jugadores.size() + mirones.size() > 1:
		_estado.rpc(yaw, pitch, boca)


@rpc("any_peer", "call_remote", "unreliable")
func _estado(yaw: float, pitch: float, boca: float) -> void:
	if multiplayer.is_server():
		_senal[multiplayer.get_remote_sender_id()] = _ahora()
	var mesa = Juego.mesa
	if mesa != null:
		mesa.recibir_estado(remitente(), yaw, pitch, boca)


# --- Internos ----------------------------------------------------------------

func _on_connected_to_server() -> void:
	if _entrada_pedida or multiplayer.is_server():
		return
	_entrada_pedida = true
	_pedir_entrar.rpc_id(1, mi_nombre, VERSION, _personaje_preferido(-1))


@rpc("any_peer", "call_remote", "reliable")
func _pedir_entrar(nombre: String, version: String, personaje: String) -> void:
	if not multiplayer.is_server():
		return
	var num := multiplayer.get_remote_sender_id()
	if version != VERSION:
		_version_rechazada.rpc_id(num, VERSION, url_descarga())
		return
	_senal[num] = _ahora()
	_recibir(num, nombre.strip_edges().substr(0, 20), personaje)


func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


## Solo host: alguien quiere entrar. Si es el que se cayó (mismo nombre), vuelve a su lugar y sigue
## jugando; si no, se sienta, o mira hasta la próxima si ya empezaron.
func _recibir(num: int, nombre: String, personaje: String, ya_espere := false) -> void:
	var otro := _con_nombre(nombre)
	if otro != 0 and not caido(otro):
		# Hay uno con ese nombre y la red lo da por conectado. ¿Es otra persona, o es él mismo que
		# volvió antes de que se notara el corte? Se sabe por si sigue dando señales.
		if _ahora() - float(_senal.get(par(otro), 0.0)) >= SIN_SENAL_SEG:
			_echar(par(otro))
		elif not ya_espere:
			await get_tree().create_timer(SIN_SENAL_SEG + 0.5).timeout
			if soy_host() and num in multiplayer.get_peers():
				_recibir(num, nombre, personaje, true)
			return
	if otro != 0 and caido(otro):
		_volver(otro, num)
	elif Juego.en_minijuego:
		_mirar(num, nombre, personaje)
	else:
		_admitir(num, nombre, personaje)


## Solo host: id del que se llama así (0 = nadie). Primero los que se cayeron.
func _con_nombre(nombre: String) -> int:
	var r := 0
	for id in jugadores:
		if nombre == "" or id == 1 or es_bot(id) or String(jugadores[id]["nombre"]).to_lower() != nombre.to_lower():
			continue
		if caido(id):
			return id
		r = id
	return r


## Solo host: suelta una conexión que ya no contesta, sin esperar a que la red se dé cuenta.
func _echar(num: int) -> void:
	_on_peer_disconnected(num)
	if num in multiplayer.get_peers():
		(multiplayer as SceneMultiplayer).disconnect_peer(num)


## Solo host: el que se había caído vuelve a la partida en curso, tal como estaba.
func _volver(id: int, num: int) -> void:
	_caido_t.erase(id)
	jugadores[id].erase("caido")
	jugadores[id].erase("par")
	if num != id:
		jugadores[id]["par"] = num
	_indexar()
	_bienvenida.rpc_id(num, jugadores, mirones, id, Juego.en_lobby)
	_avisar_jugadores()
	Juego.sincronizar_a(id)
	Juego.mandar_partida(id)
	Juego.jugador_volvio(id)
	_aviso_mesa.rpc("%s volvió a la partida" % nombre_de(id))


## Solo host: entró con la partida empezada. Mira de afuera y se sienta cuando termina.
func _mirar(num: int, nombre: String, personaje: String) -> void:
	if jugadores.size() + mirones.size() >= MAX_JUGADORES:
		_rechazar.rpc_id(num, "La mesa está llena.")
		return
	mirones[num] = {"nombre": nombre if nombre != "" else "Mirón", "personaje": personaje}
	_bienvenida.rpc_id(num, jugadores, mirones, num, Juego.en_lobby)
	_avisar_jugadores()
	Juego.sincronizar_a(num)
	Juego.mandar_partida(num)
	_aviso_mesa.rpc("%s entró a mirar y juega en la próxima" % nombre_de(num))


## Solo host: lo sienta en la mesa. Si es alguien que se había caído (mismo nombre),
## vuelve a su silla, con su personaje y sus puntos.
func _admitir(id: int, nombre: String, personaje: String) -> void:
	var vuelve: Dictionary = _ausentes.get(nombre.to_lower(), {}) if nombre != "" else {}
	var asiento := -1
	if not vuelve.is_empty() and _asiento_libre_es(int(vuelve["asiento"])):
		asiento = int(vuelve["asiento"])
	else:
		asiento = _asiento_libre()
	if asiento < 0:
		_rechazar.rpc_id(id, "La mesa está llena.")
		return
	if nombre == "":
		nombre = "Jugador %d" % (asiento + 1)
	if not vuelve.is_empty():
		personaje = String(vuelve["personaje"])
		Juego.puntajes[id] = int(vuelve["puntos"])
		_ausentes.erase(nombre.to_lower())
	if not Catalogo.existe(personaje):
		personaje = Catalogo.por_defecto(asiento)
	jugadores[id] = {"nombre": nombre, "asiento": asiento, "personaje": personaje}
	_bienvenida.rpc_id(id, jugadores, mirones, id, Juego.en_lobby)
	_avisar_jugadores()
	Juego.sincronizar_a(id)
	if not vuelve.is_empty():
		Juego.puntajes_cambiaron.emit()
		Juego.mandar_puntajes()
	_aviso_mesa.rpc(("%s volvió a la mesa" if not vuelve.is_empty() else "%s se sentó a la mesa") % nombre)


## Solo host: cuando termina una ronda se sientan los que miraban. A los que no volvieron se los
## saca de la mesa (la silla y los puntos se les guardan por si vuelven).
func admitir_espera() -> void:
	if not soy_host() or Juego.en_minijuego:
		return
	for id in jugadores.keys():
		if caido(id):
			sacar_caido(id)
	var lista := mirones.duplicate()
	mirones.clear()
	for num in lista:
		if num in multiplayer.get_peers():
			_admitir(num, String(lista[num]["nombre"]), String(lista[num]["personaje"]))


func _process(delta: float) -> void:
	for id in _caido_t.keys():
		_caido_t[id] += delta
		if _caido_t[id] >= ESPERA_CAIDO_SEG:
			sacar_caido(id)


## Solo host: no se lo espera más, la partida sigue sin él. Si vuelve, mira hasta la próxima.
func sacar_caido(id: int) -> void:
	if not soy_host() or not caido(id):
		return
	_caido_t.erase(id)
	_sacar(id)


func _sacar(id: int) -> void:
	var d: Dictionary = jugadores[id]
	_ausentes[String(d["nombre"]).to_lower()] = {
		"asiento": d["asiento"], "personaje": d["personaje"], "puntos": Juego.puntajes.get(id, 0)}
	jugadores.erase(id)
	_avisar_jugadores()
	Juego.jugador_salio(id)


@rpc("authority", "call_local", "reliable")
func _aviso_mesa(texto: String) -> void:
	if Juego.mesa and Juego.mesa.has_method("aviso_temporal"):
		Juego.mesa.aviso_temporal(texto)


@rpc("authority", "call_remote", "reliable")
func _bienvenida(lista: Dictionary, miran: Dictionary, soy: int, lobby: bool) -> void:
	_mi_id = soy
	if not _adentro:
		_adentro = true
		jugadores = lista
		mirones = miran
		_indexar()
		Juego.en_lobby = lobby
		conectado.emit()
	_poner_jugadores(lista, miran)


@rpc("authority", "call_remote", "reliable")
func _sync_jugadores(lista: Dictionary, miran: Dictionary) -> void:
	if _adentro:   # si todavía no me dejaron entrar, no es para mí
		_poner_jugadores(lista, miran)


@rpc("authority", "call_remote", "reliable")
func _rechazar(motivo: String) -> void:
	_fallar.call_deferred(motivo)


@rpc("authority", "call_remote", "reliable")
func _version_rechazada(version_host: String, url: String) -> void:
	(func():
		cerrar()
		_avisar_version(version_host, url)).call_deferred()


func _fallar(motivo: String) -> void:
	cerrar()
	error_conexion.emit(motivo)


func _on_peer_disconnected(num: int) -> void:
	_senal.erase(num)
	var id := _id_de(num)
	if id == -1:
		return   # la conexión vieja de alguien que ya volvió
	Micro.olvidar(id)
	Micro.set_susurro(id, 0)
	if Micro.susurro_a == id:
		Micro.susurro_a = 0
	if not multiplayer.is_server():
		return
	if mirones.has(id):
		mirones.erase(id)
		_avisar_jugadores()
		return
	if not jugadores.has(id) or caido(id):
		return
	if Juego.guarda_lugar(id):
		jugadores[id]["caido"] = true
		_caido_t[id] = 0.0
		_aviso_mesa.rpc("%s se desconectó. Si entra de nuevo con el mismo nombre, sigue jugando" % nombre_de(id))
		_avisar_jugadores()
		Juego.jugador_cayo(id)
		return
	_aviso_mesa.rpc("%s se desconectó. Si entra de nuevo con el mismo nombre, vuelve a su silla" % nombre_de(id))
	_sacar(id)


func _on_connection_failed() -> void:
	if modo == Modo.EPIC:
		_fallar("No pude conectar con el host de la sala.")
	else:
		_fallar("No pude conectar con el host. Revisá la IP y que estén los dos en Tailscale/ZeroTier.")


func _on_server_disconnected() -> void:
	if not en_partida():
		return
	cerrar()
	desconectado.emit("Se cortó la conexión con el host. Si la sala sigue abierta, entrá de nuevo con el mismo nombre y seguís jugando.")


func _asiento_libre_es(asiento: int) -> bool:
	for d in jugadores.values():
		if int(d["asiento"]) == asiento:
			return false
	return asiento >= 0 and asiento < MAX_JUGADORES


func _asiento_libre() -> int:
	var usados: Array = []
	for d in jugadores.values():
		usados.append(d["asiento"])
	var reservados: Array = []  # sillas de los que se cayeron: se las guardamos mientras haya otras
	for d in _ausentes.values():
		reservados.append(int(d["asiento"]))
	for i in MAX_JUGADORES:
		if not usados.has(i) and not reservados.has(i):
			return i
	for i in MAX_JUGADORES:
		if not usados.has(i):
			return i
	return -1
