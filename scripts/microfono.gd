extends Node
## Micro: el chat de voz del juego.
## - Lee tu micrófono, calcula el volumen (mueve la boca de tu personaje).
## - Si el micrófono está abierto y estás hablando, manda tu voz a los demás
##   (16 kHz, comprimida a 8 bits μ-law: ~16 KB/s mientras hablás, nada en silencio).
## - La voz que llega suena desde la cabeza del personaje de cada uno (audio 3D).
## Usá auriculares para que no se acople.

const FRECUENCIA_VOZ := 16000
const BUS_VOCES := "Voces"
const BUS_CAPO := "VocesCapo"       ## las voces de los que tienen el habano (premio sorpresa): más graves
const BUS_TONO := "VocesTono"       ## por acá pasan las voces que un evento afina (ardilla, fumador)
const RUTA_CFG := "user://config.cfg"
const UMBRAL_HABLA := 0.12      ## nivel (0..1) a partir del cual se considera que hablás
const SOSTEN_HABLA := 0.35      ## segundos que sigue mandando después de que dejás de hablar
const TECHO := 0.9              ## pico máximo de la voz que se manda
const VOL_MUERTOS_DB := 3.0    ## la voz de los muertos, pareja con la de los que están en la mesa
const TAM_PAQUETE := 320        ## muestras por paquete (20 ms a 16 kHz)

signal estado_cambio

var activo := true          ## micrófono encendido (para la boca)
var push_to_talk := false   ## solo manda voz mientras apretás la tecla
var tecla_ptt: int = KEY_V
var muerto := false         ## muerto o mirando de afuera: escuchás a todos, pero solo te escuchan los que están igual
var preso := false          ## en cana (policía): nadie te escucha hasta que pierdas tu turno
var _voces_muertos: Dictionary = {}  ## id -> [AudioStreamPlayer, VozCola]: los muertos que te están hablando
var _nivel_de: Dictionary = {}       ## id -> [cuánto se lo escucha hablar (0 a 1), segundo]
var _ultima_voz: Dictionary = {}   ## id -> segundo en que llegó su último paquete de voz (no susurro)
var abierto := true         ## los demás te escuchan (M para mutear)
var nivel := 0.0            ## 0..1, suavizado
var hablando := false
var ganancia := 1.0         ## volumen de tu micrófono (0 a 2): lo que les llega a los demás
var _morir_n := 0
var atenuar: Dictionary = {}       ## evento "Lavar los platos": id -> cuánto se le escucha (0 a 1)
var redireccion: Dictionary = {}   ## evento "Teléfono descompuesto": id -> id del personaje por donde sale su voz
## Susurro: mantenés la tecla y tu voz le llega solo al de al lado (al que estás mirando).
var tecla_susurro: int = KEY_B
var susurro_a := 0                 ## a quién le estás susurrando ahora (0 = a nadie)
var susurrando: Dictionary = {}    ## todos: id que susurra -> id que escucha (para el cartelito)

## Supresión de ruido (Opciones, Micrófono): se filtra una sola vez, acá, antes de mandar la voz.
## La hace una biblioteca aparte (addons/filtro-ruido). Si falta, el juego anda igual, sin filtro.
var sin_ruido := false
var _filtro: RefCounted = null
var _nivel_crudo := 0.0     ## nivel sin filtrar: un soplido es ruido, y el filtro lo borra
var _puede_mandar := false

var satura := 0.0           ## > 0: el micrófono entra tan fuerte que ya viene roto de Windows (aviso del lobby)

var _grabando := false
var _tam_entrada := 0       ## tamaño del búfer del micrófono (cambia si cambia el dispositivo)
var _acum := 0.0            ## lo que ya se juntó de la próxima muestra de salida (en muestras de entrada)
var _suma := 0.0
var _gan_lim := 1.0         ## limitador: cuánto está bajando la voz ahora
var _sec := 0               ## número del próximo paquete (0 a 255)
var _sec_de: Dictionary = {}       ## id -> [número del último paquete, segundo en que llegó]
var _pendiente := PackedFloat32Array()
var _sosten := 0.0
var _ulaw_dec := PackedFloat32Array()
var eco := false            ## prueba del lobby: te escuchás como te escuchan los demás
var _eco_player: AudioStreamPlayer = null
var _eco_cola: VozCola = null


func _ready() -> void:
	_ulaw_dec.resize(256)
	for b in 256:
		var y := float(b & 127) / 127.0
		var x := (pow(256.0, y) - 1.0) / 255.0
		_ulaw_dec[b] = -x if b & 128 else x
	_crear_bus_voces()
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	activo = cfg.get_value("audio", "micro", true)
	abierto = cfg.get_value("audio", "micro_abierto", true)
	push_to_talk = cfg.get_value("audio", "push_to_talk", false)
	tecla_ptt = int(cfg.get_value("audio", "tecla_ptt", KEY_V))
	ganancia = float(cfg.get_value("audio", "ganancia", 1.0))
	sin_ruido = bool(cfg.get_value("audio", "sin_ruido", false))
	_preparar_filtro()
	_crear_bus_efectos()
	for bus in ["Master", BUS_VOCES, BUS_EFECTOS, BUS_MUSICA, BUS_AMBIENTE]:
		set_volumen(bus, float(cfg.get_value("volumen", bus, 1.0)), false)
	if activo:
		encender()


## Bus de las voces: un poquito de reverb de salón para que suenen "en el bodegón".
func _crear_bus_voces() -> void:
	if AudioServer.get_bus_index(BUS_VOCES) >= 0:
		return
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, BUS_VOCES)
	AudioServer.set_bus_send(idx, "Master")
	var rev := AudioEffectReverb.new()
	rev.room_size = 0.35
	rev.damping = 0.6
	rev.wet = 0.08
	rev.dry = 1.0
	AudioServer.add_bus_effect(idx, rev)
	# Al lado tuyo una voz suena hasta 6 dB más fuerte: sin esto, el que habla fuerte rompe el parlante
	_poner_limitador(idx, -1.5)
	_poner_limitador(AudioServer.get_bus_index("Master"), -0.3)
	# Va pegado a Voces y antes que los de los jugadores: un bus solo puede mandar a uno anterior
	AudioServer.add_bus(idx + 1)
	AudioServer.set_bus_name(idx + 1, BUS_TONO)
	AudioServer.set_bus_send(idx + 1, BUS_VOCES)
	_poner_afinador(idx + 1)
	AudioServer.add_bus(idx + 2)
	AudioServer.set_bus_name(idx + 2, BUS_CAPO)
	AudioServer.set_bus_send(idx + 2, BUS_VOCES)
	_poner_afinador(idx + 2)


func _poner_limitador(bus: int, techo_db: float) -> void:
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = techo_db
	lim.pre_gain_db = 0.0
	lim.release = 0.12
	AudioServer.add_bus_effect(bus, lim)


const BUS_EFECTOS := "Efectos"
const BUS_MUSICA := "Musica"
const BUS_AMBIENTE := "Ambiente"


func _crear_bus_efectos() -> void:
	for nombre in [BUS_EFECTOS, BUS_MUSICA, BUS_AMBIENTE]:
		if AudioServer.get_bus_index(nombre) >= 0:
			continue
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, nombre)
		AudioServer.set_bus_send(idx, "Master")


## Volumen de un bus (0 a 1.5). Se guarda en la config.
func set_volumen(bus: String, valor: float, guardar: bool = true) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(valor, 0.0001)))
		AudioServer.set_bus_mute(idx, valor <= 0.001)
	if guardar:
		var cfg := ConfigFile.new()
		cfg.load(RUTA_CFG)
		cfg.set_value("volumen", bus, valor)
		cfg.save(RUTA_CFG)


func volumen(bus: String) -> float:
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	return float(cfg.get_value("volumen", bus, 1.0))


## Muerto: los vivos dejan de escucharlo recién cuando revienta (mientras se infla, todavía sí).
func morir_tras(segundos: float) -> void:
	_morir_n += 1
	var n := _morir_n
	if segundos <= 0.0:
		muerto = true
		estado_cambio.emit()
		return
	get_tree().create_timer(segundos).timeout.connect(func():
		if n == _morir_n:
			muerto = true
			estado_cambio.emit())


func revivir() -> void:
	_morir_n += 1
	muerto = false
	for id in _voces_muertos.keys():
		_callar_muerto(id)
	estado_cambio.emit()


## Baja un rato las voces (antes de un tiro, para que se escuche el martillo).
func atenuar_voces(db: float, segundos: float) -> void:
	var i := AudioServer.get_bus_index(BUS_VOCES)
	if i < 0:
		return
	var base := AudioServer.get_bus_volume_db(i)
	if has_meta("voces_base"):
		base = get_meta("voces_base")
	set_meta("voces_base", base)
	var tw := create_tween()
	tw.tween_method(func(v: float): AudioServer.set_bus_volume_db(i, v), base, base + db, 0.15)
	tw.tween_interval(segundos)
	tw.tween_method(func(v: float): AudioServer.set_bus_volume_db(i, v), base + db, base, 0.6)
	tw.tween_callback(func(): remove_meta("voces_base"))


func set_ganancia(valor: float) -> void:
	ganancia = clampf(valor, 0.0, 2.0)
	_guardar()


# --- Voz de cada jugador: un bus por jugador (volumen propio y efectos de tono) ---

## Nombre del bus de la voz de un jugador. Lo crea si no existe (manda al bus de Voces).
func bus_jugador(id: int) -> String:
	var nombre := "Voz_%d" % id
	if AudioServer.get_bus_index(nombre) >= 0:
		return nombre
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, nombre)
	AudioServer.set_bus_send(idx, BUS_VOCES)
	_poner_afinador(idx)
	return nombre


## Cambia el tono de lo que pasa por el bus. Arranca apagado: prendido es caro (ver set_tono_evento).
func _poner_afinador(bus: int) -> void:
	var tono := AudioEffectPitchShift.new()
	tono.pitch_scale = 1.0
	tono.oversampling = 4
	AudioServer.add_bus_effect(bus, tono)
	AudioServer.set_bus_effect_enabled(bus, 0, false)


## Tono de la voz de un jugador (1 = normal, 2 = una octava arriba, 0.6 = grave).
func set_tono(id: int, tono: float) -> void:
	_afinar(AudioServer.get_bus_index(bus_jugador(id)), tono, 2.5 / maxf(_tono_evento, 1.0))


var _tono_evento := 1.0
var _afinados: Array = []           ## ids de los que ahora pasan por BUS_TONO

## Tono de un evento, igual para todos esos jugadores (1 = se terminó). Usa un solo efecto para todas
## las voces juntas: con uno por jugador (y Godot lo repite por cada par de canales, 4 en un 7.1) el
## audio no daba abasto y trababa el juego, aunque estuvieran callados.
func set_tono_evento(ids: Array, tono: float) -> void:
	var antes := _afinados.duplicate()
	_afinados.clear()
	for id in antes:
		_rutear(id)
	_tono_evento = tono
	_afinar(AudioServer.get_bus_index(BUS_TONO), tono, 2.5)
	for id in ids:
		sumar_al_tono(id)
	_afinar_capos()


## Alguien que se sienta (o vuelve) en medio del evento también cambia la voz.
func sumar_al_tono(id: int) -> void:
	if _tono_evento == 1.0 or id == 0 or id == Red.mi_id() or _afinados.has(id):
		return
	_afinados.append(id)
	_rutear(id)


const TONO_CAPO := 0.8              ## la voz con el habano (1 = la suya)
var _capos: Array = []              ## ids de los que tienen el habano puesto

## El habano: la voz más grave. Un solo efecto para todos los que lo tengan, igual que los eventos, y apagado
## mientras un evento les cambia la voz a todos (ver set_tono_evento): nunca hay dos prendidos a la vez.
func set_capo(id: int, si: bool) -> void:
	if id == 0 or id == Red.mi_id() or si == _capos.has(id):
		return
	if si:
		_capos.append(id)
	else:
		_capos.erase(id)
	_rutear(id)
	_afinar_capos()


func _afinar_capos() -> void:
	var si := not _capos.is_empty() and _tono_evento == 1.0
	_afinar(AudioServer.get_bus_index(BUS_CAPO), TONO_CAPO if si else 1.0, 2.5)


## Por qué bus sale la voz de un jugador: el evento manda sobre el habano.
func _rutear(id: int) -> void:
	var a := BUS_TONO if _afinados.has(id) else (BUS_CAPO if _capos.has(id) else BUS_VOCES)
	AudioServer.set_bus_send(AudioServer.get_bus_index(bus_jugador(id)), a)


func _afinar(idx: int, tono: float, tope: float) -> void:
	var ef := AudioServer.get_bus_effect(idx, 0) as AudioEffectPitchShift
	if ef == null:
		return
	var activo_ := absf(tono - 1.0) > 0.01
	if activo_:
		ef.pitch_scale = clampf(tono, 0.5, tope)
	if AudioServer.is_bus_effect_enabled(idx, 0) != activo_:
		AudioServer.set_bus_effect_enabled(idx, 0, activo_)


## Volumen de la voz de un jugador (0 a 2), guardado por nombre para la próxima.
func set_volumen_jugador(id: int, nombre_jugador: String, valor: float, guardar: bool = true) -> void:
	var idx := AudioServer.get_bus_index(bus_jugador(id))
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(valor, 0.0001)))
	AudioServer.set_bus_mute(idx, valor <= 0.001)
	if guardar and nombre_jugador != "":
		var cfg := ConfigFile.new()
		cfg.load(RUTA_CFG)
		cfg.set_value("volumen_jugador", nombre_jugador, valor)
		cfg.save(RUTA_CFG)


## La voz de un jugador sale por su propio bus, con el volumen que le pusiste (también en el lobby).
func preparar_voz(id: int, nombre_jugador: String) -> void:
	set_volumen_jugador(id, nombre_jugador, volumen_jugador(nombre_jugador), false)


func volumen_jugador(nombre_jugador: String) -> float:
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	return float(cfg.get_value("volumen_jugador", nombre_jugador, 1.0))


func set_push_to_talk(valor: bool) -> void:
	push_to_talk = valor
	_guardar()
	estado_cambio.emit()


## ¿Está la biblioteca del filtro? (solo Windows y Linux)
func hay_filtro() -> bool:
	return ClassDB.class_exists("FiltroRuido")


func set_sin_ruido(valor: bool) -> void:
	sin_ruido = valor
	_preparar_filtro()
	_guardar()


func _preparar_filtro() -> void:
	_filtro = ClassDB.instantiate("FiltroRuido") if sin_ruido and hay_filtro() else null


## ¿Está soplando el micrófono? (velitas, humo de la parrilla). Mira lo que entra sin filtrar.
func soplando() -> bool:
	return _puede_mandar and _nivel_crudo > 0.25


func set_tecla_ptt(tecla: int) -> void:
	tecla_ptt = tecla
	_guardar()
	estado_cambio.emit()


## ¿Ahora mismo te puede escuchar alguien? (micrófono prendido, sin mute y con la tecla si es push to talk).
## Muerto también hablás, pero solo con los otros muertos.
func puede_hablar() -> bool:
	if not activo or not abierto or (preso and not muerto):
		return false
	if push_to_talk and (not Input.is_key_pressed(tecla_ptt) or _escribiendo_chat()):
		return false
	return true


## Mientras escribís en el chat, apretar la tecla de push to talk es una letra, no hablar.
func _escribiendo_chat() -> bool:
	var m = Juego.mesa
	return m != null and m.chat != null and m.chat.escribiendo


## Cuánto abre la boca tu personaje: nada si estás muteado, muerto o no te escuchan.
func nivel_boca() -> float:
	return nivel if puede_hablar() and not muerto else 0.0


func set_activo(valor: bool) -> void:
	activo = valor
	_guardar()
	if valor:
		encender()
	else:
		apagar()
	estado_cambio.emit()


func set_abierto(valor: bool) -> void:
	abierto = valor
	_guardar()
	estado_cambio.emit()


func alternar_mute() -> void:
	set_abierto(not abierto)


func _guardar() -> void:
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	cfg.set_value("audio", "micro", activo)
	cfg.set_value("audio", "micro_abierto", abierto)
	cfg.set_value("audio", "push_to_talk", push_to_talk)
	cfg.set_value("audio", "tecla_ptt", tecla_ptt)
	cfg.set_value("audio", "ganancia", ganancia)
	cfg.set_value("audio", "sin_ruido", sin_ruido)
	cfg.save(RUTA_CFG)


## Lee el micrófono directo del driver. (AudioStreamMicrophone lee siempre 50 ms atrás de lo que se
## graba: si el micrófono va apenas más lento que los parlantes, lo alcanza, mezcla audio viejo
## con nuevo y petardea.)
func encender() -> void:
	if _grabando:
		return
	_grabando = AudioServer.set_input_device_active(true) == OK
	_tam_entrada = AudioServer.get_input_buffer_length_frames()


func apagar() -> void:
	if _grabando:
		AudioServer.set_input_device_active(false)
	_grabando = false
	hablando = false
	_puede_mandar = false


## Lo que entró por el micrófono desde la última vez.
func _leer_entrada() -> PackedVector2Array:
	if AudioServer.get_input_buffer_length_frames() != _tam_entrada:   # cambió el dispositivo
		AudioServer.set_input_device_active(false)
		_grabando = false
		encender()
		return PackedVector2Array()
	var n := AudioServer.get_input_frames_available()
	if n <= 0:
		return PackedVector2Array()
	var buf := AudioServer.get_input_frames(n)
	var tope := int(AudioServer.get_input_mix_rate() * 0.4)
	return buf.slice(n - tope) if n > tope else buf   # tras un tirón, lo viejo no se manda


func _process(delta: float) -> void:
	if _eco_cola:
		_eco_cola.actualizar(delta)
	for v in _voces_muertos.values():
		v[1].actualizar(delta)
	satura = maxf(satura - delta, 0.0)
	if not _grabando:
		nivel = move_toward(nivel, 0.0, delta * 4.0)
		_nivel_crudo = nivel
		return
	var buf := _leer_entrada()
	var frames := buf.size()
	if frames <= 0:
		return
	var frecuencia := AudioServer.get_input_mix_rate()
	var suma := 0.0
	var topes := 0
	for f in buf:
		suma += f.x * f.x
		if absf(f.x) > 0.985:
			topes += 1
	if topes > 8:
		satura = 2.0
	_nivel_crudo = _seguir_nivel(_nivel_crudo, suma, frames)
	if _filtro:
		# De acá en más (boca, si estás hablando, lo que se manda) todo usa la voz ya limpia.
		# Sale de a 10 ms: en algún cuadro puede no salir nada.
		buf = _filtro.limpiar(buf, frecuencia)
		frecuencia = 48000.0
		suma = 0.0
		for f in buf:
			suma += f.x * f.x
		if not buf.is_empty():
			nivel = _seguir_nivel(nivel, suma, buf.size())
	else:
		nivel = _nivel_crudo

	# ¿Susurro? (mientras mantenés la tecla, nadie más te escucha)
	_actualizar_susurro()
	# ¿Mando voz?
	_sosten = SOSTEN_HABLA if nivel > UMBRAL_HABLA else maxf(_sosten - delta, 0.0)
	var puede := puede_hablar() or (susurro_a != 0 and activo and abierto and not muerto and not preso)
	_puede_mandar = puede and Red.en_partida() and Red.jugadores.size() + Red.mirones.size() > 1
	var mandar := _puede_mandar and _sosten > 0.0
	if mandar != hablando:
		hablando = mandar
		estado_cambio.emit()
	var probar := eco and _sosten > 0.0
	if not mandar and not probar:
		_pendiente.clear()
		return
	# Bajar a 16 kHz (promedio exacto, también si la entrada no es múltiplo) y juntar paquetes de 20 ms
	var paso := maxf(frecuencia / float(FRECUENCIA_VOZ), 1.0)
	for f in buf:
		var x := (f.x + f.y) * 0.5
		if _acum + 1.0 < paso:
			_acum += 1.0
			_suma += x
		else:
			var parte := paso - _acum
			_pendiente.append((_suma + x * parte) / paso)
			_acum = 1.0 - parte
			_suma = x * _acum
	while _pendiente.size() >= TAM_PAQUETE:
		var bytes := _comprimir(_pendiente.slice(0, TAM_PAQUETE))
		_pendiente = _pendiente.slice(TAM_PAQUETE)
		if mandar:
			if muerto:
				Red.enviar_voz_muertos(bytes)
			elif susurro_a != 0:
				Red.enviar_susurro(susurro_a, bytes)
			else:
				Red.enviar_voz(bytes)
		if probar:
			_eco_empujar(bytes)


## Nivel de 0 a 1, suavizado: sube rápido y baja de a poco.
func _seguir_nivel(antes: float, suma: float, n: int) -> float:
	var rms := sqrt(suma / float(n)) * ganancia
	var obj := clampf(remap(linear_to_db(maxf(rms, 0.00001)), -48.0, -18.0, 0.0, 1.0), 0.0, 1.0)
	return lerpf(antes, obj, 0.6 if obj > antes else 0.25)


## Arma un paquete: número (para saber si se perdió alguno) + la voz comprimida.
## Si va a pasarse del máximo baja el volumen de a poco en vez de cortar los picos (eso petardea).
func _comprimir(voz: PackedFloat32Array) -> PackedByteArray:
	var k := 1.4 * ganancia
	var pico := 0.0
	for x in voz:
		pico = maxf(pico, absf(x) * k)
	var meta := minf(TECHO / maxf(pico, 0.0001), 1.0)
	if meta > _gan_lim:
		meta = minf(meta, _gan_lim + 0.05)     # vuelve de a poco (unos 0,4 s)
	var bytes := PackedByteArray()
	bytes.resize(TAM_PAQUETE + 1)
	bytes[0] = _sec
	_sec = (_sec + 1) % 256
	for i in TAM_PAQUETE:
		var g := lerpf(_gan_lim, meta, minf(float(i) / 32.0, 1.0))
		bytes[i + 1] = _ulaw(voz[i] * k * g)
	_gan_lim = meta
	return bytes


func _descomprimir(bytes: PackedByteArray, k: float = 1.0) -> PackedVector2Array:
	var frames := PackedVector2Array()
	frames.resize(maxi(bytes.size() - 1, 0))
	for i in frames.size():
		var v := _ulaw_dec[bytes[i + 1]] * k
		frames[i] = Vector2(v, v)
	return frames


## Prueba de micrófono: te devuelve tu voz tal cual les llega a los demás
## (con la misma compresión y el mismo corte cuando no hablás). Con auriculares.
func set_eco(valor: bool) -> void:
	eco = valor
	if eco and _eco_player == null:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = FRECUENCIA_VOZ
		gen.buffer_length = 0.5
		_eco_player = AudioStreamPlayer.new()
		_eco_player.stream = gen
		_eco_player.bus = BUS_VOCES
		add_child(_eco_player)
		_eco_player.play()
		_eco_cola = VozCola.new(_eco_player.get_stream_playback(), FRECUENCIA_VOZ)
	elif not eco and _eco_player != null:
		_eco_player.queue_free()
		_eco_player = null
		_eco_cola = null


func _eco_empujar(bytes: PackedByteArray) -> void:
	if _eco_cola:
		_eco_cola.empujar(_descomprimir(bytes))


func _actualizar_susurro() -> void:
	var quiere := Input.is_key_pressed(tecla_susurro) and Red.en_partida() and not muerto and not _escribiendo_chat() \
		and DisplayServer.window_is_focused() and not _escribiendo()
	var mesa = Juego.mesa
	if quiere and susurro_a == 0 and mesa and mesa.has_method("vecino_mirado"):
		var a: int = mesa.vecino_mirado()
		if a != 0:
			susurro_a = a
			Red.avisar_susurro(a)
	elif not quiere and susurro_a != 0:
		susurro_a = 0
		Red.avisar_susurro(0)


## ¿Estás escribiendo un número o un nombre? (así la B de "Bardo" no te hace susurrar)
func _escribiendo() -> bool:
	var mesa = Juego.mesa
	if mesa == null or mesa.minijuego == null:
		return false
	return bool(mesa.minijuego.get("_escribiendo")) if "_escribiendo" in mesa.minijuego else false


## Todos: alguien empezó o dejó de susurrar.
func set_susurro(id: int, a: int) -> void:
	if a == 0:
		susurrando.erase(id)
	else:
		susurrando[id] = a
	if Juego.mesa and Juego.mesa.has_method("actualizar_susurros"):
		Juego.mesa.actualizar_susurros()


## Llega un susurro: suena desde la cabeza del que te habla, la boca apenas se mueve.
func recibir_susurro(id: int, bytes: PackedByteArray) -> void:
	recibir_voz(id, bytes, 0.35)


## En cana: te mutea (y te lo avisa el ícono del micrófono).
func set_preso(si: bool) -> void:
	if preso != si:
		preso = si
		estado_cambio.emit()


## ¿Está hablando ahora? Para la policía: cuenta la voz que de verdad sale (paquetes que llegan),
## no lo que se mueve la boca. Para uno mismo, si está mandando voz a todos.
func esta_hablando(id: int) -> bool:
	if id == Red.mi_id():
		return hablando and susurro_a == 0 and nivel > UMBRAL_HABLA
	return Time.get_ticks_msec() / 1000.0 - float(_ultima_voz.get(id, -10.0)) < 0.12


## Llega un paquete de voz de otro jugador.
func recibir_voz(id: int, bytes: PackedByteArray, boca_k: float = 1.0) -> void:
	var mesa = Juego.mesa
	if mesa == null or bytes.size() < 2:
		return
	var p = mesa.personaje_de(redireccion.get(id, id))
	if p == null:
		return
	var perdidos := _faltan(id, bytes)
	if perdidos < 0:
		return
	var boca := _medir(id, bytes)
	if boca_k >= 1.0 and boca > 0.08:   # voz de verdad (no el silencio del final de cada frase)
		_ultima_voz[id] = _ahora()
	p.empujar_voz(_descomprimir(bytes, float(atenuar.get(id, 1.0))), boca * boca_k, perdidos)


## Habla un muerto (o alguien que mira de afuera): lo escuchan solo los que están igual que él.
## No sale de ningún personaje: explotó, o nunca tuvo silla. Suena parejo, sin venir de un costado.
func recibir_voz_muerto(id: int, bytes: PackedByteArray) -> void:
	if not muerto or bytes.size() < 2:
		return
	var perdidos := _faltan(id, bytes)
	if perdidos < 0:
		return
	_medir(id, bytes)
	if not _voces_muertos.has(id):
		preparar_voz(id, Red.nombre_de(id))
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = FRECUENCIA_VOZ
		gen.buffer_length = 0.5
		var pl := AudioStreamPlayer.new()
		pl.stream = gen
		pl.bus = bus_jugador(id)
		pl.volume_db = VOL_MUERTOS_DB
		add_child(pl)
		pl.play()
		_voces_muertos[id] = [pl, VozCola.new(pl.get_stream_playback(), FRECUENCIA_VOZ)]
	_voces_muertos[id][1].empujar(_descomprimir(bytes), perdidos)


func _callar_muerto(id: int) -> void:
	if _voces_muertos.has(id):
		_voces_muertos[id][0].queue_free()
		_voces_muertos.erase(id)


## Se fue de la sala.
func olvidar(id: int) -> void:
	_callar_muerto(id)
	_nivel_de.erase(id)


func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


## Los paquetes vienen numerados: cuántos se perdieron antes de este,
## o -1 si llegó tarde (ya sonó el siguiente) y hay que tirarlo.
func _faltan(id: int, bytes: PackedByteArray) -> int:
	var ahora := _ahora()
	var perdidos := 0
	var antes: Array = _sec_de.get(id, [0, -10.0])
	if ahora - float(antes[1]) < 0.3:
		var salto := posmod(bytes[0] - int(antes[0]), 256)
		if salto == 0 or salto > 200:
			return -1
		perdidos = salto - 1
	_sec_de[id] = [bytes[0], ahora]
	return perdidos


## Cuán fuerte viene hablando en este paquete (0 a 1).
func _medir(id: int, bytes: PackedByteArray) -> float:
	var suma := 0.0
	for i in range(1, bytes.size()):
		var v := _ulaw_dec[bytes[i]]
		suma += v * v
	var rms := sqrt(suma / float(bytes.size() - 1))
	var n := clampf(remap(linear_to_db(maxf(rms, 0.00001)), -40.0, -12.0, 0.0, 1.0), 0.0, 1.0)
	_nivel_de[id] = [n, _ahora()]
	return n


## ¿Se lo está escuchando ahora? (los volúmenes marcan quién habla, para saber a quién tocar)
func suena(id: int) -> bool:
	var n: Array = _nivel_de.get(id, [0.0, -10.0])
	return float(n[0]) > 0.08 and _ahora() - float(n[1]) < 0.25


func _ulaw(x: float) -> int:
	var s := 128 if x < 0.0 else 0
	var a := minf(absf(x), 1.0)
	var y := log(1.0 + 255.0 * a) / log(256.0)
	return s | int(y * 127.0)
