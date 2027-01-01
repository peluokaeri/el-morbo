extends Node
## Eventos random durante la partida, con jackpot en pantalla.
##
## El host sortea cuándo y cuál (ENTRE_MIN..ENTRE_MAX segundos después de que termina el anterior, sin
## límite por partida, nunca durante una explosión ni una votación) y avisa a todos a la vez.
## En cada PC: cae la palanca, giran los rodillos, salen tres iguales, cartel con el nombre
## y arranca el efecto por DURACION segundos.
## Para cambiar tiempos o duraciones: tocá las constantes de acá abajo.

const ENTRE_MIN := 30.0             ## desde que termina uno hasta el próximo (pelu, 2026-12-30: más seguido)
const ENTRE_MAX := 60.0
const PRIMERO_MIN := 20.0           ## el primero de cada minijuego (antes, en uno corto no llegaba a salir ninguno)
const PRIMERO_MAX := 40.0
const SIN_REPETIR := 5              ## cuántos otros tienen que salir antes de que uno se repita
## Los que se parecen: después de uno, es raro que salga otro del mismo grupo.
const GRUPOS := {"ardillas": "voz", "atados": "voz", "modorra": "uno", "silla": "uno", "cumple": "uno", "tinto": "uno",
	"vendedor": "uno", "platos": "uno", "cuenta": "mesa", "ultimo": "mesa", "parrilla": "mesa", "policia": "mesa", "temblor": "mesa"}
const JACKPOT_SEG := 3.0            ## palanca + rodillos
const CARTEL_SEG := 2.2             ## cartel con el nombre antes de que arranque

const EVENTOS := {
	"ardillas": {"nombre": "Alvin y las ardillas", "icono": "🐿", "sub": "Todos con voz de ardilla", "dur": 30.0, "color": Color(0.95, 0.6, 0.2)},
	"atados": {"nombre": "Tres atados por día", "icono": "🚬", "sub": "Todos con voz de fumador", "dur": 30.0, "color": Color(0.6, 0.6, 0.65)},
	# "luz" (apagón) sacado por pelu 2026-12-28: no era divertido. Su código (_luz) queda por si vuelve con otra forma.
	# Los que se juegan entre todos (scripts/eventos_juntos.gd). "peso" = qué tan seguido salen.
	"cuenta": {"nombre": "La cuenta, por favor", "icono": "🧾", "sub": "Pasala: el que la tenga al final pierde el turno", "color": Color(0.9, 0.8, 0.55), "juntos": true, "peso": 1.0},
	"platos": {"nombre": "A lavar los platos", "icono": "🍽", "sub": "Sacátelos de encima antes de que te toque", "color": Color(0.75, 0.85, 0.9), "juntos": true, "peso": 2.0},
	"ultimo": {"nombre": "El último paga", "icono": "✋", "sub": "Hagan el gesto. El último escucha mal", "color": Color(0.95, 0.75, 0.3), "juntos": true, "peso": 3.0},
	"modorra": {"nombre": "Modorra", "icono": "😴", "sub": "Mové el mouse o te dormís", "color": Color(0.55, 0.6, 0.9), "nodo": "uno", "peso": 3.0},
	"silla": {"nombre": "La silla coja", "icono": "🪑", "sub": "Equilibrio con A y D", "color": Color(0.75, 0.55, 0.35), "nodo": "uno", "peso": 3.0},
	"cumple": {"nombre": "Feliz cumpleaños", "icono": "🎂", "sub": "Alguien sopla las velitas", "color": Color(1.0, 0.6, 0.75), "nodo": "uno", "peso": 1.0},
	"tinto": {"nombre": "Se le fue la mano con el tinto", "icono": "🍷", "sub": "%s está en pedo", "dur": 40.0, "color": Color(0.85, 0.15, 0.3)},
	# Sorpresas: no pasan por el jackpot, caen de golpe.
	"policia": {"nombre": "¡Cayó la policía!", "icono": "🚔", "sub": "Silencio: el que hable de más va en cana y se queda mudo", "dur": 30.0, "color": Color(0.35, 0.55, 1.0), "sorpresa": true},
	"vendedor": {"nombre": "El vendedor", "icono": "🧦", "sub": "", "color": Color(0.6, 0.4, 0.7), "sorpresa": true, "nodo": "uno", "peso": 2.0},
	"parrilla": {"nombre": "Se quema la parrilla", "icono": "🔥", "sub": "", "color": Color(0.6, 0.6, 0.6), "sorpresa": true, "nodo": "uno", "peso": 2.0},
	"temblor": {"nombre": "¡Temblor!", "icono": "🌋", "sub": "", "dur": 5.0, "color": Color(0.85, 0.6, 0.3), "sorpresa": true},
}
const POLICIA_LIMITE := 6.0         ## segundos hablando (en total) durante el allanamiento para ir preso (pelu: menos que 12)
const POLICIA_LLEGA := 6.0          ## sirena acercándose + frenada antes del cartel
const UMBRAL_HABLA := 0.15          ## nivel de boca que cuenta como hablar
const TONO_ARDILLA := 1.75
const TONO_FUMADOR := 0.62
const LUZ_PICHI := 0.06            ## cuánta luz queda (0 a 1)

var mesa: Node3D

# Host
var _prox := -1.0
var _cuantos := 0
var _primero := true                ## falta el primero de este minijuego
var _salieron: Array = []           ## los que ya salieron en la noche, en orden (sigue de un minijuego al otro)
var _ya_toco: Dictionary = {}       ## a quiénes ya les tocó en esta vuelta (sigue de un minijuego al otro)
var _ultimo_tocado := 0
var _ultimo_de: Dictionary = {}     ## evento -> a quién le tocó la última vez

# Todos
var activo := ""                    ## evento que está corriendo ahora ("" = ninguno)
var _resta := 0.0
var _gen := 0
var _tono_orig := -1.0
var _env: Environment = null
var _hablado: Dictionary = {}       ## policía: id -> segundos hablados (el host cuenta, todos lo ven)
var _midiendo := false
var _envio_t := 0.0
var _temblo := false                ## el temblor pasa una sola vez por noche (lo caído queda caído)

# UI
var _capa: CanvasLayer
var _maquina: Control
var _rodillos: Array[TextureRect] = []
var _palanca: Control
var _papel: PanelContainer
var _cartel: Label
var _sub: Label
var _indicador: Label
var _medidor: UiMedidorVoz
var _lienzo: Control
var juntos: Node                     ## scripts/eventos_juntos.gd
var uno: Node                        ## scripts/eventos_uno.gd
var forzar_a := 0                   ## panel de desarrollo: a quién le toca el próximo
var _cuenta_ya := false             ## La cuenta sale una vez por minijuego como mucho


static var _fuente_emoji: Font = null


## Fuente común con los emojis de Noto como respaldo (así se ven en cualquier PC).
static func fuente_con_emoji() -> Font:
	if _fuente_emoji == null:
		var fv := FontVariation.new()
		fv.base_font = ThemeDB.fallback_font
		var emoji = load("res://datos/fuentes/NotoEmoji.ttf")
		if emoji:
			fv.fallbacks = [emoji]
		_fuente_emoji = fv
	return _fuente_emoji


func _ready() -> void:
	_armar_ui()
	juntos = preload("res://scripts/eventos_juntos.gd").new()
	juntos.name = "Juntos"
	juntos.eventos = self
	add_child(juntos)
	uno = preload("res://scripts/eventos_uno.gd").new()
	uno.name = "Uno"
	uno.eventos = self
	add_child(uno)


## El nodo que maneja el evento (null = lo maneja este script).
func _nodo(clave: String) -> Node:
	var ev: Dictionary = EVENTOS.get(clave, {})
	if ev.get("nodo", "") == "uno":
		return uno
	if ev.get("juntos", false):
		return juntos
	return null


func _set_mesa_juntos() -> void:
	if juntos and juntos.mesa != mesa:
		juntos.mesa = mesa
	if uno and uno.mesa != mesa:
		uno.mesa = mesa


## Para los eventos de Juntos: el lienzo de los carteles y el texto chico de abajo.
func lienzo() -> Control:
	return _lienzo


func poner_indicador(texto: String, _seg: float) -> void:
	if _indicador:
		_indicador.text = texto
		_indicador.visible = texto != ""


func correr_indicador(abajo_de: float) -> void:
	if _indicador:
		_indicador.offset_top = maxf(150.0, abajo_de + 44.0)


func _process(delta: float) -> void:
	_set_mesa_juntos()
	if activo != "" and _resta > 0.0:
		_resta -= delta
		_indicador.text = "" if activo == "policia" else "%s: %d s" % [EVENTOS[activo].nombre, ceili(maxf(_resta, 0.0))]
	_actualizar_medidor()
	if _temblo and mesa and mesa.en_lobby():
		_temblo = false
		var b := _bodegon()
		if b:
			b.reacomodar()
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	if _midiendo:
		_medir_charla(delta)
	if mesa == null or mesa.en_lobby() or mesa.minijuego == null:
		return
	if activo != "":
		return   # se cuenta desde que termina
	if _prox < 0.0:
		_prox = randf_range(PRIMERO_MIN, PRIMERO_MAX) if _primero else randf_range(ENTRE_MIN, ENTRE_MAX)
	_prox -= delta
	if _prox > 0.0:
		return
	if _bloqueado():
		_prox = 4.0   # probar de nuevo en un ratito
		return
	_lanzar()


func _bloqueado() -> bool:
	if activo != "" or mesa.minijuego.bloquea_eventos():
		return true
	var vivos := 0
	for p in mesa.personajes.values():
		if p.inflando():
			return true
		if not p.explotado and not Red.caido(p.peer_id):
			vivos += 1
	return vivos < 2


func _lanzar(clave: String = "") -> void:
	var claves := EVENTOS.keys()
	if clave == "":
		if not mesa.minijuego.admite_policia():
			claves.erase("policia")
		if _temblo:
			claves.erase("temblor")
		if _cuenta_ya:
			claves.erase("cuenta")
		for c in apagados():
			claves.erase(c)
		for c in claves.duplicate():
			if _nodo(c) and not _nodo(c).admite(c):
				claves.erase(c)
		if claves.is_empty():
			_prox = -1.0   # todos apagados (o ninguno tiene sentido ahora)
			return
		clave = _sortear(claves)
	elif clave == "policia" and not mesa.minijuego.admite_policia():
		return
	elif _nodo(clave) and not _nodo(clave).admite(clave):
		return
	if clave == "cuenta":
		_cuenta_ya = true
	_primero = false
	_salieron.append(clave)
	if _salieron.size() > 40:
		_salieron.pop_front()
	_cuantos += 1
	_prox = -1.0
	var objetivo := 0
	var mapa := {}
	var vivos: Array = []
	for id in mesa.personajes:
		if not mesa.personajes[id].explotado and Red.presente(id):
			vivos.append(id)
	if clave == "tinto":
		objetivo = elegir(vivos, clave)
	var semilla := randi()
	_evento.rpc(clave, objetivo, mapa, semilla)


## Los que el host apagó en la sala (config de su PC).
static func apagados() -> Array:
	var cfg := ConfigFile.new()
	cfg.load("user://config.cfg")
	return cfg.get_value("partida", "eventos_apagados", [])


## Al azar según el "peso" de cada uno (2 si no dice nada), pero variando: los últimos que salieron no
## se repiten, los que hace mucho que no salen tienen más chances y rara vez van dos parecidos seguidos.
func _sortear(claves: Array) -> String:
	var descanso := mini(SIN_REPETIR, claves.size() / 2)
	var pesos: Array = []
	var total := 0.0
	for c in claves:
		var p := float(EVENTOS[c].get("peso", 2.0))
		var i := _salieron.rfind(c)
		var hace := _salieron.size() - i if i >= 0 else 99
		if hace <= descanso:
			p = 0.0
		else:
			p *= clampf(float(hace) / 8.0, 0.5, 2.0)
		if not _salieron.is_empty() and GRUPOS.get(c, c) == GRUPOS.get(_salieron[-1], ""):
			p *= 0.3
		pesos.append(p)
		total += p
	if total <= 0.0:
		return claves[randi() % claves.size()]
	var r := randf() * total
	for k in claves.size():
		r -= pesos[k]
		if r <= 0.0 and pesos[k] > 0.0:
			return claves[k]
	return claves[pesos.find(pesos.max())]


## Para probar: el host puede forzar uno (F9, o el panel de desarrollo con F10, ver mesa).
## a: a quién le toca, en los que le tocan a uno (0 = al azar).
func forzar(clave: String = "", a: int = 0) -> void:
	if multiplayer.is_server() and activo == "":
		forzar_a = a
		_lanzar(clave)


## Host: al que le tiró la coima al mozo (premio sorpresa) le cae el próximo evento que le toque a uno solo.
## Después vuelve la ronda justa de siempre. No se le avisa a nadie.
var coima := 0


## Elige a quién le toca el evento: el que pidió el panel de desarrollo si puede, si no al azar, pero
## a nadie le toca de nuevo hasta que les tocó a todos los que pueden (pelu, 2027-01-01). Si hay con
## quién, tampoco le cae al mismo dos veces seguidas, ni el mismo evento a la misma persona que la otra vez.
func elegir(lista: Array, clave: String) -> int:
	if lista.is_empty():
		return 0
	var a := forzar_a
	forzar_a = 0
	if a != 0 and lista.has(a):
		return _le_toca(a, clave)
	if coima != 0 and lista.has(coima):
		a = coima
		coima = 0
		return _le_toca(a, clave)
	var pueden: Array = lista.filter(func(i): return not _ya_toco.has(i))
	if pueden.is_empty():
		for i in lista:
			_ya_toco.erase(i)   # les tocó a todos: vuelta nueva
		pueden = lista.duplicate()
	for quien in [_ultimo_tocado, _ultimo_de.get(clave, 0)]:
		if pueden.size() > 1:
			pueden.erase(quien)
	return _le_toca(pueden[randi() % pueden.size()], clave)


func _le_toca(id: int, clave: String) -> int:
	_ya_toco[id] = true
	_ultimo_tocado = id
	_ultimo_de[clave] = id
	return id


## Todos, mientras está el cartel de reglas: carga y dibuja una vez lo que aparece de golpe.
func precalentar() -> void:
	Catalogo.precargar_eventos()
	_set_mesa_juntos()
	uno.precalentar()
	await juntos.precalentar()


@rpc("authority", "call_local", "reliable")
func _evento(clave: String, objetivo: int, mapa: Dictionary, semilla: int) -> void:
	if not EVENTOS.has(clave):
		return
	_gen += 1
	var gen := _gen
	activo = clave
	_resta = 0.0
	var ev: Dictionary = EVENTOS[clave]
	var sub: String = ev.sub
	if clave == "tinto":
		var nom := "Alguien"
		if Red.jugadores.has(objetivo):
			nom = str(Red.jugadores[objetivo].get("nombre", nom))
		sub = ("¡Vos estás en pedo!" if objetivo == Red.mi_id() else sub % nom)
	var nodo := _nodo(clave)
	if ev.get("sorpresa", false) and nodo == null:
		await _sorpresa(clave, semilla, gen)
		return
	if not ev.get("sorpresa", false):
		await _jackpot(clave, semilla, sub)
	if gen != _gen:
		return
	if nodo:
		# Dura lo que dure: lo maneja el host y avisa cuando termina.
		if multiplayer.is_server():
			await nodo.correr(clave)
			if gen == _gen:
				_termino_juntos.rpc()
		return
	_aplicar(clave, objetivo, mapa, true)
	_resta = float(ev.dur)
	_indicador.visible = true
	await get_tree().create_timer(float(ev.dur)).timeout
	if gen != _gen:
		return
	_aplicar(clave, objetivo, mapa, false)
	activo = ""
	_indicador.visible = false


@rpc("authority", "call_local", "reliable")
func _termino_juntos() -> void:
	activo = ""
	_indicador.visible = false


func _aplicar(clave: String, objetivo: int, mapa: Dictionary, si: bool) -> void:
	match clave:
		"ardillas", "atados":
			var tono := (TONO_ARDILLA if clave == "ardillas" else TONO_FUMADOR) if si else 1.0
			Micro.set_tono_evento(mesa.personajes.values().map(func(p): return p.peer_id) if si else [], tono)
		"luz":
			_luz(si)
		"tinto":
			var p = mesa.personaje_de(objetivo)
			if p and si:
				p.emborrachar(float(EVENTOS.tinto.dur))


func _luz(apagar: bool) -> void:
	var escena := get_tree().current_scene
	if _env == null:
		for n in escena.find_children("*", "WorldEnvironment", true, false):
			_env = n.environment
			break
	var luces: Array = []
	for l in escena.find_children("*", "Light3D", true, false):
		if l.is_in_group("luz_bar"):
			continue   # las del bodegón las apaga él mismo con Bodegon.atenuar
		if not l.has_meta("e0"):
			l.set_meta("e0", l.light_energy)
		luces.append(l)
	if _env and _tono_orig < 0.0:
		_tono_orig = _env.tonemap_exposure
	var aplicar := func(f: float):
		Bodegon.atenuar = f
		for l in luces:
			if is_instance_valid(l):
				l.light_energy = float(l.get_meta("e0")) * f
		if _env:
			_env.tonemap_exposure = _tono_orig * lerpf(0.3, 1.0, f)
	var tw := create_tween()
	if apagar:
		# Parpadeo de tubo que se quema y queda casi a oscuras.
		tw.tween_method(aplicar, 1.0, LUZ_PICHI, 0.08)
		tw.tween_method(aplicar, LUZ_PICHI, 0.7, 0.08)
		tw.tween_method(aplicar, 0.7, LUZ_PICHI, 0.1)
		tw.tween_method(aplicar, LUZ_PICHI, 0.4, 0.06)
		tw.tween_method(aplicar, 0.4, LUZ_PICHI, 0.5)
	else:
		tw.tween_method(aplicar, LUZ_PICHI, 0.5, 0.1)
		tw.tween_method(aplicar, 0.5, LUZ_PICHI, 0.1)
		tw.tween_method(aplicar, LUZ_PICHI, 1.0, 0.4)


## Se corta todo (fin de partida, lobby).
func limpiar() -> void:
	if activo != "":
		Micro.set_tono_evento([], 1.0)
		Micro.redireccion = {}
		if activo == "luz":
			_luz(false)
		if activo == "policia":
			var b := _bodegon()
			if b:
				b.policia(false)
	if juntos:
		juntos.limpiar()
	if uno:
		uno.limpiar()
	_cuenta_ya = false
	_midiendo = false
	_hablado.clear()
	_gen += 1
	activo = ""
	_cuantos = 0
	_primero = true
	_prox = -1.0
	_resta = 0.0
	if _maquina:
		_maquina.visible = false
		_papel.visible = false
		_indicador.visible = false


# --- Sorpresas: policía y temblor ------------------------------------------------

func _bodegon() -> Bodegon:
	if get_tree().current_scene == null:
		return null
	for n in get_tree().current_scene.find_children("*", "Node3D", true, false):
		if n is Bodegon:
			return n
	return null


func _sorpresa(clave: String, semilla: int, gen: int) -> void:
	var b := _bodegon()
	var ev: Dictionary = EVENTOS[clave]
	if clave == "temblor":
		_temblo = true
		Sonidos.tocar("temblor", 0.0)
		if b:
			b.temblor(semilla, float(ev.dur))
		_mostrar_cartel(ev.nombre, "¡Agárrense!", ev.color, 2.0)
		var t := 0.0
		while t < float(ev.dur):
			await get_tree().process_frame
			if gen != _gen:
				return
			t += get_process_delta_time()
			var fuerza := smoothstep(0.0, 0.8, t) * (1.0 - smoothstep(float(ev.dur) - 1.2, float(ev.dur), t))
			if mesa:
				mesa.sacudir_camara(0.12 + 0.3 * fuerza * (0.6 + 0.4 * sin(t * 13.0)))
		activo = ""
		return
	# Policía: primero se escucha venir, después frena en la puerta y entran las luces.
	var ventana: Vector3 = b.ventana.global_position + Vector3(0, 1.8, 0) if b and b.ventana else Vector3(4.5, 1.8, -0.6)
	Sonidos.tocar_en("sirena", ventana + Vector3(0, 0, -2.0), 4.0)
	await get_tree().create_timer(POLICIA_LLEGA - 2.4).timeout
	if gen != _gen:
		return
	if b:
		b.policia(true)
	await get_tree().create_timer(1.0).timeout
	if gen != _gen:
		return
	Sonidos.tocar_en("frenada", ventana, 4.0)
	await get_tree().create_timer(1.4).timeout
	if gen != _gen:
		return
	_hablado.clear()
	_midiendo = true
	_mostrar_cartel(ev.nombre, ev.sub, ev.color, 3.0)
	_resta = float(ev.dur)
	_indicador.visible = true
	await get_tree().create_timer(float(ev.dur)).timeout
	if gen != _gen:
		return
	_midiendo = false
	Sonidos.tocar_en("sirena_corta", ventana, 2.0)
	if b:
		b.policia(false)
	activo = ""
	_indicador.visible = false
	var presos: Array = []
	if mesa and mesa.minijuego:
		for id in mesa.minijuego.presos:
			presos.append(Red.nombre_de(id))
	if presos.is_empty():
		_mostrar_cartel("Se fue la policía", "Nadie fue en cana", ev.color, 2.5)
	else:
		_mostrar_cartel("Se fue la policía", "En cana: " + ", ".join(presos) + " (mudos hasta perder su próximo turno)", ev.color, 3.0)


## El medidor de voz del allanamiento: solo el tuyo, y solo si seguís vivo.
func _actualizar_medidor() -> void:
	var yo := Red.mi_id()
	var mio = mesa.personaje_de(yo) if mesa and _midiendo else null
	var se_ve: bool = mio != null and not mio.explotado
	if se_ve and not _medidor.visible:
		_medidor.reiniciar()
	_medidor.visible = se_ve
	if se_ve:
		var p := float(_hablado.get(yo, 0.0)) / POLICIA_LIMITE
		_medidor.poner(p)
		_medidor.set_preso(p >= 1.0)


## Host: cuenta los segundos que habla cada uno durante el allanamiento.
func _medir_charla(delta: float) -> void:
	if mesa == null or mesa.minijuego == null:
		return
	for id in mesa.personajes:
		var p = mesa.personajes[id]
		if p.explotado or float(_hablado.get(id, 0.0)) >= POLICIA_LIMITE or Micro.susurrando.has(id):
			continue   # susurrar no cuenta: la policía no lo escucha   # un solo preso por persona en cada allanamiento
		if Micro.esta_hablando(id):   # le está llegando su voz (o es el host y está mandando)
			_hablado[id] = float(_hablado.get(id, 0.0)) + delta
			if _hablado[id] >= POLICIA_LIMITE:
				mesa.minijuego.meter_preso(id)
				_cae_preso.rpc(id)
	_envio_t -= delta
	if _envio_t <= 0.0:
		_envio_t = 0.2
		_charla.rpc(_hablado)


@rpc("authority", "call_remote", "unreliable")
func _charla(hablado: Dictionary) -> void:
	_hablado = hablado


@rpc("authority", "call_local", "reliable")
func _cae_preso(id: int) -> void:
	Sonidos.tocar("sirena_corta", -4.0)
	if mesa:
		if id == Red.mi_id():
			mesa.aviso_temporal("Hablaste de más: vas en cana. Nadie te escucha hasta que pierdas tu próximo turno, y si ganás no hay premio ni puntos")
		else:
			mesa.aviso_temporal("%s habló de más: va en cana" % Red.nombre_de(id))


## Cartel grande sin la máquina (para las sorpresas).
func _mostrar_cartel(titulo: String, sub: String, color: Color, seg: float) -> void:
	_maquina.visible = false
	_ver_cartel(titulo, sub, ALTO_SOLO)
	var gen := _gen
	await get_tree().create_timer(seg).timeout
	if gen == _gen and _maquina.visible == false:
		_papel.visible = false


const ALTO_MAQUINA := 286.0   ## el papel queda enganchado abajo de la máquina
const ALTO_SOLO := 160.0      ## abajo de la comanda del turno


func _ver_cartel(titulo: String, sub: String, y: float) -> void:
	_cartel.text = titulo
	_sub.text = sub
	_sub.visible = sub != ""
	_papel.offset_top = y
	_papel.offset_bottom = y
	_papel.reset_size()
	_papel.visible = true
	_papel.scale = Vector2(0.3, 0.3)
	create_tween().tween_property(_papel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func _naipe(clave: String) -> Texture2D:
	var ruta := "res://datos/ui/naipe_%s.png" % clave
	return load(ruta if ResourceLoader.exists(ruta) else "res://datos/ui/naipe_dorso.png")


# --- Jackpot -----------------------------------------------------------------------

func _jackpot(clave: String, semilla: int, sub: String) -> void:
	var gen := _gen
	var rng := RandomNumberGenerator.new()
	rng.seed = semilla
	var iconos: Array = []
	for k in EVENTOS:
		if not EVENTOS[k].get("sorpresa", false):
			iconos.append(_naipe(k))
	var final := _naipe(clave)
	_maquina.visible = true
	_maquina.modulate = Color(1, 1, 1, 0)
	_maquina.scale = Vector2(0.7, 0.7)
	_papel.visible = false
	var tw := create_tween().set_parallel()
	tw.tween_property(_maquina, "modulate:a", 1.0, 0.2)
	tw.tween_property(_maquina, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Palanca para abajo
	Sonidos.tocar("palanca", -2.0)
	var tp := create_tween()
	tp.tween_property(_palanca, "rotation", 1.1, 0.25).set_ease(Tween.EASE_IN)
	tp.tween_property(_palanca, "rotation", 0.0, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	# Rodillos: giran rápido y van frenando; paran uno por uno en el mismo icono.
	var paradas := [JACKPOT_SEG * 0.55, JACKPOT_SEG * 0.75, JACKPOT_SEG * 0.95]
	var t := 0.0
	var proximo := [0.0, 0.0, 0.0]
	var parado := [false, false, false]
	var idx := [rng.randi() % iconos.size(), rng.randi() % iconos.size(), rng.randi() % iconos.size()]
	while t < JACKPOT_SEG:
		await get_tree().process_frame
		if gen != _gen:
			return
		var dt := get_process_delta_time()
		t += dt
		for r in 3:
			if parado[r]:
				continue
			if t >= paradas[r]:
				parado[r] = true
				_rodillos[r].texture = final
				_rodillos[r].position.y = 0.0
				var tb := create_tween()
				_rodillos[r].pivot_offset = _rodillos[r].size / 2.0
				tb.tween_property(_rodillos[r], "scale", Vector2(1.12, 1.12), 0.08)
				tb.tween_property(_rodillos[r], "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
				Sonidos.tocar("click", 0.0)
				continue
			proximo[r] -= dt
			if proximo[r] <= 0.0:
				var lento := clampf(t / paradas[r], 0.0, 1.0)
				proximo[r] = lerpf(0.045, 0.16, lento * lento)
				idx[r] = (idx[r] + 1) % iconos.size()
				_rodillos[r].texture = iconos[idx[r]]
				_rodillos[r].position.y = -30.0
				create_tween().tween_property(_rodillos[r], "position:y", 0.0, proximo[r] * 0.9)
				if r == 0:
					Sonidos.tocar("tic", -12.0)
	Sonidos.tocar("jackpot", -1.0)
	_ver_cartel(EVENTOS[clave].nombre, sub, ALTO_MAQUINA)
	# Titila el marco
	var tf := create_tween().set_loops(4)
	tf.tween_property(_maquina, "self_modulate", Color(1.6, 1.4, 0.8), 0.12)
	tf.tween_property(_maquina, "self_modulate", Color.WHITE, 0.12)
	await get_tree().create_timer(CARTEL_SEG).timeout
	if gen != _gen:
		return
	var tout := create_tween()
	tout.tween_property(_maquina, "modulate:a", 0.0, 0.3)
	await tout.finished
	_maquina.visible = false
	_papel.visible = false


## Arriba al medio, para no tapar la mesa mientras se sortea: la cámara queda libre.
func _armar_ui() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 8
	add_child(_capa)
	var lienzo := Lienzo.new()
	_capa.add_child(lienzo)
	_lienzo = lienzo

	# La tragamonedas de "La suerte del bodegón"
	var eje := Control.new()
	eje.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	eje.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lienzo.add_child(eje)
	_maquina = Control.new()
	_maquina.position = Vector2(-268, 10)
	_maquina.size = Vector2(536, 292)
	_maquina.pivot_offset = _maquina.size / 2.0
	_maquina.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_maquina.visible = false
	eje.add_child(_maquina)
	_maquina.visibility_changed.connect(func(): mesa.tapar_turno(_maquina, _maquina.visible))

	# Palanca, atrás de la chapa
	var base := ColorRect.new()
	base.color = Color("#8d8a86")
	base.position = Vector2(530, 150)
	base.size = Vector2(34, 44)
	_maquina.add_child(base)
	_palanca = Control.new()
	_palanca.position = Vector2(556, 172)
	_maquina.add_child(_palanca)
	_palanca.draw.connect(func():
		_palanca.draw_rect(Rect2(-6, -108, 12, 108), Color("#3a3531"))
		_palanca.draw_rect(Rect2(-4, -108, 8, 108), Color("#c9c5be"))
		_palanca.draw_circle(Vector2(0, -116), 22, Color("#3d0a08"))
		_palanca.draw_circle(Vector2(0, -116), 19, Color("#c22a22"))
		_palanca.draw_circle(Vector2(-6, -123), 5, Color("#f3a59b")))

	var chapa := Panel.new()
	chapa.size = _maquina.size
	chapa.add_theme_stylebox_override("panel", EstiloChapa.crear(EstiloChapa.BORDO, EstiloChapa.DORADO, 0, 0, true))
	_maquina.add_child(chapa)
	var titulo := Tema.titulo("La suerte del bodegón", 44, Tema.DORADO)
	titulo.position = Vector2(0, 10)
	titulo.size.x = 536
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chapa.add_child(titulo)
	for x in [22, 444]:
		var flor := Tema.icono("flor", 84)
		flor.position = Vector2(x, 126)
		flor.size = Vector2(70, 84)
		flor.flip_h = x > 200
		chapa.add_child(flor)
	for i in 3:
		var ventana := Panel.new()
		ventana.add_theme_stylebox_override("panel", Tema._caja(Color("#efe8d2"), Color("#260806"), 4, 2))
		ventana.position = Vector2(88 + i * 123, 76)
		ventana.size = Vector2(114, 182)
		ventana.clip_contents = true
		chapa.add_child(ventana)
		var naipe := TextureRect.new()
		naipe.texture = _naipe("dorso")
		naipe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		naipe.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		naipe.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		naipe.position = Vector2(4, 0)
		naipe.size = Vector2(106, 182)
		ventana.add_child(naipe)
		_rodillos.append(naipe)

	# El nombre del evento, en una comanda
	_papel = Tema.comanda()
	_papel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_papel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_papel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_papel.visible = false
	Tema.torcer(_papel, -0.6)
	lienzo.add_child(_papel)
	var estilo := Tema.estilo_comanda()
	estilo.content_margin_top = 18
	estilo.content_margin_bottom = 20
	_papel.add_theme_stylebox_override("panel", estilo)
	var col := Tema.columna(-8)
	col.custom_minimum_size.x = 660
	_papel.add_child(col)
	_cartel = Tema.titulo("", 50)
	_sub = Tema.mano("", 32)
	for l in [_cartel, _sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(l)

	_indicador = Tema.suelto("", 28, Tema.DORADO)
	_indicador.anchor_left = 1.0
	_indicador.anchor_right = 1.0
	_indicador.offset_left = -700
	_indicador.offset_right = -44
	_indicador.offset_top = 150
	_indicador.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_indicador.visible = false
	lienzo.add_child(_indicador)

	_medidor = UiMedidorVoz.new()
	_medidor.anchor_left = 1.0
	_medidor.anchor_right = 1.0
	_medidor.offset_left = -44 - UiMedidorVoz.ANCHO
	_medidor.offset_right = -44
	_medidor.offset_top = 150
	_medidor.offset_bottom = 150 + UiMedidorVoz.ALTO
	_medidor.visible = false
	Tema.torcer(_medidor, 0.8)
	lienzo.add_child(_medidor)


# --- Para el que vuelve o entra a mirar en medio de un evento ---------------------------

func estado() -> Dictionary:
	return {"activo": activo, "resta": _resta, "uno": uno.estado(), "juntos": juntos.estado()}


## Los que no están acá (sorteo girando, temblor...) se los pierde: duran poco y no le cambian nada.
func restaurar(e: Dictionary) -> void:
	_set_mesa_juntos()
	uno.restaurar(e["uno"])
	juntos.restaurar(e["juntos"])
	var clave: String = e["activo"]
	var resta: float = e["resta"]
	if resta <= 0.0 or not clave in ["ardillas", "atados", "policia"]:
		return
	activo = clave
	_resta = resta
	_indicador.visible = true
	_midiendo = clave == "policia"
	if not _midiendo:
		_aplicar(clave, 0, {}, true)
	var gen := _gen
	await get_tree().create_timer(resta).timeout
	if gen != _gen:
		return
	_midiendo = false
	if clave != "policia":
		_aplicar(clave, 0, {}, false)
	activo = ""
	_indicador.visible = false
