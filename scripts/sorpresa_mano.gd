class_name SorpresaMano
extends Node3D
## El premio sorpresa de un jugador, en su cuerpo: lo que tiene apoyado en la mesa (o puesto en la cara) y lo
## que hacen las manos cuando lo usa. Cuelga del Personaje, así que todo va en el espacio del personaje (mira a
## -Z). Cuándo se usa y qué les pasa a los demás lo decide scripts/sorpresas.gd.
##
## Hay dos formas de agarrar: o la mano sigue al objeto (la cámara y el fajo, como el vaso de cerveza) o el
## objeto va pegado a la mano después de posar el esqueleto (pucho, habano, láser, tarjetas; ver pegar()).

signal momento(que: String)      ## "humo", "flash", "billetes", "silbato", "tarjeta": justo cuando pasa

const CAPA_PAPEL := 1 << 14     ## capa de dibujo del papelito de la frente: las fotos no la muestran

const DUR := {"pucho": 4.1, "habano": 3.7, "billetes": 2.9, "camara": 2.6, "silbato": 2.5, "tarjeta_amarilla": 3.0, "tarjeta_roja": 3.0}

var p: Node3D                    ## el Personaje
var tipo := ""                   ## clave de PremioModelos.SORPRESAS, "" = nada
var blanco := Vector3.INF        ## global: a quién (o a dónde) se lo hace
var piezas: Dictionary = {}
var anim := ""
var _t := 0.0
var _avisados: Dictionary = {}
var _sube := 0.0                 ## 0 = la mano está en la mesa, 1 = en la pose
var _peso := 0.0
var _en_mano: Dictionary = {}    ## pieza -> 0 a 1: cuánto sigue a la mano
var _corr := Vector3.ZERO        ## corrección de la muñeca para que el objeto quede justo donde va
var _quiero := Vector3.INF       ## dónde tiene que quedar el punto de agarre (ver _corregir)
var _agarre := Transform3D()     ## el objeto en la mano, ya posada (espacio del personaje)
var _laser := false
var _boca_local := Vector3.ZERO  ## la boca respecto del hueso de la cabeza
var _att: Node3D
var _hilo: CPUParticles3D
var _brasa := 0.0
var _habano_1p: Node3D           ## lo que ve de su propio habano, colgado de la cámara


## Lo tiene: queda apoyado en su lugar de la mesa (o puesto, el habano y los anteojos).
func poner(cual: String) -> void:
	sacar()
	tipo = cual
	piezas = PremioModelos.sorpresa(self, cual)
	piezas.raiz.position = lugar()
	if cual == "pucho" or cual == "habano":
		_hilo = Sorpresas.hilo_de_humo()
		var b: Node3D = piezas[cual].find_child("Brasa", true, false)
		b.add_child(_hilo)
		_hilo.position = Vector3(0, 0.006, -0.09 if cual == "pucho" else -0.145)
		_hilo.emitting = true
	if cual == "habano":
		_ponerse()


func sacar() -> void:
	_soltar()
	if piezas.has("raiz"):
		for k in piezas:
			if piezas[k] is Node and is_instance_valid(piezas[k]):
				piezas[k].queue_free()
	if is_instance_valid(_habano_1p):
		_habano_1p.queue_free()
	_habano_1p = null
	piezas = {}
	tipo = ""
	_hilo = null


func _soltar() -> void:
	anim = ""
	_laser = false
	_sube = 0.0
	_peso = 0.0
	_en_mano.clear()
	if p and p._mod:
		p._mod.peso_pinza = 0.0


## Dónde va en la mesa: adelante del anotador, entre el botón y los maníes. En los modos sin anotador
## (impostor, ruleta) más cerca: ahí adelante van los ítems.
func lugar() -> Vector3:
	return p._anotador.position + Vector3(0, 0, 0.06) if p._sin_anotador else p._en_mesa(0.71, 0.0)


func usando() -> bool:
	return anim != ""


func laser_prendido() -> bool:
	return anim == "laser" and _laser and _sube > 0.75


## Hay algo que le ocupa las manos o la cabeza: se corta (o no arranca).
func impedido() -> bool:
	return p.explotado or p.inflando() or p.herido() or p.esposado or p.arma_modo != "" or p._estado_papel != "" \
			or p.caido > 0.05 or p.sueno > 0.6 or p._tomar_t >= 0.0 or p._recibe != ""


func usar(que: String, a: Vector3) -> void:
	p.terminar_gesto()
	p._gesto = ""
	_soltar()
	anim = que
	blanco = a
	_t = 0.0
	_avisados.clear()
	_corr = Vector3.ZERO
	_quiero = Vector3.INF


func laser(si: bool) -> void:
	if si and anim != "laser":
		usar("laser", Vector3.INF)
	_laser = si


## De 0 a 1 entre a y b.
func _r(a: float, b: float) -> float:
	return smoothstep(a, b, _t)


func _avisar(que: String, cuando: float) -> void:
	if _t >= cuando and not _avisados.has(que):
		_avisados[que] = true
		momento.emit(que)


## La mirada, como base: -Z es hacia donde mira.
func _giro() -> Basis:
	return Basis(Vector3.UP, clampf(p._mirada.x, -1.5, 1.5)) * Basis(Vector3.RIGHT, clampf(p._mirada.y, -0.9, 0.7))


## Solo para los costados, hasta donde llega el brazo sin cruzar el cuerpo.
func _costado() -> Basis:
	return Basis(Vector3.UP, clampf(p._mirada.x, -1.0, 1.0))


func _cabeza() -> Transform3D:
	var c: Transform3D = p._mod.cabeza_final
	return Transform3D(c.basis.orthonormalized(), c.origin)


## La boca (punta del pico o del hocico), con la cabeza como esté.
func boca() -> Vector3:
	return _cabeza() * _boca_local


func medir() -> void:
	var sk: Skeleton3D = p._skeleton
	var i := sk.find_bone("head")
	var a_pers: Transform3D = p.global_transform.affine_inverse() * sk.global_transform
	var rest := a_pers * sk.get_bone_global_rest(i)
	_boca_local = Transform3D(rest.basis.orthonormalized(), rest.origin).affine_inverse() * (a_pers * (sk.get_bone_global_rest(i) * Catalogo.datos(p.clave).get("boca", Vector3(0, 0.03, 0.2))))


func _process(delta: float) -> void:
	if tipo == "" or p == null:
		return
	if piezas.has("brasa"):
		_brasa = move_toward(_brasa, 1.0 if _pitando() else 0.0, delta * 3.0)
		piezas.brasa.emission_energy_multiplier = 0.7 + 0.25 * sin(p._t * 2.3) + 5.0 * _brasa
	if is_instance_valid(_habano_1p):
		_habano_1p.visible = p.es_local and not p.explotado and not p._en_foto and anim == "" and p.caido <= 0.05
	if _hilo:
		_hilo.emitting = not p.explotado and not (p.es_local and tipo == "habano" and anim == "")


func _pitando() -> bool:
	return (anim == "pucho" and _t > 1.0 and _t < 1.8) or (anim == "habano" and _t > 0.5 and _t < 1.1)


# --- Las manos -----------------------------------------------------------------------------

## Lo llama el Personaje en cada cuadro, antes de posar el esqueleto.
func posar(delta: float) -> void:
	if anim == "" or p._mod == null or not piezas.has("raiz"):
		return
	if impedido():
		_soltar()
		if tipo == "habano":
			_ponerse()
		else:
			_volver_a_la_mesa()
		return
	if p._k_mano <= 0.0:
		p._k_mano = p._medir_mano()
	_t += delta
	match anim:
		"pucho": _fumar(delta)
		"habano": _fumar_habano(delta)
		"laser": _apuntar(delta)
		"billetes": _tirar_billetes()
		"camara": _sacar_foto()
		"silbato": _pitar(delta)
		"tarjeta_amarilla", "tarjeta_roja": _mostrar_tarjeta(delta)
	if anim != "" and anim != "laser" and _t >= DUR[anim]:
		var era := anim
		_soltar()
		if era == "habano":
			_ponerse()
		else:
			_volver_a_la_mesa()


func _volver_a_la_mesa() -> void:
	piezas.raiz.position = lugar()
	for k in PremioModelos.SORPRESAS[tipo]:
		if piezas[k].get_parent() == piezas.raiz:
			piezas[k].transform = PremioModelos.en_mesa(tipo, k)


func _mesa_de(pieza: String) -> Transform3D:
	return piezas.raiz.transform * PremioModelos.en_mesa(tipo, pieza)


## La mano derecha: primero agarra algo de la mesa (centro, radio) y de ahí va a la pose.
func _derecha(centro: Vector3, radio: float, muneca: Vector3, dir: Vector3, palma: Vector3, dedos: Array, abre: Array, codo: Vector3) -> void:
	var mod = p._mod
	p._alcanza = maxf(p._alcanza, _peso * (1.0 - _sube))
	p._agarre_en_mesa(centro, Basis(), radio, _peso, 1.0)
	dir = dir.normalized()
	palma = (palma - dir * palma.dot(dir)).normalized()
	var orient := Basis(dir.cross(palma), dir, palma)
	var k := _sube * _peso
	if p.es_local:
		mod.estira_brazos = maxf(mod.estira_brazos, lerpf(1.0, 1.5, k))
	p._mano_r = p._mano_r.lerp(muneca, k)
	p._codo_r = p._codo_r.lerp(codo, k)
	mod.orient_r = Basis(Quaternion(mod.orient_r.orthonormalized()).slerp(Quaternion(orient.orthonormalized()), _sube))
	for i in 5:
		mod.dedos_r[i] = p._a_v3(mod.dedos_r[i]).lerp(p._a_v3(dedos[i]), _sube)
		mod.abre_r[i] = lerpf(float(mod.abre_r[i]), abre[i], _sube)


## Corre la muñeca hasta que el punto de agarre quede donde tiene que quedar: cada personaje tiene la mano
## distinta. real = dónde quedó en el cuadro anterior.
func _corregir(quiero: Vector3, real: Vector3, delta: float) -> void:
	if _quiero != Vector3.INF and _sube > 0.5 and real != Vector3.ZERO:
		_corr += (_quiero - real) * minf(delta * 9.0, 1.0) * _sube
		_corr = _corr.limit_length(0.22)
	_quiero = quiero


const DEDOS_PUCHO := [[0.15, 0.3, 0.15], [0.18, 0.32, 0.18], [0.75, 0.9, 0.6], [0.95, 1.0, 0.7], [0.25, 0.35, 0.3]]
const ABRE_PUCHO := [-0.07, 0.06, 0.05, 0.05, 0.1]

## Entre el índice y el mayor, con la palma para la cara: se lo lleva a la boca, pita, lo aparta y larga el humo.
func _fumar(delta: float) -> void:
	_peso = _r(0.0, 0.45) * (1.0 - _r(3.7, 4.1))
	_sube = _r(0.5, 1.05) * (1.0 - _r(3.1, 3.65))
	_en_mano["pucho"] = _r(0.4, 0.6) * (1.0 - _r(3.5, 3.7))
	_cigarro_en_la_boca(delta, "pucho", _mesa_de("pucho") * Vector3(0, 0, -0.02), _r(1.8, 2.2), 0.036)
	if _t > 1.05 and not _avisados.has("pitada"):
		_avisados["pitada"] = true
		Sonidos.tocar_en("pitada", p.posicion_ojos(), -13.0)
	if _t > 2.1:
		p.set_expresion("squint", 0.4)
		p._boca = maxf(p._boca, 0.45 * (1.0 - _r(3.0, 3.3)))
	_avisar("humo", 2.15)


func _fumar_habano(delta: float) -> void:
	_peso = _r(0.0, 0.5) * (1.0 - _r(3.2, 3.7))
	_sube = 1.0
	_en_mano["habano"] = _r(0.45, 0.6) * (1.0 - _r(3.05, 3.25))
	if _en_mano["habano"] > 0.0 and piezas.habano.get_parent() != self:
		_a_la_mano("habano")
	_cigarro_en_la_boca(delta, "habano", p._mano_mesa(1.0), _r(1.15, 1.6) * (1.0 - _r(2.6, 3.0)), 0.05)
	p._alcanza = 0.0
	if _t > 0.55 and not _avisados.has("pitada"):
		_avisados["pitada"] = true
		Sonidos.tocar_en("pitada", p.posicion_ojos(), -11.0)
	if _t > 1.5 and _t < 2.5:
		p._boca = maxf(p._boca, 0.5)
	_avisar("humo", 1.55)


## aparta: 0 = en la boca, 1 = la mano al costado de la cara. adentro: a qué distancia de la boquilla lo agarra.
func _cigarro_en_la_boca(delta: float, pieza: String, en_la_mesa: Vector3, aparta: float, adentro: float) -> void:
	var g := _giro() if p.es_local else _costado()
	var b := boca()
	if p.es_local:
		b = p._ojos_local + g * Vector3(0.02, -0.17, -0.27)
	var lejos: Vector3 = (p._ojos_local + g * Vector3(0.17, -0.19, -0.36)) if p.es_local else b + g * Vector3(0.17, -0.06, -0.03)
	var hacia := g * Vector3(0.12, -0.05, -1.0).normalized()
	hacia = hacia.slerp(g * Vector3(0.55, 0.25, -0.8).normalized(), aparta)
	var punto := b.lerp(lejos, aparta) + hacia * adentro
	var dir := g * Vector3(-0.62, 0.78, 0.0).lerp(Vector3(-0.35, 0.93, -0.05), aparta)
	_corregir(punto, _agarre.origin, delta)
	var k: float = maxf(p._k_mano, 0.5)
	_derecha(en_la_mesa, 0.012, punto - dir.normalized() * 0.2 * k + _corr, dir, -hacia, DEDOS_PUCHO, ABRE_PUCHO, b + g * Vector3(0.42, -0.5, -0.05))


const DEDOS_LASER := [[0.75, 1.15, 0.7], [1.0, 1.25, 0.8], [1.15, 1.3, 0.9], [1.25, 1.3, 0.9], [0.1, 0.3, 0.35]]   # como una llave

## El puntero en el puño, el pulgar en el botón y el brazo para donde mira.
func _apuntar(delta: float) -> void:
	var obj := 1.0 if _laser or _t < 0.5 else 0.0
	if obj > 0.0 or _sube <= 0.0:
		_peso = move_toward(_peso, obj, delta / 0.35)
	if _peso >= 1.0 or _sube > 0.0:
		_sube = move_toward(_sube, obj, delta / 0.35)
	_en_mano["laser"] = smoothstep(0.0, 0.25, _sube)
	var g := _giro()
	var ojos: Vector3 = p._ojos_local
	var meta := ojos + g * Vector3(0, 0, -2.0) if blanco == Vector3.INF else p.to_local(blanco)
	var hombro: Vector3 = p._hombros["r"]
	var dir := (meta - hombro).normalized()
	var muneca: Vector3 = hombro + dir * p._alcance * 0.8 + Vector3(0, -0.06, 0)
	if p.es_local:
		muneca = ojos + g * Vector3(0.16, -0.2, -0.27)
		dir = (meta - muneca).normalized()
	dir = (dir + Vector3(0, 0.012 * sin(p._t * 7.0), 0)).normalized()
	_derecha(_mesa_de("laser").origin, 0.014, muneca, dir, Vector3.UP.cross(dir), DEDOS_LASER, [0, 0, 0, 0, 0.1], Vector3(0.5, 0.7, 0.0))
	if obj <= 0.0 and _peso <= 0.0:
		_soltar()
		_volver_a_la_mesa()


## El fajo en la mano izquierda y la derecha que los va tirando de a uno con los dedos.
func _tirar_billetes() -> void:
	_peso = _r(0.0, 0.45) * (1.0 - _r(2.5, 2.9))
	_sube = _r(0.5, 0.95) * (1.0 - _r(2.0, 2.5))
	var g := _giro() if p.es_local else _costado()
	var o: Vector3 = p._ojos_local
	var arriba := Transform3D(g * Basis(Vector3.RIGHT, 0.35), o + g * (Vector3(-0.1, -0.15, -0.43) if p.es_local else Vector3(-0.06, -0.34, -0.36)))
	var esc := Basis.from_scale(Vector3.ONE * float(PremioModelos.ESCALA.fajo))
	var mesa := _mesa_de("fajo")
	var b := Basis(Quaternion(Basis().slerp(arriba.basis, _sube)))
	var pos: Vector3 = mesa.origin.lerp(arriba.origin, _sube) + Vector3(0, 0.05 * sin(PI * _sube), 0)
	piezas.fajo.top_level = false
	piezas.fajo.transform = piezas.raiz.transform.affine_inverse() * Transform3D(b * Basis(Vector3.UP, PI / 2 + 0.15 * (1.0 - _sube)) * esc, pos)
	# La izquierda lo agarra de costado, desde abajo cuando lo levanta.
	p._alcanza = maxf(p._alcanza, _peso * (1.0 - _sube))
	p._pose_agarre(-1, pos + b * Vector3(0.0, 0.012, 0.02), b * Basis(Vector3.RIGHT, -0.65 * (1.0 - _sube)) * Basis(Vector3.FORWARD, 0.9 * _sube), 0.03, _peso)
	p._mano_l.y += 0.16 * sin(PI * _peso) * (1.0 - _sube)
	p._codo_l = p._codo_l.lerp(Vector3(-0.33, 1.6, -0.1), _peso * (1.0 - _sube))
	if p.es_local:
		p._mod.estira_brazos = maxf(p._mod.estira_brazos, lerpf(1.0, 1.5, _peso))
	# La derecha: del fajo para adelante, cinco veces.
	var w := _r(0.75, 1.0) * (1.0 - _r(1.95, 2.3))
	if w > 0.0:
		var fase := clampf((_t - 1.0) / 0.19, 0.0, 5.0)
		var ida := 0.5 - 0.5 * cos(TAU * fase)
		var dir := g * Vector3(-0.8 + 0.5 * ida, 0.0 - 0.25 * ida, -0.6 - 0.25 * ida).normalized()
		var palma := (g * Vector3(-0.5, -0.8, 0.0))
		palma = (palma - dir * palma.dot(dir)).normalized()
		var k: float = maxf(p._k_mano, 0.5)
		var punta: Vector3 = arriba.origin + g * Vector3(0.02 + 0.03 * ida, 0.055 + 0.03 * ida, -0.01 - 0.11 * ida)
		p._mano_r = p._mano_r.lerp(punta - dir * 0.27 * k, w)
		p._codo_r = p._codo_r.lerp(Vector3(0.5, 0.75, 0.0), w)
		p._mod.orient_r = Basis(dir.cross(palma), dir, palma)
		p._mod.peso_orient_r = maxf(p._mod.peso_orient_r, w)
		p._mod.dedos_abs_r = maxf(p._mod.dedos_abs_r, w)
		var dedos := [[0.35, 0.3, 0.15], [0.35, 0.3, 0.15], [0.45, 0.4, 0.2], [0.55, 0.45, 0.25], [0.45, 0.3, 0.2]]
		for i in 5:
			p._mod.dedos_r[i] = p._a_v3(p._mod.dedos_r[i]).lerp(p._a_v3(dedos[i]) * (1.0 - 0.6 * ida), w)
	for i in 5:
		if _t >= 1.1 + 0.19 * i and not _avisados.has(i):
			_avisados[i] = true
			momento.emit("billetes")


## De dónde salen los billetes (global).
func posicion_fajo() -> Vector3:
	return piezas.fajo.global_position + Vector3(0, 0.05, 0) if piezas.has("fajo") else p.posicion_ojos()


## La cámara descartable, con las dos manos, delante del ojo.
func _sacar_foto() -> void:
	_peso = _r(0.0, 0.45) * (1.0 - _r(2.2, 2.6))
	_sube = _r(0.5, 1.0) * (1.0 - _r(1.7, 2.2))
	var g := _giro()
	var o: Vector3 = p._ojos_local
	var esc: float = PremioModelos.ESCALA.camara
	var lugar_ := o + g * Vector3(0.0, -0.17, -0.36)
	if not p.es_local:
		lugar_ = _cabeza() * (_cabeza_ojos() + Vector3(0, -0.035 * esc, 0.0)) + g * Vector3(0, 0, -float(Catalogo.datos(p.clave).get("camara", 0.14)))
	var mesa := _mesa_de("camara")
	var b := Basis(Quaternion(Basis(Vector3.UP, 0.15).slerp(g, _sube)))
	var pos: Vector3 = mesa.origin.lerp(lugar_, _sube) + Vector3(0, 0, -0.08 * sin(PI * _sube))
	var patada := _r(1.28, 1.34) * (1.0 - _r(1.34, 1.5))
	pos += b * Vector3(0, 0.006, 0.012) * patada
	piezas.camara.transform = piezas.raiz.transform.affine_inverse() * Transform3D(b.scaled_local(Vector3.ONE * esc), pos)
	var centro := pos + b * Vector3(0, 0.028 * esc, 0.012)
	p._alcanza = maxf(p._alcanza, _peso * (1.0 - _sube))
	if p.es_local:
		p._mod.estira_brazos = maxf(p._mod.estira_brazos, lerpf(1.0, 1.5, _peso))
	p._agarre_en_mesa(centro, b, 0.05 * esc, _peso, 1.0 - _sube)
	var w := _sube * _r(0.55, 0.9)
	p._pose_agarre(-1, centro, b, 0.05 * esc, w)
	p._codo_r = p._codo_r.lerp(centro + g * Vector3(0.3, -0.4, 0.1), w)
	p._codo_l = p._codo_l.lerp(centro + g * Vector3(-0.3, -0.4, 0.1), w)
	# Agarrada de los costados, con los dedos abiertos para no taparla; el índice va al disparador, arriba.
	for i in range(1, 4):
		p._mod.dedos_r[i] = p._a_v3(p._mod.dedos_r[i]).lerp(Vector3(1.1, 0.95, 0.5), w)
		p._mod.dedos_l[i] = p._a_v3(p._mod.dedos_l[i]).lerp(Vector3(1.1, 0.95, 0.5), w)
	var aprieta := _r(1.1, 1.28) * (1.0 - _r(1.4, 1.6))
	p._mod.dedos_r[0] = p._a_v3(p._mod.dedos_r[0]).lerp(Vector3(0.35, 1.0 + 0.3 * aprieta, 0.5), w)
	p._mod.abre_r[0] = lerpf(float(p._mod.abre_r[0]), -0.4, w)
	if _t > 0.9 and _t < 1.5:
		p.set_expresion("squint", 0.3)
	_avisar("flash", 1.28)
	if _t > 1.55 and not _avisados.has("rollo"):
		_avisados["rollo"] = true
		Sonidos.tocar_en("rollo", p.posicion_ojos(), -12.0)


func _cabeza_ojos() -> Vector3:
	return p._ojos_hueso * p._escala_base


## El silbato con dos dedos: a la boca y a soplar.
func _pitar(delta: float) -> void:
	_peso = _r(0.0, 0.4) * (1.0 - _r(2.1, 2.5))
	_sube = _r(0.45, 0.9) * (1.0 - _r(1.65, 2.1))
	_en_mano["silbato"] = _r(0.35, 0.5) * (1.0 - _r(2.0, 2.15))
	var g := _giro() if p.es_local else _costado()
	var b: Vector3 = p._ojos_local + g * Vector3(0.015, -0.14, -0.24) if p.es_local else boca()
	var hacia := g * Vector3(0, -0.06, -1).normalized()
	var punto := b + hacia * 0.045
	_corregir(punto, p._mod.pinza_final_r, delta)
	var dir := g * Vector3(-0.95, 0.3, 0.0).normalized()
	_pinza(_mesa_de("silbato").origin, punto, dir, -hacia, b + g * Vector3(0.45, -0.45, -0.05))
	_agarre = Transform3D(Basis.looking_at(hacia, Vector3.UP), p._mod.pinza_final_r - hacia * 0.045)
	if _t > 0.9 and _t < 1.8:
		p.set_expresion("squint", 0.3)
	_avisar("silbato", 0.95)


## La tarjeta bien arriba, de frente al amonestado.
func _mostrar_tarjeta(delta: float) -> void:
	_peso = _r(0.0, 0.4) * (1.0 - _r(2.6, 3.0))
	_sube = _r(0.45, 0.75) * (1.0 - _r(2.1, 2.6))
	_en_mano[anim] = _r(0.35, 0.5) * (1.0 - _r(2.5, 2.65))
	var g := _giro() if p.es_local else _costado()
	var o: Vector3 = p._ojos_local
	var punto: Vector3 = o + g * (Vector3(0.11, -0.1, -0.34) if p.es_local else Vector3(0.25, 0.24, -0.2))
	punto += Vector3(0, 0.02, 0) * sin(clampf((_t - 0.75) / 0.25, 0.0, 1.0) * PI)
	_corregir(punto, p._mod.pinza_final_r, delta)
	var dir := g * Vector3(-0.12, 1.0, -0.12).normalized()
	_pinza(_mesa_de(anim).origin, punto, dir, g * Vector3(-0.35, 0, -1), o + g * Vector3(0.5, -0.1, 0.05))
	_agarre = Transform3D(g * Basis(Vector3.RIGHT, 0.06), p._mod.pinza_final_r - Vector3(0, 0.014, 0))
	if _t > 0.6 and _t < 2.0:
		p.set_expresion("angry", 0.3)
	_avisar("tarjeta", 0.75)


## Pellizco con el pulgar y el índice (la misma pinza que agarra la hoja).
func _pinza(en_la_mesa: Vector3, punto: Vector3, dir: Vector3, palma: Vector3, codo: Vector3) -> void:
	var k: float = maxf(p._k_mano, 0.5)
	_derecha(en_la_mesa, 0.015, punto - dir * 0.2 * k + _corr, dir, palma, p.DEDOS_PAPEL, [0, 0, 0, 0, 0], codo)
	var w := _r(0.25, 0.5) * _peso
	p._mod.peso_pinza = w
	for i in 5:   # la pinza es una pose entera: no se le suma lo de los dedos sueltos
		p._mod.dedos_r[i] = p._a_v3(p._mod.dedos_r[i]) * (1.0 - w)


# --- Después de posar el esqueleto ------------------------------------------------------------

## El objeto que va en la mano se acomoda a los huesos ya posados (como el revólver, ver Personaje._pegar_arma).
## Hueso de la mano: Y = hacia los dedos, Z = sale de la palma, X = lado del pulgar.
func pegar() -> void:
	if anim == "" or p._skeleton == null or _en_mano.is_empty():
		return
	var sk: Skeleton3D = p._skeleton
	var a_pers: Transform3D = p.global_transform.affine_inverse() * sk.global_transform
	var h := a_pers * sk.get_bone_global_pose(sk.find_bone("hand.R"))
	var m := h.basis.orthonormalized()
	var k: float = maxf(p._k_mano, 0.5)
	match anim:
		"pucho", "habano":
			var c := Vector3.ZERO
			for n in ["indice_02.R", "indice_03.R", "medio_02.R", "medio_03.R"]:
				c += (a_pers * sk.get_bone_global_pose(sk.find_bone(n))).origin * 0.25
			_agarre = Transform3D(Basis(m.y.cross(m.z), m.y, m.z), c)   # la brasa sale para el dorso
		"laser":
			# Como una llave: apoyado en el canto del índice doblado, con el pulgar en el botón.
			var i1: Vector3 = (a_pers * sk.get_bone_global_pose(sk.find_bone("indice_01.R"))).origin
			var i2: Vector3 = (a_pers * sk.get_bone_global_pose(sk.find_bone("indice_02.R"))).origin
			var en: Vector3 = i1.lerp(i2, 0.75) + m.x * (0.006 + 0.022 * k) - m.y * 0.012 + m.z * 0.006
			var hacia := m.y
			if blanco != Vector3.INF:
				hacia = hacia.slerp((p.to_local(blanco) - en).normalized(), 0.85)
			_agarre = Transform3D(Basis.looking_at(hacia, m.x), en)
	for pieza in _en_mano:
		var w: float = _en_mano[pieza]
		var n: Node3D = piezas.get(pieza)
		if n == null:
			continue
		var en := _agarre
		if anim == "pucho" or anim == "habano":
			en.origin += m.z * (0.036 if anim == "pucho" else 0.05)   # el origen del modelo es la boquilla
		var esc := Vector3.ONE * float(PremioModelos.ESCALA[pieza])
		if anim == "habano":
			if w <= 0.0:
				continue
			var en_boca := _transform_habano()
			n.transform = Transform3D(Basis(Quaternion(en_boca.basis.orthonormalized()).slerp(Quaternion(en.basis.orthonormalized()), w)).scaled_local(esc), en_boca.origin.lerp(en.origin, w))
			continue
		var de := _mesa_de(pieza)
		n.transform = piezas.raiz.transform.affine_inverse() * Transform3D(Basis(Quaternion(de.basis.orthonormalized()).slerp(Quaternion(en.basis.orthonormalized()), w)).scaled_local(esc), de.origin.lerp(en.origin, w))


## De dónde sale el rayo del puntero (global).
func punta_laser() -> Vector3:
	return piezas.laser.global_transform * Vector3(0, 0, -0.041) if piezas.has("laser") else p.posicion_ojos()


# --- El habano y los anteojos, puestos -----------------------------------------------------------

func _transform_habano() -> Transform3D:
	if p.es_local:
		var g := _giro()
		return Transform3D(g * Basis(Vector3.UP, -0.1), p._ojos_local + g * Vector3(0.02, -0.17, -0.2))
	var c := _cabeza()
	return c * Transform3D(Basis(Vector3.UP, PI - 0.28) * Basis(Vector3.RIGHT, 0.06), _boca_local + Vector3(-0.012, 0, -0.012))


func _a_la_mano(pieza: String) -> void:
	piezas[pieza].reparent(self, false)


## Los anteojos en la cara y el habano en la boca, colgados del hueso de la cabeza.
func _ponerse() -> void:
	if not piezas.has("habano") or p._cabeza_att == null:
		return
	var d := Catalogo.datos(p.clave)
	var inv := 1.0 / float(p._escala_base)
	var g: Dictionary = d.get("gafas", {})
	piezas.gafas.reparent(p._cabeza_att, false)
	piezas.gafas.transform = Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, float(g.get("giro", 0.0))) * Basis.from_scale(g.get("escala", Vector3(1.4, 1.4, 1.2))), g.get("pos", p._ojos_hueso + Vector3(0, 0, 0.09)))
	p.esconder_lentes(true)
	piezas.habano.reparent(p._cabeza_att, false)
	var t := Transform3D(Basis(Vector3.UP, PI - 0.28) * Basis(Vector3.RIGHT, 0.06), _boca_local + Vector3(-0.012, 0, -0.012))
	piezas.habano.transform = Transform3D(t.basis * inv * float(PremioModelos.ESCALA.habano), t.origin * inv)
	if p.es_local and not is_instance_valid(_habano_1p):
		var cam: Camera3D = get_viewport().get_camera_3d() if Juego.mesa == null else Juego.mesa.camara()
		_habano_1p = Catalogo.objeto("res://modelos/premios/habano.glb")
		cam.add_child(_habano_1p)
		_habano_1p.position = Vector3(0.02, -0.128, -0.1)
		_habano_1p.rotation = Vector3(0.1, -0.12, 0)
		var b := _habano_1p.find_child("Brasa", true, false) as MeshInstance3D
		b.material_override = piezas.brasa
