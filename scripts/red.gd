extends Node
## Red: conexión host/cliente con ENet (sin servidores ni Steam).
## El host es la autoridad de todo: decide números, turnos y puntajes.
## Para jugar por internet se usa Tailscale o ZeroTier: el host pasa su IP (100.x.x.x).

signal conectado                      ## Entré a la mesa (como host o cliente aceptado).
signal desconectado(motivo: String)   ## Salí de la partida (motivo vacío = salí yo).
signal error_conexion(motivo: String) ## No pude entrar.
signal jugadores_cambiaron

const PUERTO := 7777
const MAX_JUGADORES := 8
const VERSION := "0.8.0"  ## Todos tienen que tener la misma versión del juego.

## peer_id -> {"nombre": String, "asiento": int, "personaje": String}
var jugadores: Dictionary = {}
var mi_nombre := ""


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


# --- API pública -----------------------------------------------------------

func hostear(nombre: String) -> void:
	cerrar()
	mi_nombre = nombre
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PUERTO, MAX_JUGADORES - 1)
	if err != OK:
		error_conexion.emit("No pude abrir el puerto %d. ¿Ya hay otra partida abierta en esta PC?" % PUERTO)
		return
	multiplayer.multiplayer_peer = peer
	jugadores = {1: {"nombre": nombre, "asiento": 0, "personaje": _personaje_preferido(0)}}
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


## Salir de la partida por voluntad propia.
func salir() -> void:
	cerrar()
	desconectado.emit("")


func cerrar() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer != null and not (peer is OfflineMultiplayerPeer):
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	jugadores = {}
	Juego.reiniciar()


func en_partida() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer)


func soy_host() -> bool:
	return en_partida() and multiplayer.is_server()


func mi_id() -> int:
	return multiplayer.get_unique_id()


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
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = 1
	if not jugadores.has(id):
		return
	jugadores[id]["personaje"] = clave
	_sync_jugadores.rpc(jugadores)
	jugadores_cambiaron.emit()


## Voz: paquetes de audio comprimido (canal 1, para no trabar los mensajes del juego).
func enviar_voz(bytes: PackedByteArray) -> void:
	if en_partida() and jugadores.size() > 1:
		_voz.rpc(bytes)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _voz(bytes: PackedByteArray) -> void:
	Micro.recibir_voz(multiplayer.get_remote_sender_id(), bytes)


func nombre_de(id: int) -> String:
	if jugadores.has(id):
		return jugadores[id]["nombre"]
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
	if en_partida() and jugadores.size() > 1:
		_estado.rpc(yaw, pitch, boca)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _estado(yaw: float, pitch: float, boca: float) -> void:
	var mesa = Juego.mesa
	if mesa != null:
		mesa.recibir_estado(multiplayer.get_remote_sender_id(), yaw, pitch, boca)


# --- Internos ----------------------------------------------------------------

func _on_connected_to_server() -> void:
	_pedir_entrar.rpc_id(1, mi_nombre, VERSION, _personaje_preferido(-1))


@rpc("any_peer", "call_remote", "reliable")
func _pedir_entrar(nombre: String, version: String, personaje: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if version != VERSION:
		_rechazar.rpc_id(id, "Versión distinta: el host tiene %s y vos %s." % [VERSION, version])
		return
	if Juego.en_minijuego:
		_rechazar.rpc_id(id, "Hay un minijuego en curso. Probá de nuevo cuando termine.")
		return
	var asiento := _asiento_libre()
	if asiento < 0:
		_rechazar.rpc_id(id, "La mesa está llena.")
		return
	nombre = nombre.strip_edges().substr(0, 20)
	if nombre == "":
		nombre = "Jugador %d" % (asiento + 1)
	if not Catalogo.existe(personaje):
		personaje = Catalogo.por_defecto(asiento)
	jugadores[id] = {"nombre": nombre, "asiento": asiento, "personaje": personaje}
	_bienvenida.rpc_id(id, jugadores)
	_sync_jugadores.rpc(jugadores)
	jugadores_cambiaron.emit()
	Juego.sincronizar_a(id)


@rpc("authority", "call_remote", "reliable")
func _bienvenida(lista: Dictionary) -> void:
	jugadores = lista
	conectado.emit()
	jugadores_cambiaron.emit()


@rpc("authority", "call_remote", "reliable")
func _sync_jugadores(lista: Dictionary) -> void:
	jugadores = lista
	jugadores_cambiaron.emit()


@rpc("authority", "call_remote", "reliable")
func _rechazar(motivo: String) -> void:
	_fallar.call_deferred(motivo)


func _fallar(motivo: String) -> void:
	cerrar()
	error_conexion.emit(motivo)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server() or not jugadores.has(id):
		return
	jugadores.erase(id)
	_sync_jugadores.rpc(jugadores)
	jugadores_cambiaron.emit()
	Juego.jugador_salio(id)


func _on_connection_failed() -> void:
	_fallar("No pude conectar con el host. Revisá la IP y que estén los dos en Tailscale/ZeroTier.")


func _on_server_disconnected() -> void:
	cerrar()
	desconectado.emit("Se cortó la conexión con el host.")


func _asiento_libre() -> int:
	var usados: Array = []
	for d in jugadores.values():
		usados.append(d["asiento"])
	for i in MAX_JUGADORES:
		if not usados.has(i):
			return i
	return -1
