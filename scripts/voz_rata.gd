class_name VozRata
extends Node
## La voz de la rata vendedora (pelu, 2026-12-29: la única del juego que habla, y la graba él).
## Las frases están en datos/audio/rata/: un .ogg por frase y frases.json, que dice de qué momento es
## cada una, cuánto dura y cuánto se abre la boca (30 valores por segundo). Lo arma procesar.py.
## El host elige la frase y todos tocan la misma a la vez. Si no hay frases, no pasa nada: suenan
## los "hum" de siempre.

const CARPETA := "res://datos/audio/rata/"
const LISTA := CARPETA + "frases.json"
const BOCA_FPS := 30.0

## Momentos con frases grabadas: mesa (lo primero que dice al llegar a la mesa), ofrece, no (cuando le
## decís que no) y ofendida (cuando se va). Si algún día se graban, también entiende: llega (en la
## puerta), no1 y no2 (para cada "no"), tarda (si no le contestás) y yendo (caminando a la puerta).
## Mientras no estén, esos momentos usan las frases de acá:
const EN_LUGAR_DE := {"no1": ["no"], "no2": ["no"], "tarda": ["mesa", "ofrece"], "yendo": ["ofendida"]}

## Su propio canal: con limitador (se puede subir sin que rompa) y bajando un poco la charla mientras habla.
const BUS := "Rata"

static var _frases: Dictionary = {}       ## clave -> {momento, dur, boca}
static var _leido := false

var _mazos: Dictionary = {}               ## host: momento -> frases que faltan salir
var _ultima: Dictionary = {}              ## host: momento -> la última que salió
var _dicha := ""                          ## host: la última que salió, de cualquier momento

var _rata: Node3D
var _mallas: Array = []                   ## [malla, índice de jaw_open]
var _hueso: BoneAttachment3D
var _altavoz: AudioStreamPlayer3D
var _clave := ""
var _boca := 0.0


static func frases() -> Dictionary:
	if not _leido:
		_leido = true
		if ResourceLoader.exists(LISTA):
			var j := load(LISTA) as JSON
			if j and j.data is Dictionary:
				for clave in j.data:
					if ResourceLoader.exists(CARPETA + str(clave) + ".ogg"):
						_frases[clave] = j.data[clave]
	return _frases


static func duracion(clave: String) -> float:
	return float(frases().get(clave, {}).get("dur", 0.0))


## Host: una frase al azar del momento. Salen todas antes de repetir, y nunca la misma dos veces seguidas.
func elegir(momento: String) -> String:
	var de: Array = [momento]
	if EN_LUGAR_DE.has(momento) and _del_momento([momento]).is_empty():
		de = EN_LUGAR_DE[momento]
	var cual: String = "+".join(de)
	var mazo: Array = _mazos.get(cual, [])
	if mazo.is_empty():
		mazo = _del_momento(de)
		mazo.shuffle()
	if mazo.is_empty():
		return ""
	# Sale la última del mazo; si es la que se acaba de escuchar, va otra antes.
	var i := mazo.size() - 1
	while i > 0 and (mazo[i] == _ultima.get(cual, "") or mazo[i] == _dicha):
		i -= 1
	var elegida: String = mazo[i]
	mazo.remove_at(i)
	_mazos[cual] = mazo
	_ultima[cual] = elegida
	_dicha = elegida
	return elegida


func _del_momento(momentos: Array) -> Array:
	var r: Array = []
	for clave in frases():
		if momentos.has(frases()[clave].get("momento", "")):
			r.append(clave)
	return r


## Le cuelga la voz a la boca de una rata recién creada.
func poner_en(rata: Node3D) -> void:
	_rata = rata
	_clave = ""
	_boca = 0.0
	_mallas.clear()
	for m in rata.find_children("*", "MeshInstance3D", true, false):
		var i: int = m.find_blend_shape_by_name("jaw_open")
		if i >= 0:
			_mallas.append([m, i])
	_altavoz = AudioStreamPlayer3D.new()
	_altavoz.bus = _canal()
	_bajar_charla(true)
	var esq: Skeleton3D = rata.find_child("Skeleton3D", true, false)
	if esq and esq.find_bone("head") >= 0:
		_hueso = BoneAttachment3D.new()
		_hueso.bone_name = "head"
		esq.add_child(_hueso)
		_hueso.add_child(_altavoz)
	else:
		rata.add_child(_altavoz)
	acercar(false, false, 0)


static func _canal() -> String:
	if AudioServer.get_bus_index(BUS) < 0:
		var i := AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, Micro.BUS_EFECTOS)   # le sigue haciendo caso al volumen de Efectos
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		lim.release = 0.1
		AudioServer.add_bus_effect(i, lim)
	return BUS


## Mientras la rata habla, las voces de los demás bajan unos 6 dB y vuelven solas cuando se calla
## (pelu, 2026-12-30: apenas se la escuchaba con gente hablando). Se saca cuando se va.
var _tapa: AudioEffectCompressor


func _bajar_charla(si: bool) -> void:
	var voces := AudioServer.get_bus_index(Micro.BUS_VOCES)
	if voces < 0:
		return
	if si and _tapa == null and Micro.volumen(Micro.BUS_EFECTOS) > 0.05:
		_tapa = AudioEffectCompressor.new()
		_tapa.sidechain = BUS
		_tapa.threshold = -30.0
		_tapa.ratio = 1.2                 # el de Godot aprieta el doble: medido, son 6 dB
		_tapa.attack_us = 2000.0
		_tapa.release_ms = 350.0
		AudioServer.add_bus_effect(voces, _tapa)
	elif not si and _tapa != null:
		for i in AudioServer.get_bus_effect_count(voces):
			if AudioServer.get_bus_effect(voces, i) == _tapa:
				AudioServer.remove_bus_effect(voces, i)
				break
		_tapa = null


func _exit_tree() -> void:
	_bajar_charla(false)


## Qué tan pesada se escucha en esta compu. Mientras camina suena igual para todos, desde donde esté.
## Arriba de la mesa, al que le toca le habla en la oreja (más fuerte con cada "no") y al resto
## le llega un poco más bajo, pero siempre por arriba de la charla.
func acercar(en_la_mesa: bool, me_toca: bool, noes: int) -> void:
	if not is_instance_valid(_altavoz):
		return
	if en_la_mesa and me_toca:
		_altavoz.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		_altavoz.attenuation_filter_cutoff_hz = 20500.0
		_altavoz.volume_db = 3.0 + noes
		_altavoz.max_db = 6.0
		_altavoz.panning_strength = 2.0   # al negar con la cabeza, la voz pasa de una oreja a la otra
	else:
		_altavoz.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_altavoz.attenuation_filter_cutoff_hz = 7000.0
		_altavoz.unit_size = 2.0
		_altavoz.volume_db = 3.0
		_altavoz.max_db = 0.0 if en_la_mesa else 1.0
		_altavoz.panning_strength = 1.0


## Todos: toca la frase. Si estaba diciendo otra, se corta sola.
func decir(clave: String) -> void:
	if not is_instance_valid(_altavoz) or not frases().has(clave):
		return
	_clave = clave
	_altavoz.stream = load(CARPETA + clave + ".ogg")
	_altavoz.play()


func hablando() -> bool:
	return is_instance_valid(_altavoz) and _altavoz.playing


func _process(delta: float) -> void:
	if not is_instance_valid(_rata):
		_bajar_charla(false)
		return
	if _mallas.is_empty():
		return
	var quiere := 0.0
	if hablando():
		var boca: Array = _frases[_clave].get("boca", [])
		var i := int((_altavoz.get_playback_position() + AudioServer.get_time_since_last_mix()) * BOCA_FPS)
		if i >= 0 and i < boca.size():
			quiere = float(boca[i])
	elif _boca == 0.0:
		return
	_boca = move_toward(lerpf(_boca, quiere, minf(delta * 28.0, 1.0)), quiere, delta)
	for m in _mallas:
		if is_instance_valid(m[0]):
			m[0].set_blend_shape_value(m[1], _boca)
