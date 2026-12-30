class_name VozCola
extends RefCounted
## Cola de reproducción de la voz de un jugador.
## Los paquetes no llegan parejos (internet, PC lenta): si se tocan apenas llegan, cada demora es
## un corte que suena a petardeo. Acá se deja un colchón antes de cada frase, que crece solo si la
## conexión de ese jugador es mala, y los cortes que igual queden se hacen con fundido.

const MARGEN_MIN := 0.06        ## colchón inicial (segundos)
const MARGEN_MAX := 0.24
const SOBRA_MAX := 0.16         ## más que margen + esto en la cola = va muy atrasado: se adelanta
const FUNDIDO := 48             ## muestras del fundido (3 ms a 16 kHz)
const RELLENO := 320            ## muestras para tapar un hueco (20 ms)

var margen := MARGEN_MIN
var cortes := 0                 ## huecos en medio de una frase (para las pruebas)

var _pb: AudioStreamGeneratorPlayback
var _sr: float
var _capacidad := 0
var _ultimo := PackedVector2Array()   ## último paquete tocado
var _t_ultimo := -10.0                ## cuándo llegó
var _t_corte := 0.0                   ## último hueco (para ir achicando el margen)
var _sonando := false
var _saltar := false


func _init(pb: AudioStreamGeneratorPlayback, frecuencia: float) -> void:
	_pb = pb
	_sr = frecuencia
	_capacidad = pb.get_frames_available()   # recién creado: está vacío


func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


## Muestras esperando a sonar.
func en_cola() -> int:
	return maxi(_capacidad - _pb.get_frames_available(), 0)


## Llega un paquete. perdidos: cuántos se perdieron justo antes de este.
func empujar(frames: PackedVector2Array, perdidos: int = 0) -> void:
	if frames.is_empty():
		return
	var ahora := _ahora()
	var pausa := ahora - _t_ultimo
	_t_ultimo = ahora
	if _sonando and en_cola() == 0:
		_sonando = false               # se vació sin que cerrar() llegara a tiempo
	if not _sonando:
		if pausa < 0.3:                # en medio de una frase: la conexión necesita más colchón
			cortes += 1
			_t_corte = ahora
			margen = minf(maxf(margen + 0.02, pausa + 0.02), MARGEN_MAX)
		var silencio := PackedVector2Array()
		silencio.resize(maxi(int(margen * _sr) - en_cola(), 0))
		_pb.push_buffer(silencio)
		_fundir(frames)
		_sonando = true
	else:
		if ahora - _t_corte > 20.0 and margen > MARGEN_MIN:
			margen = maxf(margen - 0.01, MARGEN_MIN)
			_t_corte = ahora
		if perdidos > 0 and _ultimo.size() == frames.size():
			_pb.push_buffer(_repetir(perdidos, frames))
	if en_cola() > int((margen + SOBRA_MAX) * _sr) and _ultimo.size() == frames.size():
		# Muy atrasado: este paquete no se toca; el que sigue entra pegado con un fundido
		_saltar = true
		return
	if _saltar:
		_saltar = false
		_empalmar(frames)
	_pb.push_buffer(frames)
	_ultimo = frames



## Cada frame: si la cola está por vaciarse y no llegó nada, cierra con un fundido (sin chasquido).
func actualizar(delta: float) -> void:
	if not _sonando or _ultimo.is_empty():
		return
	if en_cola() > int((delta * 1.5 + 0.02) * _sr) or _ahora() - _t_ultimo < 0.03:
		return
	var cola := _espejo(_ultimo, RELLENO)
	for i in cola.size():
		cola[i] *= 1.0 - float(i + 1) / float(cola.size())
	_pb.push_buffer(cola)
	_sonando = false


## Lo último que sonó, al revés: sigue desde la misma muestra, así no hay salto.
static func _espejo(de: PackedVector2Array, n: int) -> PackedVector2Array:
	var r := PackedVector2Array()
	r.resize(n)
	var tam := de.size()
	for i in n:
		var j := i % (2 * tam)
		r[i] = de[tam - 1 - j] if j < tam else de[j - tam]
	return r


## Tapa paquetes perdidos con lo último que sonó, bajando, y lo une con el que llegó.
func _repetir(perdidos: int, siguiente: PackedVector2Array) -> PackedVector2Array:
	var r := _espejo(_ultimo, mini(perdidos, 3) * _ultimo.size())
	var n := r.size()
	for i in n:
		r[i] *= 1.0 - 0.6 * float(i) / float(n)
	for i in FUNDIDO:
		var k := float(i + 1) / float(FUNDIDO)
		r[n - FUNDIDO + i] = r[n - FUNDIDO + i].lerp(siguiente[FUNDIDO - 1 - i], k)
	return r


## El paquete arranca desde donde terminó lo último que sonó.
func _empalmar(frames: PackedVector2Array) -> void:
	var desde := _espejo(_ultimo, FUNDIDO)
	for i in mini(FUNDIDO, frames.size()):
		frames[i] = desde[i].lerp(frames[i], float(i + 1) / float(FUNDIDO))


static func _fundir(frames: PackedVector2Array) -> void:
	var n := mini(FUNDIDO, frames.size())
	for i in n:
		var k := float(i) / float(n)
		frames[i] *= k
