extends Node
## Juego: el sistema compartido por todos los minijuegos.
## Lleva los puntajes acumulados, el número de ronda y arranca/cierra minijuegos.
## Para sumar un minijuego nuevo: crear un script que extienda Minijuego
## en res://minijuegos/ y registrarlo en MINIJUEGOS.

signal puntajes_cambiaron
signal minijuego_empezo(clave: String)
signal minijuego_termino(puntos: Dictionary)
signal fase_cambio            ## Lobby <-> mesa

const MINIJUEGOS := {
	"numero": {
		"nombre": "El número en la frente",
		"script": preload("res://minijuegos/numero_cabeza.gd"),
		"reglas": ["Todos ven el número de tu frente, menos vos.", "En tu turno hacé UNA pregunta (¿es más de 50?) y apretá el botón rojo.", "Para adivinar: mirá tu anotador y apretá E (2 intentos). Si no lo sacás, te explota la cabeza."],
		"minimo": 1,
	},
	"quien": {
		"nombre": "¿Quién soy?",
		"script": preload("res://minijuegos/quien_soy.gd"),
		"reglas": ["Tenés un famoso en la frente: todos lo ven menos vos.", "En tu turno hacé UNA pregunta de sí o no y apretá el botón rojo.", "Para adivinar: mirá tu anotador y apretá E (2 intentos)."],
		"minimo": 1,
	},
	"impostor": {
		"nombre": "El impostor",
		"script": preload("res://minijuegos/impostor.gd"),
		"reglas": ["Todos leen el mismo famoso, menos uno: el IMPOSTOR.", "Cada uno dice UNA palabra en su turno. Después se debate.", "Votá mirando a alguien y apretando E. El más votado explota."],
		"minimo": 3,
	},
	"ruleta": {
		"nombre": "Ruleta rusa",
		"script": preload("res://minijuegos/ruleta.gd"),
		"reglas": ["Al cargar ves cuántas balas son de verdad y cuántas de fogueo.", "En tu turno: E le disparás al que mirás, F a vos (si era de fogueo, seguís).", "Usá tus ítems con E. 3 vidas: gana el último que queda."],
		"minimo": 2,
	},
}

var puntajes: Dictionary = {}  ## peer_id -> int (acumulado de la noche)
var en_minijuego := false
var en_lobby := true           ## Antes de jugar están todos parados en el lobby.
var ronda := 0
var ultimo_minijuego := "numero"
var mesa: Node = null          ## La Mesa se registra sola al aparecer.
var _vistos: Dictionary = {}   ## Solo host: minijuegos que ya se jugaron esta noche (intro más corta)
const INTRO_PRIMERA := 8.0     ## segundos de explicación antes de arrancar (la primera vez)
const INTRO_REPETIDA := 3.5


func reiniciar() -> void:
	puntajes = {}
	_vistos = {}
	ronda = 0
	en_minijuego = false
	en_lobby = true
	if mesa:
		mesa.sacar_minijuego()


## Solo el host. opciones depende de cada minijuego.
func iniciar_minijuego(clave: String, opciones: Dictionary = {}) -> void:
	if not Red.soy_host() or en_minijuego or not MINIJUEGOS.has(clave):
		return
	if Red.jugadores.size() < int(MINIJUEGOS[clave].get("minimo", 1)):
		return
	var datos := {
		"orden": Red.ids_por_asiento(),
		"opciones": opciones,
		"ronda": ronda + 1,
		"intro": INTRO_REPETIDA if _vistos.has(clave) else INTRO_PRIMERA,
	}
	_vistos[clave] = true
	_empezar.rpc(clave, datos)


@rpc("authority", "call_local", "reliable")
func _empezar(clave: String, datos: Dictionary) -> void:
	if mesa == null:
		return
	en_minijuego = true
	ultimo_minijuego = clave
	if en_lobby:
		en_lobby = false
		fase_cambio.emit()
	ronda = datos.get("ronda", ronda + 1)
	var mj: Minijuego = MINIJUEGOS[clave]["script"].new()
	mj.name = "Minijuego"  # mismo nombre en todas las PCs para que funcionen las RPC
	mesa.agregar_minijuego(mj)
	var intro := float(datos.get("intro", 0.0))
	if intro > 0.0 and mesa.has_method("mostrar_intro"):
		mesa.mostrar_intro(ronda, String(MINIJUEGOS[clave]["nombre"]), MINIJUEGOS[clave].get("reglas", []), intro)
	mj.preparar(datos)
	minijuego_empezo.emit(clave)


## Lo llama el minijuego (en el host) cuando termina. puntos: peer_id -> int
func minijuego_terminado(puntos: Dictionary) -> void:
	if not Red.soy_host():
		return
	for id in puntos:
		if Red.jugadores.has(id):
			puntajes[id] = puntajes.get(id, 0) + puntos[id]
	_terminar.rpc(puntajes, puntos)


## El host corta el minijuego sin repartir puntos.
func cancelar_minijuego() -> void:
	if Red.soy_host() and en_minijuego:
		_terminar.rpc(puntajes, {})


@rpc("authority", "call_local", "reliable")
func _terminar(total: Dictionary, puntos: Dictionary) -> void:
	puntajes = total
	en_minijuego = false
	if mesa:
		mesa.sacar_minijuego()
	puntajes_cambiaron.emit()
	minijuego_termino.emit(puntos)
	if Red.soy_host():
		Red.admitir_espera.call_deferred()


## Solo el host: todos se levantan de la mesa y vuelven al lobby (corta la ronda si hay una).
func volver_al_lobby() -> void:
	if Red.soy_host():
		_ir_lobby.rpc()


@rpc("authority", "call_local", "reliable")
func _ir_lobby() -> void:
	if en_minijuego:
		en_minijuego = false
		if mesa:
			mesa.sacar_minijuego()
	en_lobby = true
	fase_cambio.emit()
	if Red.soy_host():
		Red.admitir_espera.call_deferred()


func jugador_salio(id: int) -> void:
	puntajes.erase(id)
	if en_minijuego and mesa and mesa.minijuego:
		mesa.minijuego.jugador_salio(id)


## Solo host: manda los puntajes a todos (por ejemplo, cuando alguien vuelve y recupera los suyos).
func mandar_puntajes() -> void:
	if Red.soy_host():
		_set_puntajes.rpc(puntajes, ronda, en_lobby)


func sincronizar_a(id: int) -> void:
	_set_puntajes.rpc_id(id, puntajes, ronda, en_lobby)


@rpc("authority", "call_remote", "reliable")
func _set_puntajes(total: Dictionary, r: int, lobby: bool) -> void:
	puntajes = total
	ronda = r
	puntajes_cambiaron.emit()
	if lobby != en_lobby:
		en_lobby = lobby
		fase_cambio.emit()
