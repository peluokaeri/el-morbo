extends Node
## Los eventos que se juegan entre todos (pelu, 2026-12-28): La cuenta, Lavar los platos y
## El último paga. Es hijo de Eventos ("Juntos") en todas las PC, así los rpc llegan al mismo nodo.
## El host decide todo; las demás PC muestran.
##
## - Cuenta en juego = vivo, todavía jugando el minijuego (no ganó) y conectado.
## - "Perder el turno" va por Minijuego.presos sin mutear (en la ruleta: ese turno sin objetos).

const CUENTA_MIN := 60.0
const CUENTA_MAX := 90.0
const CUENTA_TENSA := 10.0          ## los últimos segundos se ve el reloj y suena el tic tac
const CUENTA_SIN_VOLVER := 4.0      ## con dos en juego, no se la podés devolver enseguida
const CUENTA_ESCALA := 0.9         ## la carpetita real (~10 x 17 cm): a 1.5 se salía de la mesa (2026-12-29)
const CUENTA_AYUDA_SEG := 6.0       ## cuánto se ve en el medio la explicación de cómo pasarla
const CUENTA_APUNTE_MAX := 0.6      ## rad: hasta qué tan lejos del centro de la mirada cuenta como "lo mirás"
const CUENTA_ASOMA := 0.12          ## con G apretada, cuánto se corre la cuenta hacia el elegido
const PLATOS_CAPAS := 4            ## platos sucios en la pila
const PLATOS_MAX := 60.0
const ULTIMO_SEG := 8.0
const ULTIMO_SORDO_SEG := 30.0

const PJ := preload("res://scripts/personaje.gd")

var mesa: Node3D
var eventos: Node

var _gen := 0
var corriendo := ""

# La cuenta
var _cuenta_de := 0                 ## todos: quién la tiene
var _cuenta_vino := 0               ## host: de quién le llegó
var _cuenta_t := 0.0                ## host: cuándo le llegó
var _cuenta: Node3D
var _cuenta_fin := 0.0              ## host: segundo en que termina
var _apuntando := false             ## local: G apretada eligiendo a quién
var _apunte_a := 0                  ## local: a quién iría si soltás G
var _lbl_apunte: Label
var _bot_pasa := 0.0

# Platos
var _platos_de := 0
var _platos_3d: Node3D              ## la pila sobre la mesa (con la esponja)
var _platos_lista: Array = []       ## de abajo para arriba
var _plato_arriba: Node3D           ## el que se está lavando (PlatoLavable)
var _esponja: Node3D
var _esponja_local := Vector2.ZERO  ## dónde está la esponja sobre el plato (x, z de la pila)
var _esponja_visto := Vector2.ZERO
var _esponja_envio := 0.0
var _fregado := 0.0
var _toques := 0
var _platos_quedan := 0

# El último paga
var _gesto := ""
var _hicieron: Array = []           ## host: en orden
var _participan: Array = []
var _gesto_ui: UiGestoGrande
var _sordo: AudioEffectLowPassFilter
var _sordo_gen := 0


func _ready() -> void:
	set_process(true)


func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


func _en_juego(id: int) -> bool:
	var p = mesa.personaje_de(id) if mesa else null
	if p == null or p.explotado or not Red.presente(id):
		return false
	return mesa.minijuego != null and mesa.minijuego.puede_jugar(id)


func _vivos() -> Array:
	var r: Array = []
	for id in mesa.personajes:
		if not mesa.personajes[id].explotado and Red.presente(id):
			r.append(id)
	return r


## ¿Tiene sentido ahora? (lo pregunta Eventos antes de sortearlo)
func admite(clave: String) -> bool:
	if mesa == null or mesa.minijuego == null:
		return false
	match clave:
		"cuenta", "platos":
			if not mesa.minijuego.admite_policia():   # necesitan turnos (no en el impostor)
				return false
			var n := 0
			for id in mesa.personajes:
				if _en_juego(id):
					n += 1
			return n >= (2 if clave == "cuenta" else 1)
		"ultimo":
			return _vivos().size() >= 2
	return false


## Host: corre el evento entero y vuelve cuando termina.
func correr(clave: String) -> void:
	if not multiplayer.is_server():
		return
	_gen += 1
	var gen := _gen
	match clave:
		"cuenta":
			await _cuenta_host(gen)
		"platos":
			await _platos_host(gen)
		"ultimo":
			await _ultimo_host(gen)


## Se corta todo (lobby, minijuego nuevo).
func limpiar() -> void:
	_gen += 1
	corriendo = ""
	_cuenta_de = 0
	if is_instance_valid(_cuenta):
		_cuenta.queue_free()
	_cuenta = null
	_sacar_platos()
	if _gesto_ui:
		_gesto_ui.ocultar()
	_sordo_gen += 1
	_poner_sordo(false)


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


# --- La cuenta -----------------------------------------------------------------------

## Orden de las sillas (sentido horario), para saber quién es el de al lado de cada lado.
func _ronda() -> Array:
	var ids: Array = Red.jugadores.keys()
	ids.sort_custom(func(a, b): return int(Red.jugadores[a].get("asiento", 0)) < int(Red.jugadores[b].get("asiento", 0)))
	return ids


## El próximo en juego hacia ese lado (salteando a los que ganaron, murieron o se fueron).
func _siguiente(desde: int, lado: int) -> int:
	var r := _ronda()
	var i := r.find(desde)
	if i < 0:
		return 0
	for paso in range(1, r.size()):
		var id: int = r[(i + paso * lado + r.size() * 8) % r.size()]
		if id != desde and _en_juego(id):
			return id
	return 0


func _cuenta_host(gen: int) -> void:
	var en: Array = []
	for id in mesa.personajes:
		if _en_juego(id):
			en.append(id)
	if en.size() < 2:
		return
	_cuenta_vino = 0
	_cuenta_t = _ahora()
	_cuenta_fin = _ahora() + randf_range(CUENTA_MIN, CUENTA_MAX)
	_bot_pasa = _ahora() + randf_range(3.0, 9.0)
	_cuenta_inicio.rpc(eventos.elegir(en, "cuenta"), _cuenta_fin - _ahora())
	while _ahora() < _cuenta_fin:
		await _esperar(0.25)
		if gen != _gen:
			return
		var quedan := 0
		for id in mesa.personajes:
			if _en_juego(id):
				quedan += 1
		if quedan < 2:
			_cuenta_termina.rpc(0)   # se corta sin castigo
			return
		if not _en_juego(_cuenta_de):
			# Ganó o quedó afuera con la cuenta en la mano: pasa al siguiente.
			var a := _siguiente(_cuenta_de, 1)
			if a != 0:
				_pasa(a)
		elif Red.es_bot(_cuenta_de) and _ahora() > _bot_pasa:
			_bot_pasa = _ahora() + randf_range(2.0, 12.0)
			var a := _siguiente(_cuenta_de, 1 if randf() < 0.5 else -1)
			if a != 0 and not (a == _cuenta_vino and _ahora() - _cuenta_t < CUENTA_SIN_VOLVER):
				_pasa(a)
	var perdedor := _cuenta_de
	if mesa.minijuego and _en_juego(perdedor):
		mesa.minijuego.castigar_turno(perdedor)
		_cuenta_termina.rpc(perdedor)
	else:
		_cuenta_termina.rpc(0)


func _pasa(a: int) -> void:
	_bot_pasa = _ahora() + randf_range(2.0, 8.0)
	_cuenta_vino = _cuenta_de
	_cuenta_t = _ahora()
	_cuenta_pasa.rpc(_cuenta_de, a)


## El que la tiene la pasa al que eligió manteniendo G (cualquiera en juego, no solo los de al lado).
@rpc("any_peer", "call_local", "reliable")
func _srv_pasar(a: int) -> void:
	if not multiplayer.is_server() or corriendo != "cuenta":
		return
	var de := Red.remitente()
	if de == 0:
		de = 1
	if de != _cuenta_de or a == de or not _en_juego(a):
		return
	# Con dos en juego no se la podés devolver enseguida al que te la dio.
	if a == _cuenta_vino and _ahora() - _cuenta_t < CUENTA_SIN_VOLVER:
		return
	_pasa(a)


@rpc("authority", "call_local", "reliable")
func _cuenta_inicio(id: int, dur: float) -> void:
	corriendo = "cuenta"
	_cuenta_de = id
	if is_instance_valid(_cuenta):
		_cuenta.queue_free()
	_cuenta = _cargar("res://modelos/eventos/cuenta.glb", CUENTA_ESCALA)
	if _cuenta:
		mesa.add_child(_cuenta)
		var dest := _lugar_cuenta(id)
		_cuenta.global_transform = dest
		Sonidos.tocar_en("mani_cae", dest.origin, -16.0)
	_apuntando = false
	eventos.poner_indicador("", 0.0)
	# Al empezar, en el medio y un rato: cómo se pasa (después se va).
	mesa.cartel_final("Ahí va la cuenta", "Mantené G, mirá a alguien y soltá para pasársela. Clic derecho: te arrepentís", CUENTA_AYUDA_SEG)
	var gen := _gen
	await _esperar(maxf(dur - CUENTA_TENSA, 0.0))
	if gen != _gen or corriendo != "cuenta":
		return
	# Recién al final se pone tenso: reloj a la vista y tic tac.
	var t := CUENTA_TENSA
	while t > 0.0 and gen == _gen and corriendo == "cuenta":
		eventos.poner_indicador("La cuenta anda dando vueltas · %d" % ceili(t), 0.0)
		Sonidos.tocar("martillo", -14.0)
		await _esperar(1.0)
		t -= 1.0


@rpc("authority", "call_local", "reliable")
func _cuenta_pasa(de: int, a: int) -> void:
	_cuenta_de = a
	_cancelar_apunte()
	if not is_instance_valid(_cuenta):
		return
	var p = mesa.personaje_de(de)
	if p and de == Red.mi_id():
		p.mano_izq_hacia(_cuenta.global_position)
	var desde := _cuenta.global_transform
	var hasta := _lugar_cuenta(a)
	var tw := _cuenta.create_tween()
	tw.tween_method(func(k: float):
		if is_instance_valid(_cuenta):
			var x := desde.interpolate_with(hasta, k)
			x.origin.y += sin(k * PI) * 0.04
			_cuenta.global_transform = x, 0.0, 1.0, 0.55).set_trans(Tween.TRANS_SINE)
	# Apenas se escucha: la gracia es que te la pasen sin que te des cuenta.
	Sonidos.tocar_en("mani_cae", hasta.origin, -22.0)


@rpc("authority", "call_local", "reliable")
func _cuenta_termina(perdedor: int) -> void:
	if corriendo != "cuenta":
		return
	corriendo = ""
	_cancelar_apunte()
	eventos.poner_indicador("", 0.0)
	if perdedor != 0:
		Sonidos.tocar("ring", -4.0)
		var castigo := "Su próximo turno no usa objetos" if Juego.ultimo_minijuego == "ruleta" else "Pierde su próximo turno"
		if perdedor == Red.mi_id():
			mesa.cartel_final("¡La cuenta la tenías vos!", castigo.replace("Su ", "Tu ").replace("Pierde su", "Perdés tu"), 3.0)
		else:
			mesa.cartel_final("La cuenta la tenía %s" % Red.nombre_de(perdedor), castigo, 3.0)
		if is_instance_valid(_cuenta):
			var tapa: Node3D = _cuenta.find_child("Tapa", true, false)
			if tapa:
				tapa.create_tween().tween_property(tapa, "rotation:z", 2.6, 0.5)
	var c := _cuenta
	_cuenta = null
	_cuenta_de = 0
	if is_instance_valid(c):
		await _esperar(3.0)
		if is_instance_valid(c):
			c.queue_free()


## Sobre la mesa, adelante del anotador y a la derecha: entre la comida del medio y tus manos,
## sin pisar el anotador, el lápiz ni las manos. Se ve si mirás para abajo.
func _lugar_cuenta(id: int) -> Transform3D:
	var p = mesa.personaje_de(id)
	if p == null:
		return Transform3D()
	var local := Vector3(0.19, PJ.MESA_Y - 0.022, p._z_mano - 0.25)
	var b: Basis = p.global_basis.orthonormalized() * Basis(Vector3.UP, 0.35)
	return Transform3D(b.scaled(Vector3.ONE * CUENTA_ESCALA), p.global_transform * local)


func _cargar(ruta: String, escala: float) -> Node3D:
	if not ResourceLoader.exists(ruta):
		return null
	var n: Node3D = Catalogo.modelo(ruta).instantiate()
	n.scale = Vector3.ONE * escala
	return n


## Local: mantener G con la cuenta en la mano. Mientras está apretada, solo vos ves a quién iría
## (la cuenta se asoma hacia él y aparece su nombre); al mirar a otro cambia; al soltar se la pasás.
## Clic derecho o Escape cancela. Sin G no se marca nada.
func intentar_pasar() -> bool:
	if corriendo != "cuenta" or _cuenta_de != Red.mi_id():
		return false
	_apuntando = true
	_apunte_a = 0
	return true


func soltar_pasar() -> bool:
	if not _apuntando:
		return false
	var a := _apunte_a
	_cancelar_apunte()
	if a != 0 and corriendo == "cuenta" and _cuenta_de == Red.mi_id():
		_srv_pasar.rpc_id(1, a)
	return true


func cancelar_pasar() -> bool:
	if not _apuntando:
		return false
	_cancelar_apunte()
	return true


func _cancelar_apunte() -> void:
	_apuntando = false
	_apunte_a = 0
	if _lbl_apunte:
		_lbl_apunte.visible = false
	if is_instance_valid(_cuenta) and corriendo == "cuenta" and _cuenta_de != 0 and _cuenta.get_meta("asomada", false):
		_cuenta.set_meta("asomada", false)
		_cuenta.global_transform = _lugar_cuenta(_cuenta_de)


## A quién mirás: el jugador en juego cuya cabeza queda más cerca del centro de la pantalla.
func _apuntado() -> int:
	var cam: Camera3D = mesa.get_viewport().get_camera_3d()
	if cam == null:
		return 0
	var mira := -cam.global_transform.basis.z
	var mejor := 0
	var mejor_d := CUENTA_APUNTE_MAX
	for id in mesa.personajes:
		if id == Red.mi_id() or not _en_juego(id):
			continue
		var hacia: Vector3 = mesa.personajes[id].posicion_ojos() - cam.global_position
		var ang := mira.angle_to(hacia)
		if ang < mejor_d:
			mejor_d = ang
			mejor = id
	return mejor


func _apunte_cuenta() -> void:
	if not _apuntando:
		return
	if corriendo != "cuenta" or _cuenta_de != Red.mi_id() or not Input.is_physical_key_pressed(KEY_G):
		# Se soltó G sin que llegara el evento (por ejemplo, se abrió un menú): no pasa nada.
		_cancelar_apunte()
		return
	var a := _apuntado()
	_apunte_a = a
	if _lbl_apunte == null:
		_lbl_apunte = Tema.suelto("", 34)
		_lbl_apunte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lbl_apunte.set_anchors_preset(Control.PRESET_CENTER)
		_lbl_apunte.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_lbl_apunte.position.y += 70
		eventos.lienzo().add_child(_lbl_apunte)
	_lbl_apunte.visible = true
	_lbl_apunte.text = ("Se la pasás a %s" % Red.nombre_de(a)) if a != 0 else "Mirá a alguien para pasársela"
	if is_instance_valid(_cuenta):
		var aqui := _lugar_cuenta(Red.mi_id())
		if a != 0:
			var alla := _lugar_cuenta(a)
			aqui.origin = aqui.origin.lerp(alla.origin, CUENTA_ASOMA)
		_cuenta.set_meta("asomada", a != 0)
		_cuenta.global_transform = _cuenta.global_transform.interpolate_with(aqui, 0.25)


# --- Lavar los platos ---------------------------------------------------------------
# Rehecho (pelu, 2026-12-29): la pila sucia está sobre la mesa, delante del que le tocó. A él se le
# pone la cámara desde arriba y los lava con una esponja moviendo el mouse: sale la mugre, queda
# espuma, se empujan afuera los restos y el plato limpio brilla y se va al costado. Los demás lo ven
# fregar con la mano. Si le llega el turno antes de terminar, lo pierde (igual que antes).

const PlatoLavableScript := preload("res://modelos/eventos/lavar_platos/plato_lavable.gd")
const PLATO_ALTO := 0.027           ## cada plato de la pila
const PLATO_RADIO_ESPONJA := 0.12   ## hasta dónde llega la esponja desde el centro del plato
const ESPONJA_MOUSE := 0.00035      ## metros por pixel de mouse
const PLATO_LIMPIO := 0.93


func _platos_host(gen: int) -> void:
	var en: Array = []
	for id in mesa.personajes:
		if _en_juego(id):
			en.append(id)
	if en.is_empty():
		return
	var id: int = eventos.elegir(en, "platos")
	var mj = mesa.minijuego
	# Si ya es su turno no lo pierde (pierde tiempo); si no, lo pierde si le llega con los platos.
	var es_turno: bool = mj.jugador_de_turno() == id
	if not es_turno:
		mj.castigar_turno(id)
	_platos_quedan = PLATOS_CAPAS
	_platos_inicio.rpc(id)
	var hasta := _ahora() + PLATOS_MAX
	var bot_t := _ahora() + randf_range(3.0, 6.0)
	while _ahora() < hasta and _platos_quedan > 0:
		await _esperar(0.25)
		if gen != _gen:
			return
		if not _en_juego(id):
			break
		if not es_turno and not mj.salteados.has(id):
			break   # le llegó el turno con los platos encima: lo perdió
		if Red.es_bot(id) and _ahora() > bot_t:
			bot_t = _ahora() + randf_range(4.0, 8.0)
			_platos_quedan -= 1
			_platos_saco.rpc(id, _platos_quedan)
	if (_platos_quedan <= 0 or not Red.presente(id)) and not es_turno:
		mj.salteados.erase(id)   # los lavó a tiempo: no pierde nada
	_platos_fin.rpc(id)


@rpc("authority", "call_local", "reliable")
func _platos_inicio(id: int) -> void:
	corriendo = "platos"
	_platos_de = id
	_esponja_local = Vector2(0.06, 0.04)
	Sonidos.tocar("vaso", -6.0)
	if id == Red.mi_id():
		eventos.poner_indicador("Lavá los platos: mové el mouse para fregar", 0.0)
		mesa.cartel_final("Te tocó lavar los platos", "Mové el mouse para fregar con la esponja. Si te llega el turno antes de terminar, lo perdés.", 4.0)
	else:
		eventos.poner_indicador("%s está lavando los platos" % Red.nombre_de(id), 0.0)
	_armar_pila(id, PLATOS_CAPAS)


## Dónde va la pila: sobre la mesa, delante del anotador del que lava.
func _lugar_pila(id: int) -> Transform3D:
	var p = mesa.personaje_de(id)
	if p == null:
		return Transform3D()
	var local := Vector3(-0.04, PJ.MESA_Y - 0.022, p._z_mano - 0.26)
	return Transform3D(p.global_basis.orthonormalized(), p.global_transform * local)


func _armar_pila(id: int, cuantos: int) -> void:
	_sacar_pila()
	if cuantos <= 0 or not ResourceLoader.exists("res://modelos/eventos/lavar_platos/plato_sucio_1.glb"):
		return
	_platos_3d = Node3D.new()
	mesa.add_child(_platos_3d)
	_platos_3d.global_transform = _lugar_pila(id)
	_platos_lista.clear()
	for i in cuantos:
		var escena := Catalogo.modelo("res://modelos/eventos/lavar_platos/plato_sucio_%d.glb" % (i % 4 + 1))
		var pl: Node3D
		if i == cuantos - 1:
			pl = PlatoLavableScript.crear(escena)   # solo el de arriba se puede lavar
			_plato_arriba = pl
		else:
			pl = escena.instantiate()
		pl.position = Vector3(0, i * PLATO_ALTO, 0)
		pl.rotation.y = randf() * TAU
		_platos_3d.add_child(pl)
		_platos_lista.append(pl)
	var esp := Catalogo.modelo("res://modelos/eventos/lavar_platos/esponja.glb")
	if esp:
		_esponja = esp.instantiate()
		_platos_3d.add_child(_esponja)
		_mover_esponja(0.0)


## Mientras está el cartel de reglas: arma un plato de cada uno, chiquito, delante de la cámara.
## Así la mugre y su dibujo ya están listos y el evento no se tilda al empezar ni al cambiar de plato.
func precalentar() -> void:
	var cam: Camera3D = mesa.camara()
	for i in range(1, 5):
		var ruta := "res://modelos/eventos/lavar_platos/plato_sucio_%d.glb" % i
		if not ResourceLoader.exists(ruta):
			continue
		while not Catalogo.cargado(ruta):
			await get_tree().process_frame
		var pl: Node3D = PlatoLavableScript.crear(Catalogo.modelo(ruta))
		pl.scale = Vector3.ONE * 0.01
		mesa.add_child(pl)
		if cam:
			pl.global_position = cam.global_position - cam.global_basis.z * 0.6
		await _esperar(0.15)
		if is_instance_valid(pl):
			pl.queue_free()


func _sacar_pila() -> void:
	if is_instance_valid(_platos_3d):
		_platos_3d.queue_free()
	_platos_3d = null
	_plato_arriba = null
	_esponja = null
	_platos_lista.clear()


## La esponja sobre el plato de arriba, en coordenadas de la pila.
func _mover_esponja(delta: float) -> void:
	if not is_instance_valid(_esponja) or _platos_lista.is_empty():
		return
	var arriba_y := (_platos_lista.size() - 1) * PLATO_ALTO
	var r := _esponja_local.length() / PLATO_RADIO_ESPONJA
	var obj := Vector3(_esponja_local.x, arriba_y + 0.007 + r * r * 0.014, _esponja_local.y)
	_esponja.position = obj if delta <= 0.0 else _esponja.position.lerp(obj, minf(delta * 25.0, 1.0))
	var e: Node3D = _esponja.find_child("Espuma", true, false)
	if e:
		e.visible = true


## Local, el que lava: el mouse mueve la esponja (en vez de la mirada).
func al_mouse_platos(rel: Vector2) -> bool:
	if corriendo != "platos" or _platos_de != Red.mi_id() or not is_instance_valid(_plato_arriba):
		return false
	var cam := _camara_platos()
	# Mouse a la derecha = esponja a la derecha en pantalla (la cámara mira la pila desde arriba)
	var der: Vector3 = _platos_3d.global_basis.inverse() * cam.basis.x
	var arr: Vector3 = _platos_3d.global_basis.inverse() * (-cam.basis.z.cross(cam.basis.x))
	var mov := (Vector2(der.x, der.z) * rel.x - Vector2(arr.x, arr.z) * rel.y) * ESPONJA_MOUSE
	var antes := _esponja_local
	_esponja_local += mov
	if _esponja_local.length() > PLATO_RADIO_ESPONJA:
		_esponja_local = _esponja_local.normalized() * PLATO_RADIO_ESPONJA
	_fregar((_esponja_local - antes).length())
	return true


func _fregar(metros: float) -> void:
	if metros <= 0.0 or not is_instance_valid(_plato_arriba):
		return
	var p := _plato_arriba.to_local(_platos_3d.to_global(Vector3(_esponja_local.x, 0, _esponja_local.y)))
	_plato_arriba.pasar_esponja(p, 0.042, minf(metros * 12.0, 0.3))
	_fregado += metros
	if _fregado > 0.05:
		_fregado = 0.0
		Sonidos.tocar_en("fregar", _plato_arriba.global_position, -14.0 + randf() * 3.0)
	var resto: Node3D = _plato_arriba.resto_tocado(p)
	if resto:
		# Lo empuja afuera del plato con un saltito
		var hacia := Vector3(p.x - resto.position.x, 0, p.z - resto.position.z)
		hacia = (-hacia).normalized() if hacia.length() > 0.001 else Vector3.RIGHT
		var hasta := resto.position + hacia * 0.22 + Vector3(0, -0.01, 0)
		var tw := resto.create_tween()
		tw.tween_property(resto, "position", hasta, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func(): resto.visible = false)
		resto.set_meta("fuera", true)
		_plato_arriba.restos.erase(resto)
		Sonidos.tocar_en("mani_cae", _plato_arriba.global_position, -12.0)
	if _plato_arriba.limpio >= PLATO_LIMPIO and _plato_arriba.restos.is_empty() and not _plato_arriba.has_meta("listo"):
		_plato_arriba.set_meta("listo", true)
		_plato_arriba.enjuagar()
		Sonidos.tocar("brillo", -4.0)
		_srv_platos.rpc_id(1)


## La cámara del que lava: desde arriba, mirando la pila (un poco del lado de uno).
func _camara_platos() -> Transform3D:
	if not is_instance_valid(_platos_3d):
		return Transform3D()
	var arriba := _platos_3d.global_transform * Vector3(0, (maxi(_platos_lista.size(), 1) - 1) * PLATO_ALTO, 0)
	var hacia_mi: Vector3 = _platos_3d.global_basis.z   # la pila mira como el personaje: +Z es hacia él
	var pos := arriba + Vector3.UP * 0.36 + hacia_mi * 0.13
	return Transform3D(Basis.looking_at(arriba - pos, -hacia_mi), pos)


## Para la mesa: la cámara del que está lavando (o null si no).
func camara_evento() -> Variant:
	if corriendo == "platos" and _platos_de == Red.mi_id() and is_instance_valid(_platos_3d):
		return _camara_platos()
	return null


@rpc("any_peer", "call_local", "reliable")
func _srv_platos() -> void:
	if not multiplayer.is_server() or corriendo != "platos":
		return
	var de := Red.remitente()
	if de == 0:
		de = 1
	if de != _platos_de or _platos_quedan <= 0:
		return
	_platos_quedan -= 1
	_platos_saco.rpc(de, _platos_quedan)


## Un plato quedó limpio: brilla y se va al costado (los demás ven lo mismo).
@rpc("authority", "call_local", "reliable")
func _platos_saco(id: int, quedan: int) -> void:
	if not is_instance_valid(_platos_3d):
		return
	while _platos_lista.size() > quedan and not _platos_lista.is_empty():
		var pl: Node3D = _platos_lista.pop_back()
		if pl.has_method("enjuagar"):
			pl.enjuagar()
		var limpios := PLATOS_CAPAS - _platos_lista.size() - 1
		var tw := pl.create_tween()
		tw.tween_property(pl, "position", Vector3(0.3, limpios * PLATO_ALTO + 0.06, 0.02), 0.3).set_trans(Tween.TRANS_SINE)
		tw.tween_property(pl, "position:y", limpios * PLATO_ALTO, 0.15)
		if id != Red.mi_id():
			Sonidos.tocar_en("brillo", pl.global_position, -10.0)
	_esponja_local = Vector2(0.06, 0.04)
	# El que sigue arriba de la pila pasa a ser el que se lava
	if not _platos_lista.is_empty():
		var top: Node3D = _platos_lista[-1]
		if not top.has_method("pasar_esponja"):
			var lav := PlatoLavableScript.new()
			lav.position = top.position
			lav.rotation = top.rotation
			top.get_parent().remove_child(top)
			top.position = Vector3.ZERO
			top.rotation = Vector3.ZERO
			lav.add_child(top)          # antes de entrar al árbol: su _ready busca la "Mugre"
			_platos_3d.add_child(lav)
			_platos_lista[-1] = lav
			top = lav
		_plato_arriba = top
	else:
		_plato_arriba = null
		if is_instance_valid(_esponja):
			_esponja.visible = false


## El que lava manda dónde está la esponja (para que los demás lo vean fregar).
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _esponja_de(pos: Vector2) -> void:
	if Red.remitente() == _platos_de:
		_esponja_local = pos


@rpc("authority", "call_local", "reliable")
func _platos_fin(id: int) -> void:
	if corriendo == "platos":
		corriendo = ""
	eventos.poner_indicador("", 0.0)
	_sacar_platos()
	Micro.atenuar.erase(id)


func _sacar_platos() -> void:
	_sacar_pila()
	if _platos_de != 0:
		Micro.atenuar.erase(_platos_de)
	_platos_de = 0


func _paso_platos(delta: float) -> void:
	if corriendo != "platos" or _platos_de == 0 or not is_instance_valid(_platos_3d):
		return
	_mover_esponja(delta)
	var p = mesa.personaje_de(_platos_de)
	if p and is_instance_valid(_esponja) and _esponja.visible:
		p.mano_izq_hacia(_esponja.global_position)
	if _platos_de == Red.mi_id():
		_esponja_envio -= delta
		if _esponja_envio <= 0.0:
			_esponja_envio = 0.1
			_esponja_de.rpc(_esponja_local)
	elif is_instance_valid(_plato_arriba):
		# Los demás ven salir la mugre donde pasa la esponja (aproximado: no se manda la máscara)
		var mov := (_esponja_local - _esponja_visto).length()
		_esponja_visto = _esponja_local
		if mov > 0.0005:
			var pp := _plato_arriba.to_local(_platos_3d.to_global(Vector3(_esponja_local.x, 0, _esponja_local.y)))
			_plato_arriba.pasar_esponja(pp, 0.042, minf(mov * 12.0, 0.3))


func _process(delta: float) -> void:
	_apunte_cuenta()
	_paso_platos(delta)


# --- El último paga --------------------------------------------------------------------

func _ultimo_host(gen: int) -> void:
	_participan = _vivos()
	if _participan.size() < 2:
		return
	_hicieron.clear()
	var lista: Array = mesa.gestos_permitidos()
	var g: String = lista[randi() % lista.size()]
	_ultimo_inicio.rpc(g, ULTIMO_SEG)
	for id in _participan:
		if Red.es_bot(id):
			var demora := randf_range(1.0, ULTIMO_SEG + 2.0)
			get_tree().create_timer(demora).timeout.connect(func():
				if gen == _gen and corriendo == "ultimo":
					al_gesto(id, g))
	var hasta := _ahora() + ULTIMO_SEG
	while _ahora() < hasta:
		await _esperar(0.2)
		if gen != _gen:
			return
		var faltan := _participan.filter(func(i): return Red.presente(i) and not _hicieron.has(i))
		if faltan.size() <= 1:
			break
	var perdedores := _participan.filter(func(i): return Red.presente(i) and not _hicieron.has(i))
	if perdedores.is_empty() and not _hicieron.is_empty():
		perdedores = [_hicieron[-1]]
	_ultimo_fin.rpc(perdedores)


## Host: alguien hizo un gesto (lo llama la mesa al recibirlo).
func al_gesto(id: int, clave: String) -> void:
	if not multiplayer.is_server() or corriendo != "ultimo" or clave != _gesto:
		return
	if _participan.has(id) and not _hicieron.has(id):
		_hicieron.append(id)
		_ultimo_hecho.rpc(id)


@rpc("authority", "call_local", "reliable")
func _ultimo_inicio(g: String, seg: float) -> void:
	corriendo = "ultimo"
	_gesto = g
	if _gesto_ui == null:
		_gesto_ui = UiGestoGrande.new()
		eventos.lienzo().add_child(_gesto_ui)
	var nombre: String = PJ.GESTOS[g]["nombre"] if PJ.GESTOS.has(g) else g
	_gesto_ui.mostrar(g, nombre, seg)
	Sonidos.tocar("boton", -2.0)


@rpc("authority", "call_local", "reliable")
func _ultimo_hecho(id: int) -> void:
	if id == Red.mi_id() and _gesto_ui:
		_gesto_ui.hecho()


@rpc("authority", "call_local", "reliable")
func _ultimo_fin(perdedores: Array) -> void:
	corriendo = ""
	if _gesto_ui:
		_gesto_ui.ocultar()
	if perdedores.is_empty():
		return
	var nombres: Array = perdedores.map(func(i): return Red.nombre_de(i))
	if perdedores.has(Red.mi_id()):
		mesa.cartel_final("Fuiste el último", "Escuchás mal un rato", 2.5)
		_sordo_gen += 1
		var g := _sordo_gen
		_poner_sordo(true)
		await _esperar(ULTIMO_SORDO_SEG)
		if g == _sordo_gen:
			_poner_sordo(false)
	else:
		mesa.cartel_final("El último paga: " + ", ".join(nombres), "Escucha mal un rato", 2.5)


## Local: todo lo que escuchás, apagado como con algodón en los oídos.
func _poner_sordo(si: bool) -> void:
	var bus := 0
	if si and _sordo == null:
		_sordo = AudioEffectLowPassFilter.new()
		_sordo.cutoff_hz = 450.0
		AudioServer.add_bus_effect(bus, _sordo)
		AudioServer.set_bus_volume_db(bus, AudioServer.get_bus_volume_db(bus) - 4.0)
	elif not si and _sordo != null:
		for i in AudioServer.get_bus_effect_count(bus):
			if AudioServer.get_bus_effect(bus, i) == _sordo:
				AudioServer.remove_bus_effect(bus, i)
				break
		_sordo = null
		AudioServer.set_bus_volume_db(bus, AudioServer.get_bus_volume_db(bus) + 4.0)


# --- Para el que vuelve o entra a mirar en medio de un evento ---------------------------

func estado() -> Dictionary:
	return {"corriendo": corriendo, "cuenta_de": _cuenta_de, "cuenta_resta": _cuenta_fin - _ahora(),
		"platos_de": _platos_de, "platos_quedan": _platos_quedan}


func restaurar(e: Dictionary) -> void:
	match e["corriendo"]:
		"cuenta":
			_cuenta_inicio(e["cuenta_de"], e["cuenta_resta"])
		"platos":
			_platos_inicio(e["platos_de"])
			_platos_saco(e["platos_de"], e["platos_quedan"])
