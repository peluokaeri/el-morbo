extends Node
## Micro: lee el volumen de tu micrófono para mover la boca de tu personaje.
## La voz en sí va por Discord; acá solo se mide cuán fuerte hablás (0..1)
## y la mesa se lo manda a los demás junto con hacia dónde mirás.

const BUS := "Microfono"
const RUTA_CFG := "user://config.cfg"

var activo := true
var nivel := 0.0   ## 0..1, suavizado

var _captura: AudioEffectCapture = null
var _player: AudioStreamPlayer = null


func _ready() -> void:
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	activo = cfg.get_value("audio", "boca_con_micro", true)
	if activo:
		encender()


func set_activo(valor: bool) -> void:
	activo = valor
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	cfg.set_value("audio", "boca_con_micro", valor)
	cfg.save(RUTA_CFG)
	if valor:
		encender()
	else:
		apagar()


func encender() -> void:
	if _player != null:
		return
	var idx := AudioServer.get_bus_index(BUS)
	if idx < 0:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, BUS)
		_captura = AudioEffectCapture.new()
		AudioServer.add_bus_effect(idx, _captura)
		AudioServer.set_bus_volume_db(idx, -80.0)  # no queremos escucharnos a nosotros mismos
	else:
		_captura = AudioServer.get_bus_effect(idx, 0) as AudioEffectCapture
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
