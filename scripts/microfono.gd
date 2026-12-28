extends Node
## Micro: el chat de voz del juego.
## - Lee tu micrófono, calcula el volumen (mueve la boca de tu personaje).
## - Si el micrófono está abierto y estás hablando, manda tu voz a los demás
##   (16 kHz, comprimida a 8 bits μ-law: ~16 KB/s mientras hablás, nada en silencio).
## - La voz que llega suena desde la cabeza del personaje de cada uno (audio 3D).
## Usá auriculares para que no se acople.

const FRECUENCIA_VOZ := 16000
const BUS := "Microfono"
const BUS_VOCES := "Voces"
const RUTA_CFG := "user://config.cfg"
const UMBRAL_HABLA := 0.12      ## nivel (0..1) a partir del cual se considera que hablás
const SOSTEN_HABLA := 0.35      ## segundos que sigue mandando después de que dejás de hablar
const TAM_PAQUETE := 320        ## muestras por paquete (20 ms a 16 kHz)

signal estado_cambio

var activo := true          ## micrófono encendido (para la boca)
var push_to_talk := false   ## solo manda voz mientras apretás la tecla
var tecla_ptt: int = KEY_V
var muerto := false         ## en el juego: los muertos no hablan (solo escuchan)
var preso := false          ## en cana (policía): nadie te escucha hasta que pierdas tu turno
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

var _captura: AudioEffectCapture = null
var _player: AudioStreamPlayer = null
var _paso := 3.0            ## muestras de entrada por muestra de salida
var _acum := 0.0
var _suma := 0.0
var _cuenta := 0
var _pendiente := PackedFloat32Array()
var _sosten := 0.0
var _ulaw_dec := PackedFloat32Array()
var eco := false            ## prueba del lobby: te escuchás como te escuchan los demás
var _eco_player: AudioStreamPlayer = null
var _eco_pb: AudioStreamGeneratorPlayback = null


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


## Muerto: deja de hablar recién cuando revienta (mientras se infla se lo sigue escuchando).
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
	var tono := AudioEffectPitchShift.new()
	tono.pitch_scale = 1.0
	tono.oversampling = 4
	AudioServer.add_bus_effect(idx, tono)
	AudioServer.set_bus_effect_enabled(idx, 0, false)
	return nombre


## Tono de la voz de un jugador (1 = normal, 2 = una octava arriba, 0.6 = grave).
func set_tono(id: int, tono: float) -> void:
	var idx := AudioServer.get_bus_index(bus_jugador(id))
	var ef := AudioServer.get_bus_effect(idx, 0) as AudioEffectPitchShift
	if ef == null:
		return
	var activo_ := absf(tono - 1.0) > 0.01
	if activo_:
		ef.pitch_scale = clampf(tono, 0.5, 2.5)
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


func volumen_jugador(nombre_jugador: String) -> float:
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	return float(cfg.get_value("volumen_jugador", nombre_jugador, 1.0))


func set_push_to_talk(valor: bool) -> void:
	push_to_talk = valor
	_guardar()
	estado_cambio.emit()


func set_tecla_ptt(tecla: int) -> void:
	tecla_ptt = tecla
	_guardar()
	estado_cambio.emit()


## ¿Ahora mismo te pueden escuchar? (micrófono prendido, sin mute, vivo y con la tecla si es push to talk)
func puede_hablar() -> bool:
	if not activo or not abierto or muerto or preso:
		return false
	if push_to_talk and (not Input.is_key_pressed(tecla_ptt) or _escribiendo_chat()):
		return false
	return true


## Mientras escribís en el chat, apretar la tecla de push to talk es una letra, no hablar.
func _escribiendo_chat() -> bool:
	var m = Juego.mesa
	return m != null and m.chat != null and m.chat.escribiendo


## Cuánto abre la boca tu personaje: nada si estás muteado o no te escuchan.
func nivel_boca() -> float:
	return nivel if puede_hablar() else 0.0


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
	cfg.save(RUTA_CFG)


func encender() -> void:
	if _player != null:
		return
	var idx := AudioServer.get_bus_index(BUS)
	if idx < 0:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, BUS)
		_captura = AudioEffectCapture.new()
		_captura.buffer_length = 0.5
		AudioServer.add_bus_effect(idx, _captura)
		AudioServer.set_bus_volume_db(idx, -80.0)  # no queremos escucharnos a nosotros mismos
	else:
		_captura = AudioServer.get_bus_effect(idx, 0) as AudioEffectCapture
	_paso = AudioServer.get_mix_rate() / float(FRECUENCIA_VOZ)
	_player = AudioStreamPlayer.new()
	_player.stream = AudioStreamMicrophone.new()
	_player.bus = BUS
	add_child(_player)
	_player.play()


func apagar() -> void:
	if _player:
		_player.stop()
		_player.queue_free()
		_player = null
	if _captura:
		_captura.clear_buffer()
	hablando = false


func _process(delta: float) -> void:
	if _player == null or _captura == null:
		nivel = move_toward(nivel, 0.0, delta * 4.0)
		return
	var frames := _captura.get_frames_available()
	if frames <= 0:
		return
	var buf := _captura.get_buffer(frames)
	var suma := 0.0
	for f in buf:
		suma += f.x * f.x
	var rms := sqrt(suma / float(frames)) * ganancia
	var obj := clampf(remap(linear_to_db(maxf(rms, 0.00001)), -48.0, -18.0, 0.0, 1.0), 0.0, 1.0)
	nivel = lerpf(nivel, obj, 0.6 if obj > nivel else 0.25)

	# ¿Susurro? (mientras mantenés la tecla, nadie más te escucha)
	_actualizar_susurro()
	# ¿Mando voz?
	_sosten = SOSTEN_HABLA if nivel > UMBRAL_HABLA else maxf(_sosten - delta, 0.0)
	var puede := puede_hablar() or (susurro_a != 0 and activo and abierto and not muerto and not preso)
	var mandar := puede and _sosten > 0.0 and Red.en_partida() and Red.jugadores.size() > 1
	if mandar != hablando:
		hablando = mandar
		estado_cambio.emit()
	var probar := eco and _sosten > 0.0
	if not mandar and not probar:
		_pendiente.clear()
		return
	# Bajar a 16 kHz (promediando) y juntar en paquetes de 20 ms
	for f in buf:
		_suma += (f.x + f.y) * 0.5
		_cuenta += 1
		_acum += 1.0
		if _acum >= _paso:
			_acum -= _paso
			_pendiente.append(_suma / float(_cuenta))
			_suma = 0.0
			_cuenta = 0
	while _pendiente.size() >= TAM_PAQUETE:
		var bytes := PackedByteArray()
		bytes.resize(TAM_PAQUETE)
		for i in TAM_PAQUETE:
			bytes[i] = _ulaw(_pendiente[i] * 1.4 * ganancia)
		_pendiente = _pendiente.slice(TAM_PAQUETE)
		if mandar:
			if susurro_a != 0:
				Red.enviar_susurro(susurro_a, bytes)
			else:
				Red.enviar_voz(bytes)
		if probar:
			_eco_empujar(bytes)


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
		_eco_pb = _eco_player.get_stream_playback() as AudioStreamGeneratorPlayback
	elif not eco and _eco_player != null:
		_eco_player.queue_free()
		_eco_player = null
		_eco_pb = null


func _eco_empujar(bytes: PackedByteArray) -> void:
	if _eco_pb == null or _eco_pb.get_frames_available() < bytes.size():
		return
	var frames := PackedVector2Array()
	frames.resize(bytes.size())
	for i in bytes.size():
		var v := _ulaw_dec[bytes[i]]
		frames[i] = Vector2(v, v)
	_eco_pb.push_buffer(frames)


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
	if mesa == null:
		return
	var p = mesa.personaje_de(redireccion.get(id, id))
	if p == null:
		return
	var frames := PackedVector2Array()
	frames.resize(bytes.size())
	var suma := 0.0
	var k := float(atenuar.get(id, 1.0))
	for i in bytes.size():
		var v := _ulaw_dec[bytes[i]]
		frames[i] = Vector2(v, v) * k
		suma += v * v
	var rms := sqrt(suma / maxf(float(bytes.size()), 1.0))
	var boca := clampf(remap(linear_to_db(maxf(rms, 0.00001)), -40.0, -12.0, 0.0, 1.0), 0.0, 1.0)
	if boca_k >= 1.0 and boca > 0.08:   # voz de verdad (no el silencio del final de cada frase)
		_ultima_voz[id] = Time.get_ticks_msec() / 1000.0
	p.empujar_voz(frames, boca * boca_k)


func _ulaw(x: float) -> int:
	var s := 128 if x < 0.0 else 0
	var a := minf(absf(x), 1.0)
	var y := log(1.0 + 255.0 * a) / log(256.0)
	return s | int(y * 127.0)
