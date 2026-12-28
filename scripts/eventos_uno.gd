extends Node
## Más eventos (pelu, 2026-12-28). Hijo "Uno" de Eventos en todas las PC; el host decide.
## En el sorteo: Modorra, La silla coja y Feliz cumpleaños (le tocan a uno).
## Sorpresas: Gol (sale por la radio) y Se quema la parrilla (se ve el humo).
## Cada uno se juega en la PC del que le tocó y avisa al host cómo le fue.

const PJ := preload("res://scripts/personaje.gd")

const MODORRA_SEG := 30.0
const MODORRA_CIERRA := 0.09        ## cuánto se cierran los ojos por segundo (al principio)
const MODORRA_ABRE := 0.0016        ## cuánto abre cada pixel de mouse
const MODORRA_DUERME := 8.0
const SILLA_SEG := 25.0
const SILLA_PISO := 10.0            ## segundos mirando desde el piso
const SILLA_LADEO := 0.35           ## radianes cuando está por caerse
const CUMPLE_SEG := 12.0
const CUMPLE_VELAS := 5
const CUMPLE_SOPLO := 0.35          ## segundos soplando el micrófono por vela
const CUMPLE_TOQUES := 5            ## o espacios por vela
const CUMPLE_TORTAZO := 8.0
const GOL_FESTEJO := 5.0            ## segundos para festejar (gesto o hablar)
const GOL_PECHO_FRIO := 30.0
const PARRILLA_SEG := 25.0
const VENDEDOR_SEG := 30.0           ## si no le decís que no, se queda hasta acá
const VENDEDOR_NOES := 3             ## veces que hay que negar con la cabeza
const VENDEDOR_ESCALA := 1.0
const VENDEDOR_VEL := 0.5            ## m/s caminando (sin escalar, ver LEEME de la rata)
const VENDEDOR_VEL_OFENDIDO := 0.79
const VENDEDOR_PUERTA := Vector3(3.95, 0.0, 1.7)
const NEGAR_AMPLITUD := 0.14         ## radianes de ida y vuelta que cuentan como "no"

var mesa: Node3D
var eventos: Node
var corriendo := ""
var _gen := 0

var _de := 0                        ## a quién le tocó (modorra, silla, cumple)
var _resultado := ""                ## host: lo que avisó el que le tocó

# Modorra
var _parpados: UiParpados
var _ojos := 0.0
var _durmiendo := 0.0
var _modorra_t := 0.0

# Silla
var _x := 0.0
var _v := 0.0
var _empuje := 0.0
var _silla_envio := 0.0
var _caido_hasta := 0.0

# Cumple
var _torta: Node3D
var _velas := 0
var _soplo := 0.0
var _toques := 0
var _tortazo: Node3D
var _crema: UiCrema

# Gol
var _festejaron: Array = []
var _gol_abierto := false
var _pechos: Dictionary = {}        ## id -> cartelito 3D

# Vendedor
var _rata: Node3D
var _rata_anim: AnimationPlayer
var _rata_ruta: PackedVector3Array = PackedVector3Array()
var _rata_vel := 0.0
var _rata_llego := false
var _rata_cara: Node3D               ## solo el que le tocó: la rata en la cara
var _noes := 0
var _neg_dir := 0
var _neg_ext := 0.0
var _neg_medias := 0

# Parrilla
var _humo_ui: UiHumo
var _humo := 0.0
var _humo_3d: CPUParticles3D


func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


func _vivos() -> Array:
	var r: Array = []
	for id in mesa.personajes:
		if not mesa.personajes[id].explotado and Red.jugadores.has(id):
			r.append(id)
	return r


func _yo() -> int:
	return Red.mi_id()


func admite(clave: String) -> bool:
	if mesa == null or mesa.minijuego == null:
		return false
	match clave:
		"modorra", "silla", "cumple", "parrilla":
			return _vivos().size() >= 1
		"gol":
			return _vivos().size() >= 2
		"vendedor":
			return _vivos().size() >= 1 and ResourceLoader.exists("res://modelos/eventos/rata_vendedora.glb")
	return false


## Host: corre el evento entero y vuelve cuando termina.
func correr(clave: String) -> void:
	if not multiplayer.is_server():
		return
	_gen += 1
	var gen := _gen
	var vivos := _vivos()
	if vivos.is_empty():
		return
	match clave:
		"modorra", "silla", "cumple":
			var id: int = vivos[randi() % vivos.size()]
			_resultado = ""
			_inicio.rpc(clave, id)
			var dur: float = {"modorra": MODORRA_SEG, "silla": SILLA_SEG, "cumple": CUMPLE_SEG}[clave]
			if Red.es_bot(id):
				_bot(clave, id, dur, gen)
			var hasta := _ahora() + dur
			while _ahora() < hasta and _resultado == "":
				await _esperar(0.25)
				if gen != _gen:
					return
				if not Red.jugadores.has(id) or (mesa.personaje_de(id) and mesa.personaje_de(id).explotado):
					break
			if clave == "cumple":
				_cumple_fin.rpc(id, _resultado == "sopló")
				await _esperar(CUMPLE_TORTAZO if _resultado != "sopló" else 2.5)
			elif clave == "silla" and _resultado == "cayó":
				await _esperar(maxf(_caido_hasta - _ahora(), 0.0))
			if gen != _gen:
				return
			_fin.rpc(clave, id)
		"gol":
			await _gol_host(gen)
		"vendedor":
			await _vendedor_host(gen, vivos[randi() % vivos.size()])
		"parrilla":
			_parrilla.rpc(true)
			await _esperar(PARRILLA_SEG)
			if gen != _gen:
				return
			_parrilla.rpc(false)


## Host: los bots juegan solos (a veces les va mal).
func _bot(clave: String, id: int, dur: float, gen: int) -> void:
	match clave:
		"modorra":
			if randf() < 0.4:
				await _esperar(randf_range(6.0, dur - 10.0))
				if gen == _gen:
					_srv_aviso("durmió", id)
		"silla":
			if randf() < 0.5:
				await _esperar(randf_range(5.0, dur - 3.0))
				if gen == _gen:
					_srv_aviso("cayó", id)
		"cumple":
			await _esperar(randf_range(4.0, dur + 2.0))
			if gen == _gen and corriendo == "cumple":
				_srv_aviso("sopló", id)


@rpc("any_peer", "call_local", "reliable")
func _avisar(que: String) -> void:
	if not multiplayer.is_server():
		return
	var de := multiplayer.get_remote_sender_id()
	_srv_aviso(que, de if de != 0 else 1)


func _srv_aviso(que: String, de: int) -> void:
	if de != _de or corriendo == "":
		return
	match que:
		"durmió":
			_dormido.rpc(de)
		"cayó":
			if _resultado == "":
				_resultado = "cayó"
				_caido_hasta = _ahora() + SILLA_PISO
				_se_cayo.rpc(de)
		"sopló":
			if _resultado == "":
				_resultado = "sopló"


func limpiar() -> void:
	_gen += 1
	_terminar_local()
	for id in _pechos.keys():
		_sacar_pecho(id)
	_parrilla_local(false)
	_sacar_rata()
	corriendo = ""


func _terminar_local() -> void:
	var p = mesa.personaje_de(_de) if mesa and _de != 0 else null
	if p:
		p.ladeo = 0.0
		p.caido = 0.0
		p.sueno = 0.0
	if _parpados:
		_parpados.poner(0.0)
	_ojos = 0.0
	_durmiendo = 0.0
	if is_instance_valid(_torta):
		_torta.queue_free()
	_torta = null
	_sacar_tortazo()
	_de = 0
	_gol_abierto = false


# --- Inicio y fin comunes --------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _inicio(clave: String, id: int) -> void:
	corriendo = clave
	_de = id
	var mio := id == _yo()
	var nombre := Red.nombre_de(id)
	match clave:
		"modorra":
			_ojos = 0.0
			_durmiendo = 0.0
			_modorra_t = 0.0
			if mio:
				if _parpados == null:
					_parpados = UiParpados.new()
					mesa.ui_lienzo().add_child(_parpados)
				mesa.ui_lienzo().move_child(_parpados, 0)
				eventos.poner_indicador("Modorra: mové el mouse o te dormís", 0.0)
			else:
				eventos.poner_indicador("%s se está quedando dormido" % nombre, 0.0)
		"silla":
			_x = randf_range(-0.1, 0.1)
			_v = 0.0
			_empuje = 0.0
			if mio:
				eventos.poner_indicador("La silla coja: equilibrio con A y D", 0.0)
			else:
				eventos.poner_indicador("A %s le tocó la silla coja" % nombre, 0.0)
		"cumple":
			_velas = CUMPLE_VELAS
			_soplo = 0.0
			_toques = 0
			_poner_torta(id)
			Sonidos.tocar("acierto", -4.0)
			if mio:
				eventos.poner_indicador("¡Soplá las velitas! (micrófono o Espacio)", 0.0)
			else:
				eventos.poner_indicador("%s sopla las velitas" % nombre, 0.0)


@rpc("authority", "call_local", "reliable")
func _fin(_clave: String, _id: int) -> void:
	_terminar_local()
	corriendo = ""
	eventos.poner_indicador("", 0.0)


func _process(delta: float) -> void:
	if mesa == null:
		return
	match corriendo:
		"modorra":
			_modorra(delta)
		"silla":
			_silla(delta)
		"cumple":
			_cumple(delta)
	if is_instance_valid(_rata):
		_vendedor_paso(delta)
	if _humo > 0.0 or (_humo_ui and _humo_ui.visible):
		_parrilla_paso(delta)
	_mover_pechos()


# --- Modorra -----------------------------------------------------------------------------

func _modorra(delta: float) -> void:
	var p = mesa.personaje_de(_de)
	if p == null:
		return
	_modorra_t += delta
	if _durmiendo > 0.0:
		_durmiendo = maxf(_durmiendo - delta, 0.0)
		p.sueno = move_toward(p.sueno, 1.0, delta * 1.5)
		if randf() < delta * 0.5:
			Sonidos.tocar_en("ronquido", p.posicion_ojos(), -6.0)
		if _de == _yo():
			_ojos = 1.0
			if _durmiendo <= 0.0:
				_ojos = 0.0
		if _parpados:
			_parpados.poner(_ojos if _de == _yo() else 0.0)
		return
	p.sueno = move_toward(p.sueno, 0.0, delta * 2.0)
	if _de != _yo():
		return
	# Cada vez se cierran más rápido.
	_ojos = clampf(_ojos + delta * MODORRA_CIERRA * (1.0 + _modorra_t / 12.0), 0.0, 1.0)
	p.sueno = maxf(p.sueno, _ojos * 0.35)
	if _parpados:
		_parpados.poner(_ojos)
	if _ojos >= 1.0:
		_avisar.rpc_id(1, "durmió")
		_durmiendo = MODORRA_DUERME   # para no avisar dos veces mientras llega la respuesta


## Local: el mouse te despierta (lo llama la mesa).
func al_mover(rel: Vector2) -> void:
	if corriendo == "modorra" and _de == _yo() and _durmiendo <= 0.0:
		_ojos = maxf(_ojos - rel.length() * MODORRA_ABRE, 0.0)


@rpc("authority", "call_local", "reliable")
func _dormido(id: int) -> void:
	if corriendo != "modorra" or id != _de:
		return
	_durmiendo = MODORRA_DUERME
	var p = mesa.personaje_de(id)
	if p:
		Sonidos.tocar_en("ronquido", p.posicion_ojos(), -3.0)
	if id == _yo():
		mesa.aviso_temporal("Te dormiste")
	else:
		mesa.aviso_temporal("%s se durmió en la mesa" % Red.nombre_de(id))


# --- La silla coja -----------------------------------------------------------------------

func _silla(delta: float) -> void:
	var p = mesa.personaje_de(_de)
	if p == null:
		return
	if p.caido > 0.0 or _resultado == "cayó":
		p.caido = move_toward(p.caido, 1.0, delta * 3.0)
		p.ladeo = 0.0
		return
	if _de == _yo():
		# Ráfagas que te tiran para un lado; A y D te enderezan.
		if randf() < delta * 0.6:
			_empuje = randf_range(-1.0, 1.0)
		var tecla := 0.0
		if Input.is_physical_key_pressed(KEY_A):
			tecla -= 1.0
		if Input.is_physical_key_pressed(KEY_D):
			tecla += 1.0
		_v += (_x * 1.8 + _empuje * 0.9 + tecla * 2.6) * delta
		_v *= 1.0 - 0.9 * delta
		_x += _v * delta
		p.ladeo = _x * SILLA_LADEO
		_silla_envio -= delta
		if _silla_envio <= 0.0:
			_silla_envio = 0.1
			_ladeo_de.rpc(_x)
		if absf(_x) >= 1.0:
			_avisar.rpc_id(1, "cayó")
			_x = signf(_x) * 0.99
			_v = 0.0
	else:
		p.ladeo = lerpf(p.ladeo, _x * SILLA_LADEO, minf(delta * 10.0, 1.0))


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _ladeo_de(x: float) -> void:
	if multiplayer.get_remote_sender_id() == _de:
		_x = clampf(x, -1.0, 1.0)


@rpc("authority", "call_local", "reliable")
func _se_cayo(id: int) -> void:
	var p = mesa.personaje_de(id)
	if p:
		Sonidos.tocar_en("mani_pega", p.posicion_ojos(), 0.0)
		Sonidos.tocar_en("risa", p.posicion_ojos(), -8.0)
	if id == _yo():
		mesa.aviso_temporal("Te caíste de la silla")
		mesa.sacudir_camara(0.8)
		eventos.poner_indicador("Mirás desde el piso", 0.0)
	else:
		mesa.aviso_temporal("%s se cayó de la silla" % Red.nombre_de(id))


# --- Feliz cumpleaños --------------------------------------------------------------------

func _poner_torta(id: int) -> void:
	if is_instance_valid(_torta):
		_torta.queue_free()
	_torta = null
	var p = mesa.personaje_de(id)
	if p == null or not ResourceLoader.exists("res://modelos/eventos/torta.glb"):
		return
	_torta = (load("res://modelos/eventos/torta.glb") as PackedScene).instantiate()
	mesa.add_child(_torta)
	var local := Vector3(0.0, PJ.MESA_Y - 0.035, p._z_mano - 0.12)
	_torta.global_transform = Transform3D(p.global_basis.orthonormalized(), p.global_transform * local)


func _cumple(delta: float) -> void:
	if _de != _yo() or _velas <= 0 or _resultado != "":
		return
	if Micro.hablando and Micro.nivel > 0.25:
		_soplo += delta
		if _soplo >= CUMPLE_SOPLO:
			_soplo = 0.0
			_apagar_vela()


## Local: Espacio sopla (para el que no tiene micrófono).
func intentar_soplar() -> bool:
	if corriendo != "cumple" or _de != _yo() or _velas <= 0:
		return false
	_toques += 1
	if _toques >= CUMPLE_TOQUES:
		_toques = 0
		_apagar_vela()
	return true


func _apagar_vela() -> void:
	_vela.rpc(_velas)
	if _velas <= 1:
		_avisar.rpc_id(1, "sopló")


@rpc("any_peer", "call_local", "reliable")
func _vela(n: int) -> void:
	var de := multiplayer.get_remote_sender_id()
	if de != 0 and de != _de:
		return
	_velas = mini(_velas, n - 1)
	if is_instance_valid(_torta):
		Sonidos.tocar_en("soplo", _torta.global_position, -2.0)
		var llama: Node3D = _torta.find_child("Llama_%d" % n, true, false)
		if llama:
			llama.visible = false


@rpc("authority", "call_local", "reliable")
func _cumple_fin(id: int, soplo: bool) -> void:
	eventos.poner_indicador("", 0.0)
	if soplo:
		for i in range(1, CUMPLE_VELAS + 1):
			var l: Node3D = _torta.find_child("Llama_%d" % i, true, false) if is_instance_valid(_torta) else null
			if l:
				l.visible = false
		Sonidos.tocar("acierto", -2.0)
		mesa.aviso_temporal("¡Feliz cumple, %s!" % Red.nombre_de(id) if id != _yo() else "¡Feliz cumple!")
		return
	# No llegó: tortazo en la cara.
	if is_instance_valid(_torta):
		_torta.queue_free()
	_torta = null
	var p = mesa.personaje_de(id)
	if p:
		Sonidos.tocar_en("mani_pega", p.posicion_ojos(), 2.0)
		Sonidos.tocar_en("risa", p.posicion_ojos(), -6.0)
	if id == _yo():
		mesa.aviso_temporal("¡Tortazo!")
		_crema = UiCrema.new()
		mesa.ui_lienzo().add_child(_crema)
		mesa.ui_lienzo().move_child(_crema, 0)
		_crema.tirar(CUMPLE_TORTAZO)
	elif p and p._cabeza_att and ResourceLoader.exists("res://modelos/eventos/tortazo.glb"):
		mesa.aviso_temporal("Tortazo para %s" % Red.nombre_de(id))
		_tortazo = (load("res://modelos/eventos/tortazo.glb") as PackedScene).instantiate()
		p._cabeza_att.add_child(_tortazo)
		_tortazo.position = p._papel.position if p._papel else Vector3(0, 0.12, 0.15)
		_tortazo.position.y -= 0.05


func _sacar_tortazo() -> void:
	if is_instance_valid(_tortazo):
		_tortazo.queue_free()
	_tortazo = null
	if is_instance_valid(_crema):
		_crema.queue_free()
	_crema = null


# --- Gol (sorpresa por la radio) ---------------------------------------------------------

func _gol_host(gen: int) -> void:
	var vivos := _vivos()
	_festejaron.clear()
	var previa := randf_range(3.0, 6.0)
	_gol_radio.rpc(previa)
	await _esperar(previa)
	if gen != _gen:
		return
	_gol_abierto = true
	for id in vivos:
		if Red.es_bot(id) and randf() < 0.75:
			get_tree().create_timer(randf_range(0.5, GOL_FESTEJO - 1.0)).timeout.connect(func():
				if gen == _gen and _gol_abierto and not _festejaron.has(id):
					_festejaron.append(id))
	var hasta := _ahora() + GOL_FESTEJO
	while _ahora() < hasta:
		await _esperar(0.1)
		if gen != _gen:
			return
		for id in vivos:
			if not _festejaron.has(id) and Micro.esta_hablando(id):
				_festejaron.append(id)
	_gol_abierto = false
	var frios: Array = vivos.filter(func(i): return Red.jugadores.has(i) and not _festejaron.has(i))
	_gol_fin.rpc(frios)
	await _esperar(GOL_PECHO_FRIO)
	if gen == _gen:
		_sacar_pechos.rpc()


## Host: alguien hizo un gesto (cualquiera vale para festejar).
func al_gesto(id: int, _clave: String) -> void:
	if multiplayer.is_server() and _gol_abierto and not _festejaron.has(id):
		_festejaron.append(id)


func _radio() -> Vector3:
	var esc := get_tree().current_scene
	var r: Node3D = esc.find_child("Radio", true, false) if esc else null
	return r.global_position if r else Vector3(-2.75, 1.04, -2.0)


@rpc("authority", "call_local", "reliable")
func _gol_radio(previa: float) -> void:
	corriendo = "gol"
	var donde := _radio()
	# La previa: la hinchada que crece. Después el grito con corneta.
	Sonidos.tocar_en("hinchada", donde, -10.0)
	await _esperar(previa)
	Sonidos.tocar_en("hinchada", donde, 2.0)
	Sonidos.tocar_en("corneta", donde, 0.0)
	mesa.sacudir_camara(0.15)


@rpc("authority", "call_local", "reliable")
func _gol_fin(frios: Array) -> void:
	corriendo = ""
	for id in frios:
		_poner_pecho(id)
	if frios.has(_yo()):
		mesa.aviso_temporal("No festejaste el gol: pecho frío")


func _poner_pecho(id: int) -> void:
	var p = mesa.personaje_de(id)
	if p == null or _pechos.has(id):
		return
	var l := Sprite3D.new()
	l.texture = preload("res://datos/ui/pecho_frio.png")
	l.pixel_size = 0.00085
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	l.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	mesa.add_child(l)
	_pechos[id] = l
	l.visible = id != _yo()


func _mover_pechos() -> void:
	for id in _pechos:
		var p = mesa.personaje_de(id)
		var l: Sprite3D = _pechos[id]
		if p and is_instance_valid(l):
			l.global_position = p.posicion_ojos() + Vector3(0, 0.42, 0)


@rpc("authority", "call_local", "reliable")
func _sacar_pechos() -> void:
	for id in _pechos.keys():
		_sacar_pecho(id)


func _sacar_pecho(id: int) -> void:
	if is_instance_valid(_pechos.get(id)):
		_pechos[id].queue_free()
	_pechos.erase(id)


# --- Se quema la parrilla (sorpresa: se ve el humo) ---------------------------------------

@rpc("authority", "call_local", "reliable")
func _parrilla(si: bool) -> void:
	corriendo = "parrilla" if si else ""
	_parrilla_local(si)


func _parrilla_local(si: bool) -> void:
	if si:
		if _humo_3d == null and mesa:
			_humo_3d = CPUParticles3D.new()
			_humo_3d.amount = 70
			_humo_3d.lifetime = 7.0
			_humo_3d.direction = Vector3(0.6, 1.0, 0.4)
			_humo_3d.spread = 35.0
			_humo_3d.initial_velocity_min = 0.25
			_humo_3d.initial_velocity_max = 0.6
			_humo_3d.gravity = Vector3(0.05, 0.12, 0.08)
			_humo_3d.scale_amount_min = 0.6
			_humo_3d.scale_amount_max = 1.6
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.45, 0.43, 0.42, 0.3)
			m.albedo_texture = _bocanada()
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			var q := QuadMesh.new()
			q.size = Vector2(0.9, 0.9)
			q.material = m
			_humo_3d.mesh = q
			mesa.add_child(_humo_3d)
			# Sale de la cocina, atrás del mostrador.
			_humo_3d.global_position = _radio() + Vector3(0.6, -0.2, -0.3)
		if _humo_3d:
			_humo_3d.emitting = true
		if _humo_ui == null and mesa:
			_humo_ui = UiHumo.new()
			mesa.ui_lienzo().add_child(_humo_ui)
			mesa.ui_lienzo().move_child(_humo_ui, 0)
		_humo = 0.001
		eventos.poner_indicador("Se quema la parrilla: mové el mouse o soplá para sacarte el humo", 0.0)
	else:
		if _humo_3d:
			_humo_3d.emitting = false
		_humo = 0.0
		if _humo_ui:
			_humo_ui.poner(0.0)
		if eventos:
			eventos.poner_indicador("", 0.0)


var _mouse_humo := Vector2.ZERO


## Una bocanada redonda y difusa para las partículas del humo.
static func _bocanada() -> GradientTexture2D:
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.width = 128
	g.height = 128
	return g


func _parrilla_paso(delta: float) -> void:
	if corriendo != "parrilla":
		return
	var yo = mesa.personaje_de(_yo())
	if yo == null or yo.explotado:
		_humo_ui.poner(0.0)
		return
	_humo = clampf(_humo + delta * 0.08, 0.0, 1.0)
	var mov := Input.get_last_mouse_velocity().length()
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and mov > 50.0:
		_humo = maxf(_humo - delta * mov * 0.00012, 0.0)
	if Micro.hablando and Micro.nivel > 0.25:
		_humo = maxf(_humo - delta * 0.5, 0.0)
	_humo_ui.poner(_humo)


# --- El vendedor (sorpresa: suena la puerta y entra la rata) -----------------------------

func _vendedor_host(gen: int, id: int) -> void:
	_noes = 0
	_vendedor_inicio.rpc(id)
	if Red.es_bot(id):
		for i in VENDEDOR_NOES:
			get_tree().create_timer(randf_range(9.0, 14.0) + i * randf_range(1.5, 3.5)).timeout.connect(func():
				if gen == _gen and corriendo == "vendedor":
					_srv_no(id))
	var hasta := _ahora() + VENDEDOR_SEG
	while _ahora() < hasta and _noes < VENDEDOR_NOES:
		await _esperar(0.25)
		if gen != _gen:
			return
		if not Red.jugadores.has(id) or (mesa.personaje_de(id) and mesa.personaje_de(id).explotado):
			break
	_vendedor_se_va.rpc()
	await _esperar(7.0)
	if gen == _gen:
		_vendedor_fin.rpc()


@rpc("any_peer", "call_local", "reliable")
func _decir_no() -> void:
	if multiplayer.is_server():
		var de := multiplayer.get_remote_sender_id()
		_srv_no(de if de != 0 else 1)


func _srv_no(de: int) -> void:
	if corriendo != "vendedor" or de != _de or _noes >= VENDEDOR_NOES:
		return
	_noes += 1
	_vendedor_no.rpc(_noes)


@rpc("authority", "call_local", "reliable")
func _vendedor_inicio(id: int) -> void:
	corriendo = "vendedor"
	_de = id
	_noes = 0
	_neg_dir = 0
	_neg_medias = 0
	_rata_llego = false
	_sacar_rata()
	var p = mesa.personaje_de(id)
	if p == null:
		return
	Sonidos.tocar_en("ring", VENDEDOR_PUERTA + Vector3(0, 2.0, 0), -2.0)
	Sonidos.tocar_en("clic_seco", VENDEDOR_PUERTA + Vector3(0, 1.0, 0), -4.0)
	_rata = _cargar_rata()
	if _rata == null:
		return
	mesa.add_child(_rata)
	_rata.global_position = VENDEDOR_PUERTA
	# Entra por la puerta, rodea la mesa por afuera y se para al lado del que le tocó.
	var dest_dir := Vector3(p.global_position.x, 0, p.global_position.z).normalized()
	var a1 := atan2(dest_dir.x, dest_dir.z) + 0.38
	var entrada := Vector3(2.7, 0, 1.7)
	var a0 := atan2(entrada.x, entrada.z)
	var r := 2.15
	_rata_ruta = PackedVector3Array([entrada])
	var da := wrapf(a1 - a0, -PI, PI)
	var pasos := maxi(int(absf(da) / 0.3), 1)
	for i in range(1, pasos + 1):
		var a := a0 + da * float(i) / pasos
		_rata_ruta.append(Vector3(sin(a), 0, cos(a)) * r)
	_rata_vel = VENDEDOR_VEL * VENDEDOR_ESCALA * 1.6
	_rata_anim_play("caminar", 1.6)
	if id == _yo():
		eventos.poner_indicador("Se te acerca un vendedor…", 0.0)


func _cargar_rata() -> Node3D:
	var ruta := "res://modelos/eventos/rata_vendedora.glb"
	if not ResourceLoader.exists(ruta):
		return null
	var n: Node3D = (load(ruta) as PackedScene).instantiate()
	n.scale = Vector3.ONE * VENDEDOR_ESCALA
	_rata_anim = n.find_child("AnimationPlayer", true, false)
	if _rata_anim:
		for nombre in ["parado_idle", "caminar", "ofrecer", "insistir", "caminar_ofendido", "hablar"]:
			if _rata_anim.has_animation(nombre):
				_rata_anim.get_animation(nombre).loop_mode = Animation.LOOP_LINEAR
	return n


func _rata_anim_play(nombre: String, vel := 1.0) -> void:
	if _rata_anim and _rata_anim.has_animation(nombre):
		_rata_anim.play(nombre, 0.18, vel)


func _cara_rata(forma: String, v: float) -> void:
	if not is_instance_valid(_rata):
		return
	for m in _rata.find_children("*", "MeshInstance3D", true, false):
		var i: int = m.find_blend_shape_by_name(forma)
		if i >= 0:
			m.set_blend_shape_value(i, v)


func _vendedor_paso(delta: float) -> void:
	var p = mesa.personaje_de(_de)
	# Camina por la ruta.
	if _rata_ruta.size() > 0:
		var obj := _rata_ruta[0]
		var d := obj - _rata.global_position
		d.y = 0.0
		var paso := _rata_vel * delta
		if d.length() <= paso:
			_rata.global_position = obj
			_rata_ruta.remove_at(0)
		else:
			_rata.global_position += d.normalized() * paso
		if d.length() > 0.01:
			var mira := atan2(d.x, d.z)   # la rata mira a +Z
			_rata.rotation.y = lerp_angle(_rata.rotation.y, mira, minf(delta * 8.0, 1.0))
		if _rata_ruta.is_empty():
			if corriendo == "vendedor" and not _rata_llego:
				_al_llegar()
			elif corriendo != "vendedor":
				_sacar_rata()
				return
	elif p and corriendo == "vendedor":
		# Parada al lado, mirando al que le quiere vender.
		var a: Vector3 = p.global_position - _rata.global_position
		_rata.rotation.y = lerp_angle(_rata.rotation.y, atan2(a.x, a.z), minf(delta * 5.0, 1.0))
	# En la cara del que le tocó: lo sigue a donde mire.
	if is_instance_valid(_rata_cara):
		var cam := get_viewport().get_camera_3d()
		if cam:
			var adelante := -cam.global_basis.z
			adelante.y = 0.0
			adelante = adelante.normalized()
			var pos := cam.global_position + adelante * (0.95 - 0.12 * _noes)
			pos.y = cam.global_position.y - 1.16 * VENDEDOR_ESCALA
			_rata_cara.global_position = pos
			_rata_cara.rotation.y = atan2(-adelante.x, -adelante.z)
		_negar(delta)


func _al_llegar() -> void:
	_rata_llego = true
	if _rata_anim:
		_rata_anim.play("abrir_valija", 0.18)
		_rata_anim.queue("ofrecer")
	_cara_rata("smile", 0.8)
	if _de == _yo():
		# El que le tocó la ve en la cara; la de al lado de la silla la ven los demás.
		_rata.visible = false
		_rata_cara = _cargar_rata()
		if _rata_cara:
			mesa.add_child(_rata_cara)
			_rata_anim = _rata_cara.find_child("AnimationPlayer", true, false)
			_rata_anim.play("abrir_valija", 0.18)
			_rata_anim.queue("ofrecer")
			for m in _rata_cara.find_children("*", "MeshInstance3D", true, false):
				var i: int = m.find_blend_shape_by_name("smile")
				if i >= 0:
					m.set_blend_shape_value(i, 0.8)
		eventos.poner_indicador("Negá con la cabeza para que se vaya", 0.0)
		_neg_ext = mesa._yaw
	else:
		eventos.poner_indicador("Le quieren vender medias a %s" % Red.nombre_de(_de), 0.0)


## Local: mirar a un lado y al otro cuenta como un "no".
func _negar(_delta: float) -> void:
	if _de != _yo() or _noes >= VENDEDOR_NOES:
		return
	var y: float = mesa._yaw
	var dif := y - _neg_ext
	if _neg_dir == 0:
		if absf(dif) > NEGAR_AMPLITUD:
			_neg_dir = int(signf(dif))
			_neg_ext = y
	elif signf(dif) == _neg_dir:
		_neg_ext = y   # sigue para el mismo lado
	elif absf(dif) > NEGAR_AMPLITUD:
		_neg_dir = -_neg_dir
		_neg_ext = y
		_neg_medias += 1
		if _neg_medias % 2 == 0:
			_decir_no.rpc_id(1)


@rpc("authority", "call_local", "reliable")
func _vendedor_no(n: int) -> void:
	_noes = n
	if n >= VENDEDOR_NOES:
		return
	# Cada "no" se acerca un paso más.
	for r in [_rata, _rata_cara]:
		if is_instance_valid(r):
			var ap: AnimationPlayer = r.find_child("AnimationPlayer", true, false)
			if ap and ap.has_animation("insistir"):
				ap.play("insistir", 0.18)
	_cara_rata("eyes_wide", 0.8)
	_cara_rata("sad", 0.5)
	if is_instance_valid(_rata) and mesa.personaje_de(_de):
		var hacia: Vector3 = mesa.personaje_de(_de).global_position - _rata.global_position
		hacia.y = 0.0
		_rata.global_position += hacia.normalized() * 0.15
	Sonidos.tocar_en("hum_que", _rata.global_position + Vector3(0, 1.1, 0) if is_instance_valid(_rata) else Vector3.ZERO, -2.0)


@rpc("authority", "call_local", "reliable")
func _vendedor_se_va() -> void:
	corriendo = "vendedor_sale"
	eventos.poner_indicador("", 0.0)
	if is_instance_valid(_rata_cara):
		_rata_cara.queue_free()
	_rata_cara = null
	if not is_instance_valid(_rata):
		return
	_rata.visible = true
	_rata_anim = _rata.find_child("AnimationPlayer", true, false)
	_cara_rata("smile", 0.0)
	_cara_rata("sad", 0.0)
	_cara_rata("angry", 0.8)
	_cara_rata("frown", 1.0)
	Sonidos.tocar_en("hum_no", _rata.global_position + Vector3(0, 1.1, 0), 0.0)
	if _rata_anim:
		_rata_anim.play("ofendido", 0.18)
	await _esperar(2.5)
	if not is_instance_valid(_rata):
		return
	_rata_ruta = PackedVector3Array([Vector3(2.7, 0, 1.7), VENDEDOR_PUERTA])
	_rata_vel = VENDEDOR_VEL_OFENDIDO * VENDEDOR_ESCALA * 1.4
	_rata_anim_play("caminar_ofendido", 1.4)


@rpc("authority", "call_local", "reliable")
func _vendedor_fin() -> void:
	if corriendo.begins_with("vendedor"):
		corriendo = ""
	_sacar_rata()
	_de = 0


func _sacar_rata() -> void:
	if is_instance_valid(_rata):
		_rata.queue_free()
	_rata = null
	if is_instance_valid(_rata_cara):
		_rata_cara.queue_free()
	_rata_cara = null
	_rata_ruta = PackedVector3Array()
