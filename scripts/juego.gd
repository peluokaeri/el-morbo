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
		"reglas": ["Al cargar ves cuántas balas son de verdad y cuántas de fogueo.", "En tu turno: E le disparás al que mirás, F a vos (si era de fogueo, seguís).", "Usá tus ítems con E (hasta 4 en la mesa). 3 vidas: gana el último que queda."],
		"minimo": 2,
	},
}

var puntajes: Dictionary = {}  ## peer_id -> int (acumulado de la noche)
var en_minijuego := false
var en_lobby := true           ## Antes de jugar están todos parados en el lobby.
var ronda := 0
var ultimo_minijuego := "numero"
var mesa: Node = null          ## La Mesa se registra sola al aparecer.
var llueve := true             ## lo sortea el host al salir del lobby: todos ven el mismo clima
var _vistos: Dictionary = {}   ## Solo host: minijuegos que ya se jugaron esta noche (intro más corta)
# Noche completa: los minijuegos seguidos, con puntaje de la noche y foto grupal al final.
var noche_activa := false
var noche_n := 0               ## qué juego de la noche va (1, 2, ...)
var noche_total := 0
var puntos_noche: Dictionary = {}   ## peer_id -> puntos sumados en esta noche
var _noche_cola: Array = []    ## solo host: los que faltan
var _noche_opciones: Dictionary = {}
const ENTRE_JUEGOS_SEG := 7.0  ## tabla de "así va la noche" entre un juego y otro
const FOTO_SEG := 16.0         ## cuenta regresiva, foto y foto en pantalla
const INTRO_PRIMERA := 8.0     ## segundos de explicación antes de arrancar (la primera vez)
const INTRO_REPETIDA := 3.5


func reiniciar() -> void:
	puntajes = {}
	noche_activa = false
	_noche_cola = []
	puntos_noche = {}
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
	if en_lobby:
		llueve = randf() < 0.65
	var datos := {
		"llueve": llueve,
		"orden": Red.ids_por_asiento(),
		"opciones": opciones,
		"ronda": ronda + 1,
		"intro": INTRO_REPETIDA if _vistos.has(clave) else INTRO_PRIMERA,
	}
	if noche_activa:
		datos["noche"] = "NOCHE COMPLETA  ·  JUEGO %d DE %d" % [noche_n, noche_total]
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
	get_tree().call_group("bodegon", "set_lluvia", bool(datos.get("llueve", true)))
	var mj: Minijuego = MINIJUEGOS[clave]["script"].new()
	mj.name = "Minijuego"  # mismo nombre en todas las PCs para que funcionen las RPC
	mesa.agregar_minijuego(mj)
	var intro := float(datos.get("intro", 0.0))
	if intro > 0.0 and mesa.has_method("mostrar_intro"):
		mesa.mostrar_intro(ronda, String(MINIJUEGOS[clave]["nombre"]), MINIJUEGOS[clave].get("reglas", []), intro, String(datos.get("noche", "")))
	mj.preparar(datos)
	minijuego_empezo.emit(clave)


## Lo llama el minijuego (en el host) cuando termina. puntos: peer_id -> int
func minijuego_terminado(puntos: Dictionary) -> void:
	if not Red.soy_host():
		return
	for id in puntos:
		if Red.jugadores.has(id):
			puntajes[id] = puntajes.get(id, 0) + puntos[id]
			if noche_activa:
				puntos_noche[id] = puntos_noche.get(id, 0) + puntos[id]
	if noche_activa:
		_set_noche.rpc(true, noche_n, noche_total, puntos_noche)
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
## Si había una noche completa en marcha, se corta.
func volver_al_lobby() -> void:
	if Red.soy_host():
		if noche_activa:
			noche_activa = false
			_noche_cola = []
			_set_noche.rpc(false, 0, 0, {})
		_ir_lobby.rpc()


## Solo el host, lo llama cada minijuego cuando termina: si hay noche completa sigue con el
## próximo (o la foto grupal si era el último); si no, vuelven al lobby.
func fin_de_minijuego() -> void:
	if not Red.soy_host():
		return
	if not noche_activa:
		volver_al_lobby()
		return
	# El impostor necesita 3: si se fue gente, se saltea
	while not _noche_cola.is_empty() and Red.jugadores.size() < int(MINIJUEGOS[_noche_cola[0]].get("minimo", 1)):
		_noche_cola.pop_front()
		noche_total -= 1
	if _noche_cola.is_empty():
		_foto_final.rpc(_ranking_noche())
		await get_tree().create_timer(FOTO_SEG).timeout
		if noche_activa:
			noche_activa = false
			_set_noche.rpc(false, 0, 0, {})
			_ir_lobby.rpc()
		return
	_entre_juegos.rpc(_ranking_noche(), noche_n, noche_total)
	await get_tree().create_timer(ENTRE_JUEGOS_SEG).timeout
	if not noche_activa or en_minijuego:
		return
	noche_n += 1
	_set_noche.rpc(true, noche_n, noche_total, puntos_noche)
	iniciar_minijuego(_noche_cola.pop_front(), _noche_opciones)


## La noche completa se sacó (pelu, 2026-12-28: "es medio bodrio jugarla toda"). Lo que queda de
## noche_activa nunca se prende; la foto grupal (_foto_final / mesa.foto_grupal) se guarda para otro lugar.

## [[id, puntos], ...] de mayor a menor.
func _ranking_noche() -> Array:
	var lista: Array = []
	for id in puntos_noche:
		if Red.jugadores.has(id):
			lista.append([id, int(puntos_noche[id])])
	lista.sort_custom(func(a, b): return a[1] > b[1])
	return lista


static func texto_ranking(lista: Array) -> String:
	var lineas := PackedStringArray()
	var puesto := 0
	var anterior := -1
	for i in lista.size():
		if int(lista[i][1]) != anterior:
			puesto = i + 1
			anterior = int(lista[i][1])
		lineas.append("%d.  %s  ·  %d pts" % [puesto, Red.nombre_de(int(lista[i][0])), int(lista[i][1])])
	return "\n".join(lineas)


@rpc("authority", "call_local", "reliable")
func _set_noche(activa: bool, n: int, total: int, puntos: Dictionary) -> void:
	noche_activa = activa
	noche_n = n
	noche_total = total
	puntos_noche = puntos
	puntajes_cambiaron.emit()


@rpc("authority", "call_local", "reliable")
func _entre_juegos(lista: Array, n: int, total: int) -> void:
	if mesa:
		mesa.cartel_final("Así va la noche  ·  %d de %d" % [n, total], texto_ranking(lista) + "\n\nSigue el próximo juego…", ENTRE_JUEGOS_SEG - 1.0)


@rpc("authority", "call_local", "reliable")
func _foto_final(lista: Array) -> void:
	if mesa and mesa.has_method("foto_grupal"):
		mesa.foto_grupal(lista, FOTO_SEG)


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


# --- Cortes, vueltas y mirones --------------------------------------------------------

## Solo host: ¿se le guarda el lugar al que se le cortó? (hay una partida y la está jugando)
func guarda_lugar(id: int) -> bool:
	return en_minijuego and mesa != null and mesa.minijuego != null and mesa.minijuego.orden.has(id)


func jugador_cayo(id: int) -> void:
	if en_minijuego and mesa and mesa.minijuego and not mesa.minijuego.finalizado:
		mesa.minijuego.al_caer(id)


func jugador_volvio(id: int) -> void:
	if en_minijuego and mesa and mesa.minijuego and not mesa.minijuego.finalizado:
		mesa.minijuego.al_volver(id)


## Solo host: le manda la partida en curso, tal como está, al que vuelve o al que entra a mirar.
func mandar_partida(id: int) -> void:
	if not Red.soy_host() or not en_minijuego or mesa == null or mesa.minijuego == null:
		return
	var mj: Minijuego = mesa.minijuego
	var muertos: Array = []
	for pid in mesa.personajes:
		if mesa.personajes[pid].explotado or mesa.personajes[pid].inflando():
			muertos.append(pid)
	var datos := {"llueve": llueve, "orden": mj.orden, "opciones": mj.opciones, "ronda": ronda}
	_entrar_en_curso.rpc_id(Red.par(id), ultimo_minijuego, datos, {
		"muertos": muertos,
		"minijuego": mj.estado_para(id),
		"premios": mesa.premios.estado(id),
		"eventos": mesa.eventos.estado(),
	})


@rpc("authority", "call_remote", "reliable")
func _entrar_en_curso(clave: String, datos: Dictionary, estado: Dictionary) -> void:
	if mesa == null or not MINIJUEGOS.has(clave):
		return
	en_minijuego = true
	ultimo_minijuego = clave
	ronda = int(datos.get("ronda", ronda))
	llueve = bool(datos.get("llueve", true))
	get_tree().call_group("bodegon", "set_lluvia", llueve)
	var mj: Minijuego = MINIJUEGOS[clave]["script"].new()
	mj.name = "Minijuego"
	mesa.agregar_minijuego(mj)
	mj.preparar(datos)
	var muertos: Array = estado["muertos"]
	for id in muertos:
		if mesa.personajes.has(id):
			mesa.personajes[id].quedar_muerto()
	mj.restaurar(estado["minijuego"])
	mesa.premios.restaurar(estado["premios"])
	mesa.eventos.restaurar(estado["eventos"])
	if Red.mirones.has(Red.mi_id()) or muertos.has(Red.mi_id()):
		Micro.morir_tras(0.0)
		mesa.set_espectador(true)
	if Red.mirones.has(Red.mi_id()):
		mesa.aviso_temporal("Ya habían empezado: jugás en la próxima")
	minijuego_empezo.emit(clave)


## Solo host: manda los puntajes a todos (por ejemplo, cuando alguien vuelve y recupera los suyos).
func mandar_puntajes() -> void:
	if Red.soy_host():
		_set_puntajes.rpc(puntajes, ronda, en_lobby)


func sincronizar_a(id: int) -> void:
	_set_puntajes.rpc_id(Red.par(id), puntajes, ronda, en_lobby)


@rpc("authority", "call_remote", "reliable")
func _set_puntajes(total: Dictionary, r: int, lobby: bool) -> void:
	puntajes = total
	ronda = r
	puntajes_cambiaron.emit()
	if lobby != en_lobby:
		en_lobby = lobby
		fase_cambio.emit()
