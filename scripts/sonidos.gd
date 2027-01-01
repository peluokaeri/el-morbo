extends Node
## Sonidos del juego, sintetizados por código (no hacen falta archivos de audio).
## Uso: Sonidos.tocar("acierto")

const MEZCLA := 22050

var _sonidos: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.bus = "Efectos"   # lo crea Micro (si no existe, cae en Master)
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
	_sonidos["boton"] = _notas([[1800.0, 0.012], [520.0, 0.05], [1046.0, 0.2]], 0.4)
	_sonidos["inflar"] = _inflar(2.4)
	_sonidos["explosion"] = _explosion(1.6)
	_sonidos["risa"] = _risa(7)
	_sonidos["mani_tiro"] = _soplido(0.12, 2400.0)
	_sonidos["mani_pega"] = _boing()
	_sonidos["mani_cae"] = _notas([[2600.0, 0.02], [2200.0, 0.02]], 0.18)
	_sonidos["sorbo"] = _tragos(3)
	_sonidos["vaso"] = _notas([[2900.0, 0.05], [3500.0, 0.25]], 0.18)
	_sonidos["fregar"] = _soplido(0.16, 5200.0)      # esponja contra el plato
	_sonidos["brillo"] = _notas([[2637.0, 0.05], [3520.0, 0.05], [4186.0, 0.3]], 0.16)   # plato limpio
	_sonidos["palanca"] = _bocina(70.0, 0.12)
	_sonidos["jackpot"] = _notas([[784.0, 0.07], [1046.0, 0.07], [1318.0, 0.07], [1568.0, 0.07], [2093.0, 0.45]], 0.42)
	_sonidos["disparo"] = _disparo(1.8)
	_sonidos["martillo"] = _notas([[2400.0, 0.012], [900.0, 0.02], [3100.0, 0.03]], 0.5)
	# Fogueo / tambor vacío: grabación real (CC0, ver datos/audio/licencias). Si falta, el sintetizado.
	var clic = load("res://datos/audio/clic_seco.ogg") if ResourceLoader.exists("res://datos/audio/clic_seco.ogg") else null
	_sonidos["clic_seco"] = clic if clic else _notas([[3800.0, 0.01], [1500.0, 0.03]], 0.6)
	_sonidos["pitido"] = _pitido(2.2)
	_sonidos["recarga"] = _notas([[1900.0, 0.02], [1300.0, 0.03], [1900.0, 0.02], [1300.0, 0.03], [1900.0, 0.02], [700.0, 0.12]], 0.4)
	_sonidos["mordisco"] = _crunch(0.18)
	_sonidos["serrucho"] = _serrucho(1.4)
	_sonidos["ring"] = _ring(1.3)
	_sonidos["moneda"] = _notas([[3200.0, 0.06], [4100.0, 0.06], [3200.0, 0.06], [4100.0, 0.25]], 0.25)
	_sonidos["chorro"] = _soplido(0.7, 9000.0)
	_sonidos["ronquido"] = _soplido(1.3, 260.0)
	_sonidos["soplo"] = _soplido(0.4, 4200.0)
	_sonidos["hinchada"] = _soplido(3.5, 1300.0)
	_sonidos["corneta"] = _bocina(233.0, 1.1)
	_sonidos["latido"] = _latido()
	_sonidos["sirena"] = _sirena(6.0)
	_sonidos["sirena_corta"] = _sirena_corta()
	_sonidos["frenada"] = _frenada(1.4)
	_sonidos["temblor"] = _temblor(5.5)
	_sonidos["vidrios"] = _vidrios(0.9)
	# El bartender no tiene boca (máscara): contesta con la nariz.
	_sonidos["hum_si"] = _hum([[118.0, 112.0, 0.16], [0.0, 0.0, 0.06], [130.0, 150.0, 0.24]])
	_sonidos["hum_no"] = _hum([[150.0, 140.0, 0.18], [0.0, 0.0, 0.05], [125.0, 105.0, 0.26]])
	_sonidos["foto"] = _foto()
	_sonidos["hum_que"] = _hum([[115.0, 175.0, 0.32]])
	_sonidos["esposas"] = _notas([[2100.0, 0.02], [1700.0, 0.03], [2600.0, 0.02], [1400.0, 0.12]], 0.45)
	# Premios sorpresa (scripts/sorpresas.gd)
	_sonidos["pitada"] = _soplido(0.8, 3000.0)
	_sonidos["exhala"] = _soplido(1.3, 1500.0)
	_sonidos["tos"] = _tos()
	_sonidos["silbato"] = _silbato()
	_sonidos["billetes"] = _billetes()
	_sonidos["rollo"] = _rollo()
	_sonidos["hipo"] = _notas([[520.0, 0.03], [900.0, 0.09]], 0.3)


func tocar(nombre: String, volumen_db: float = 0.0) -> void:
	if not _sonidos.has(nombre):
		return
	for p in _players:
		if not p.playing:
			p.stream = _sonidos[nombre]
			p.volume_db = volumen_db
			p.play()
			return


## Igual que tocar() pero sale de un punto de la escena (se escucha de dónde viene).
func tocar_en(nombre: String, donde: Vector3, volumen_db: float = 0.0) -> void:
	if not _sonidos.has(nombre):
		return
	var arbol := get_tree()
	if arbol == null or arbol.current_scene == null:
		tocar(nombre, volumen_db)
		return
	var p := AudioStreamPlayer3D.new()
	p.bus = "Efectos"
	p.stream = _sonidos[nombre]
	p.volume_db = volumen_db
	p.unit_size = 3.0
	arbol.current_scene.add_child(p)
	p.global_position = donde
	p.finished.connect(p.queue_free)
	p.play()


## Escopetazo: golpe seco, cola de ruido grave y eco del salón.
func _disparo(dur: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var bajo := 0.0
	var medio := 0.0
	var eco: Array[float] = []
	eco.resize(int(0.09 * MEZCLA))
	eco.fill(0.0)
	var ie := 0
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var r := randf() * 2.0 - 1.0
		bajo = lerpf(bajo, r, 0.04)
		medio = lerpf(medio, r, 0.35)
		var crack := r * exp(-t * 140.0) * 1.0
		var golpe := sin(TAU * (75.0 - 40.0 * t) * t) * exp(-t * 9.0) * 1.2
		var cola := bajo * 3.0 * exp(-t * 4.0) + medio * 0.5 * exp(-t * 18.0)
		var v := crack + golpe + cola
		var e: float = eco[ie]
		eco[ie] = v * 0.35 + e * 0.45
		ie = (ie + 1) % eco.size()
		_agregar(datos, clampf((v + e) * 0.85, -1.0, 1.0))
	return _wav(datos)


## Mordiscón crocante.
func _crunch(dur: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var v := (randf() * 2.0 - 1.0) * (0.5 if randf() < 0.3 else 0.15) * exp(-t * 14.0)
		_agregar(datos, v)
	return _wav(datos)


## Serrucho: pasadas de ruido que suben y bajan.
func _serrucho(dur: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var f := 0.0
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		f = lerpf(f, randf() * 2.0 - 1.0, 0.5)
		var pasada := absf(sin(t * TAU * 2.6))
		_agregar(datos, f * pasada * 0.35)
	return _wav(datos)


## Teléfono viejo: ring ring.
func _ring(dur: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var on := 1.0 if fmod(t, 0.65) < 0.45 else 0.0
		var trino := 1.0 if fmod(t * 40.0, 1.0) < 0.5 else 0.3
		var v := (sin(TAU * 1100.0 * t) + 0.6 * sin(TAU * 1350.0 * t)) * on * trino * 0.18
		_agregar(datos, v)
	return _wav(datos)


## Pitido en los oídos después del tiro.
func _pitido(dur: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var env := minf(t * 6.0, 1.0) * exp(-t * 1.6)
		_agregar(datos, sin(TAU * 3700.0 * t) * env * 0.12)
	return _wav(datos)


## Soplido corto (ruido filtrado): un maní que sale volando.
func _soplido(dur: float, f: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var filtrado := 0.0
	var k := clampf(f / MEZCLA, 0.02, 0.9)
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		filtrado = lerpf(filtrado, randf() * 2.0 - 1.0, k)
		var env := sin(PI * t / dur)
		_agregar(datos, filtrado * env * 0.35)
	return _wav(datos)


## "Toc" + resorte: cuando un maní te pega.
## Latido: dos golpes graves (pum-pum), para la tensión antes del gatillo.
func _latido() -> AudioStreamWAV:
	var datos := PackedByteArray()
	var dur := 0.55
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var v := 0.0
		for golpe in [[0.0, 1.0], [0.2, 0.7]]:
			var tt: float = t - golpe[0]
			if tt >= 0.0:
				var f := 55.0 + 30.0 * exp(-tt * 30.0)
				v += sin(TAU * f * tt) * exp(-tt * 16.0) * minf(tt * 300.0, 1.0) * float(golpe[1])
		_agregar(datos, v * 0.9)
	return _wav(datos)


## Sirena de patrullero que se acerca (sube el volumen y al final baja un poco el tono).
func _sirena(dur: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var fase := 0.0
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var u := t / dur
		var f := 760.0 + 520.0 * (0.5 - 0.5 * cos(TAU * t / 1.5))
		f *= lerpf(1.0, 0.93, smoothstep(0.75, 1.0, u))   # Doppler cuando frena
		fase += f / MEZCLA
		var v := tanh(2.5 * sin(TAU * fase)) * 0.6 + sin(TAU * fase * 2.0) * 0.15
		var vol := lerpf(0.08, 0.75, smoothstep(0.0, 0.8, u)) * minf((dur - t) * 3.0, 1.0)
		_agregar(datos, v * vol)
	return _wav(datos)


## "Wiu-wiu" corto del patrullero.
func _sirena_corta() -> AudioStreamWAV:
	var datos := PackedByteArray()
	var fase := 0.0
	var dur := 0.9
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var c := fmod(t, 0.45) / 0.45
		var f := 900.0 + 700.0 * sin(PI * c)
		fase += f / MEZCLA
		var v := tanh(2.5 * sin(TAU * fase)) * 0.55 * minf(t * 40.0, 1.0) * minf((dur - t) * 20.0, 1.0)
		_agregar(datos, v)
	return _wav(datos)


## Frenada: chirrido de gomas que se apaga y un golpe de suspensión al final.
func _frenada(dur: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var fase := 0.0
	var ruido := 0.0
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var u := t / dur
		var f := 2600.0 - 500.0 * u + 120.0 * sin(t * 90.0) + randf_range(-60.0, 60.0)
		fase += f / MEZCLA
		ruido = lerpf(ruido, randf() * 2.0 - 1.0, 0.35)
		var chirrido := (sin(TAU * fase) * 0.5 + ruido * 0.35) * minf(t * 15.0, 1.0) * (1.0 - smoothstep(0.7, 0.92, u))
		var golpe := 0.0
		var tg := t - dur * 0.9
		if tg >= 0.0:
			golpe = sin(TAU * 70.0 * tg) * exp(-tg * 25.0) * 0.8
		_agregar(datos, chirrido * 0.6 + golpe)
	return _wav(datos)


## Temblor: retumbe grave con golpes y cosas que tintinean.
func _temblor(dur: float) -> AudioStreamWAV:
	var n := int(dur * MEZCLA)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / MEZCLA
		var env := smoothstep(0.0, 0.8, t) * (1.0 - smoothstep(dur - 1.4, dur, t))
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.012)
		lp2 = lerpf(lp2, lp, 0.05)
		buf[i] = lp2 * 14.0 * env * (0.75 + 0.25 * sin(t * 9.0) * sin(t * 2.7))
	# Cosas que tintinean (solo se suman en su pedacito)
	for k in 26:
		var desde := int(randf_range(0.2, dur - 0.6) * MEZCLA)
		var f := randf_range(1800.0, 4200.0)
		var a := randf_range(0.05, 0.2)
		for j in int(0.2 * MEZCLA):
			var tt := float(j) / MEZCLA
			buf[desde + j] += sin(TAU * f * tt) * exp(-tt * 30.0) * a
	var datos := PackedByteArray()
	for v in buf:
		_agregar(datos, v)
	return _wav(datos)


## Vidrios que se rompen contra el piso.
func _vidrios(dur: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var trozos: Array = []
	for k in 18:
		trozos.append([randf_range(0.0, 0.35) * randf(), randf_range(2500.0, 7000.0), randf_range(0.08, 0.25)])
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var v := (randf() * 2.0 - 1.0) * exp(-t * 14.0) * 0.5
		for tr in trozos:
			var tt: float = t - tr[0]
			if tt >= 0.0:
				v += sin(TAU * float(tr[1]) * tt) * exp(-tt * 18.0) * float(tr[2])
		_agregar(datos, v * 0.8)
	return _wav(datos)


## Murmullo nasal con la boca cerrada ("mm-hm", "mm-mm", "¿mm?"): [f_desde, f_hasta, seg] (f 0 = silencio).
func _hum(tramos: Array) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var fase := 0.0
	var lp := 0.0
	for tr in tramos:
		var dur: float = tr[2]
		var n := int(dur * MEZCLA)
		for i in n:
			var u := float(i) / float(n)
			var v := 0.0
			if float(tr[0]) > 0.0:
				var f := lerpf(float(tr[0]), float(tr[1]), u)
				fase += f / MEZCLA
				# Diente de sierra suavizado (nasal) con envolvente
				var saw := 2.0 * (fase - floorf(fase)) - 1.0
				lp = lerpf(lp, saw, 0.18)
				v = (lp * 0.8 + sin(TAU * fase * 2.0) * 0.15) * sin(PI * u) * 0.7
			_agregar(datos, v)
	return _wav(datos)


## Obturador de cámara vieja: clic, ruido corto y otro clic.
func _foto() -> AudioStreamWAV:
	var datos := PackedByteArray()
	var dur := 0.35
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var v := (randf() * 2.0 - 1.0) * exp(-t * 60.0) * 0.8
		var t2 := t - 0.12
		if t2 >= 0.0:
			v += (randf() * 2.0 - 1.0) * exp(-t2 * 45.0) * 0.6 + sin(TAU * 2200.0 * t2) * exp(-t2 * 70.0) * 0.4
		_agregar(datos, v)
	return _wav(datos)


func _boing() -> AudioStreamWAV:
	var datos := PackedByteArray()
	var fase := 0.0
	var dur := 0.38
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var toc := (randf() * 2.0 - 1.0) * exp(-t * 90.0) * 0.6
		var f := 260.0 + 140.0 * sin(t * 38.0) * exp(-t * 5.0) + 120.0 * t
		fase += f / MEZCLA
		var v := sin(TAU * fase) * exp(-t * 7.0) * minf(t * 80.0, 1.0)
		_agregar(datos, toc + v * 0.4)
	return _wav(datos)


## Tragos de cerveza: "glup glup".
func _tragos(n: int) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var fase := 0.0
	for g in n:
		var dur := 0.16
		for i in int(dur * MEZCLA):
			var t := float(i) / MEZCLA
			var f := 140.0 + 260.0 * t / dur
			fase += f / MEZCLA
			var env := sin(PI * t / dur)
			_agregar(datos, (sin(TAU * fase) * 0.5 + (randf() - 0.5) * 0.08) * env * 0.5)
		for i in int(0.12 * MEZCLA):
			_agregar(datos, 0.0)
	return _wav(datos)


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


## Globo que se infla: tono que sube y tiembla cada vez más.
func _inflar(dur: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var fase := 0.0
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var k := t / dur
		var f := 180.0 + 520.0 * k * k + sin(t * (25.0 + 60.0 * k)) * (8.0 + 40.0 * k)
		fase += f / MEZCLA
		var v := sin(TAU * fase) * 0.6 + sin(TAU * fase * 2.0) * 0.25 + (randf() - 0.5) * 0.15 * k
		_agregar(datos, v * minf(t * 10.0, 1.0) * (0.15 + 0.25 * k))
	return _wav(datos)


## Explosión húmeda: golpe grave + ruido que se apaga + chapoteos.
func _explosion(dur: float) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var filtrado := 0.0
	for i in int(dur * MEZCLA):
		var t := float(i) / MEZCLA
		var golpe := sin(TAU * (60.0 - 30.0 * t) * t) * exp(-t * 6.0)
		filtrado = lerpf(filtrado, randf() * 2.0 - 1.0, 0.25)
		var ruido := filtrado * exp(-t * 3.5)
		var chapoteo := 0.0
		if t > 0.35 and fmod(t * 7.0, 1.0) < 0.06:
			chapoteo = (randf() * 2.0 - 1.0) * exp(-(t - 0.35) * 2.5) * 0.6
		_agregar(datos, (golpe * 0.9 + ruido * 0.7 + chapoteo) * 0.8)
	return _wav(datos)


## Risa de bartender: "ja ja ja" con formantes de vocal A, cada golpe un poco más grave.
func _risa(golpes: int) -> AudioStreamWAV:
	var datos := PackedByteArray()
	var fase := 0.0
	for g in golpes:
		var f0 := 175.0 - g * 9.0
		var dur := 0.12 + randf() * 0.03
		for i in int(dur * MEZCLA):
			var t := float(i) / MEZCLA
			fase += (f0 * (1.0 - t * 0.6)) / MEZCLA
			var v := 0.0
			for k in range(1, 14):
				var fk := k * f0
				var w := exp(-pow((fk - 750.0) / 230.0, 2.0)) + 0.6 * exp(-pow((fk - 1150.0) / 280.0, 2.0)) + 0.15 * exp(-pow((fk - 2500.0) / 400.0, 2.0))
				v += sin(TAU * fase * k) * w
			var env := minf(t * 60.0, 1.0) * minf((dur - t) * 30.0, 1.0)
			_agregar(datos, (v * 0.22 + (randf() - 0.5) * 0.06) * env)
		for i in int(0.07 * MEZCLA):
			_agregar(datos, (randf() - 0.5) * 0.02)
	return _wav(datos)


## Silbato de árbitro: dos tonos pegados que baten, la bolita que los corta 40 veces por segundo, y aire.
func _silbato() -> AudioStreamWAV:
	var datos := PackedByteArray()
	var f1 := 0.0
	var f2 := 0.0
	for tramo in [0.16, 0.05, 0.62]:
		for i in int(tramo * MEZCLA):
			var t := float(i) / MEZCLA
			if tramo < 0.1:
				_agregar(datos, 0.0)
				continue
			var bolita := 0.5 + 0.5 * sin(TAU * 41.0 * t)
			f1 += (2780.0 + 130.0 * bolita) / MEZCLA
			f2 += (3120.0 + 90.0 * bolita) / MEZCLA
			var env := minf(t * 70.0, 1.0) * minf((tramo - t) * 30.0, 1.0)
			_agregar(datos, (sin(TAU * f1) * 0.3 + sin(TAU * f2) * 0.2 + (randf() - 0.5) * 0.1) * (0.35 + 0.65 * bolita) * env)
	return _wav(datos)


## Tos seca: tres golpes de aire que pasan por la garganta (dos resonancias).
func _tos() -> AudioStreamWAV:
	var datos := PackedByteArray()
	var y1 := [0.0, 0.0]
	var y2 := [0.0, 0.0]
	for g in 3:
		var dur := 0.17 - g * 0.02
		for i in int(dur * MEZCLA):
			var t := float(i) / MEZCLA
			var x := (randf() * 2.0 - 1.0) * minf(t * 220.0, 1.0) * exp(-t * 20.0) + 0.5 * sin(TAU * (190.0 - 380.0 * t) * t) * exp(-t * 26.0)
			for r in [[y1, 620.0, 0.978], [y2, 1350.0, 0.965]]:
				var y: float = x + 2.0 * r[2] * cos(TAU * r[1] / MEZCLA) * r[0][0] - r[2] * r[2] * r[0][1]
				r[0][1] = r[0][0]
				r[0][0] = y
			_agregar(datos, (y1[0] * 0.030 + y2[0] * 0.028) * (1.0 - g * 0.15))
		for i in int(0.1 * MEZCLA):
			_agregar(datos, 0.0)
	return _wav(datos)


## Billetes: un abanico de papel, chasquidos cada vez más seguidos.
func _billetes() -> AudioStreamWAV:
	var datos := PackedByteArray()
	var antes := 0.0
	for g in 9:
		var dur := 0.055 - g * 0.003
		for i in int(dur * MEZCLA):
			var t := float(i) / MEZCLA
			var r := randf() * 2.0 - 1.0
			_agregar(datos, (r - antes) * 0.16 * minf(t * 500.0, 1.0) * exp(-t * 75.0))
			antes = r
	return _wav(datos)


## La ruedita de la cámara descartable: se pasa el rollo.
func _rollo() -> AudioStreamWAV:
	var notas: Array = []
	for g in 11:
		notas.append([2300.0 + 300.0 * (g % 2), 0.012])
		notas.append([0.0, 0.026])
	return _notas(notas, 0.28)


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
