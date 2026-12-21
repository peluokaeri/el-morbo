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
var muerto := false         ## en el juego: los muertos no hablan (solo escuchan)
var abierto := true         ## los demás te escuchan (M para mutear)
var nivel := 0.0            ## 0..1, suavizado
var hablando := false

var _captura: AudioEffectCapture = null
var _player: AudioStreamPlayer = null
var _paso := 3.0            ## muestras de entrada por muestra de salida
var _acum := 0.0
var _suma := 0.0
var _cuenta := 0
var _pendiente := PackedFloat32Array()
var _sosten := 0.0
var _ulaw_dec := PackedFloat32Array()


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
	var rms := sqrt(suma / float(frames))
	var obj := clampf(remap(linear_to_db(maxf(rms, 0.00001)), -48.0, -18.0, 0.0, 1.0), 0.0, 1.0)
	nivel = lerpf(nivel, obj, 0.6 if obj > nivel else 0.25)

	# ¿Mando voz?
	_sosten = SOSTEN_HABLA if nivel > UMBRAL_HABLA else maxf(_sosten - delta, 0.0)
	var mandar := abierto and not muerto and _sosten > 0.0 and Red.en_partida() and Red.jugadores.size() > 1
	if mandar != hablando:
		hablando = mandar
		estado_cambio.emit()
	if not mandar:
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
			bytes[i] = _ulaw(_pendiente[i] * 1.4)
		_pendiente = _pendiente.slice(TAM_PAQUETE)
		Red.enviar_voz(bytes)


## Llega un paquete de voz de otro jugador.
func recibir_voz(id: int, bytes: PackedByteArray) -> void:
	var mesa = Juego.mesa
	if mesa == null:
		return
	var p = mesa.personaje_de(id)
	if p == null:
		return
	var frames := PackedVector2Array()
	frames.resize(bytes.size())
	var suma := 0.0
	for i in bytes.size():
		var v := _ulaw_dec[bytes[i]]
		frames[i] = Vector2(v, v)
		suma += v * v
	var rms := sqrt(suma / maxf(float(bytes.size()), 1.0))
	var boca := clampf(remap(linear_to_db(maxf(rms, 0.00001)), -40.0, -12.0, 0.0, 1.0), 0.0, 1.0)
	p.empujar_voz(frames, boca)


func _ulaw(x: float) -> int:
	var s := 128 if x < 0.0 else 0
	var a := minf(absf(x), 1.0)
	var y := log(1.0 + 255.0 * a) / log(256.0)
	return s | int(y * 127.0)
