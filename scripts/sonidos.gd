extends Node
## Sonidos del juego, sintetizados por código (no hacen falta archivos de audio).
## Uso: Sonidos.tocar("acierto")

const MEZCLA := 22050

var _sonidos: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_sonidos["turno"] = _notas([[660.0, 0.09], [880.0, 0.16]], 0.35)
	_sonidos["mi_turno"] = _notas([[523.0, 0.1], [659.0, 0.1], [784.0, 0.1], [1046.0, 0.25]], 0.4)
	_sonidos["acierto"] = _notas([[784.0, 0.08], [988.0, 0.08], [1175.0, 0.08], [1568.0, 0.4]], 0.45)
	_sonidos["error"] = _bocina(140.0, 0.45)
	_sonidos["tic"] = _notas([[1400.0, 0.03]], 0.25)
	_sonidos["pasar"] = _notas([[440.0, 0.08], [330.0, 0.14]], 0.3)
	_sonidos["fin"] = _notas([[523.0, 0.15], [523.0, 0.15], [784.0, 0.5]], 0.4)
	_sonidos["click"] = _notas([[1000.0, 0.015]], 0.2)


func tocar(nombre: String, volumen_db: float = 0.0) -> void:
	if not _sonidos.has(nombre):
		return
	for p in _players:
		if not p.playing:
			p.stream = _sonidos[nombre]
			p.volume_db = volumen_db
			p.play()
			return


## Secuencia de notas tipo campanita: [[frecuencia, duración], ...]
func _notas(notas: Array, volumen: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	for n in notas:
		var f: float = n[0]
		var dur: float = n[1]
		var muestras := int(dur * MEZCLA)
		for i in muestras:
			var t := float(i) / MEZCLA
			var env := minf(t * 200.0, 1.0) * exp(-t * 6.0 / maxf(dur, 0.05))
			var v := (sin(TAU * f * t) * 0.7 + sin(TAU * f * 2.0 * t) * 0.2 + sin(TAU * f * 3.0 * t) * 0.1) * env * volumen
			_agregar(datos, v)
	return _wav(datos)


## Bocina de "error" (onda cuadrada grave con vibrato).
func _bocina(f: float, dur: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var muestras := int(dur * MEZCLA)
	var fase := 0.0
	for i in muestras:
		var t := float(i) / MEZCLA
		fase += (f + sin(t * 40.0) * 6.0) / MEZCLA
		var cuadrada := 1.0 if fmod(fase, 1.0) < 0.5 else -1.0
		var env := minf(t * 100.0, 1.0) * minf((dur - t) * 20.0, 1.0)
		_agregar(datos, cuadrada * env * 0.18)
	return _wav(datos)


func _agregar(datos: PackedByteArray, v: float) -> void:
	var s := int(clampf(v, -1.0, 1.0) * 32767.0)
	datos.append(s & 0xFF)
	datos.append((s >> 8) & 0xFF)


func _wav(datos: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MEZCLA
	w.stereo = false
	w.data = datos
	return w
