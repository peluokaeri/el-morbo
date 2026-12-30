extends Node3D
## Un jugador parado en el lobby (antes de sentarse a la mesa).
## Mira a -Z (hacia la cámara del lobby), igual que el Personaje.
## Brazos abajo con el mismo MiradaModifier, se balancea un poquito, parpadea
## y mueve la boca con la voz (la voz sale de su cabeza).

var peer_id := 0
var clave := ""

var _modelo: Node3D = null
var _malla: MeshInstance3D = null
var _mod: MiradaModifier = null
var _formas: Dictionary = {}
var _voz: AudioStreamPlayer3D
var _voz_cola: VozCola = null
var _boca_obj := 0.0
var _boca_voz := 0.0
var _boca := 0.0
var _t := 0.0
var _parpadeo := 0.0
var _proximo_parpadeo := 1.5
var _sonrisa := 0.0


func _init() -> void:
	_t = randf() * 10.0
	_voz = AudioStreamPlayer3D.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = Micro.FRECUENCIA_VOZ
	gen.buffer_length = 0.5
	_voz.stream = gen
	_voz.bus = Micro.BUS_VOCES
	_voz.unit_size = 4.0
	_voz.max_db = 6.0
	_voz.volume_db = 4.0
	_voz.panning_strength = 0.8
	_voz.position = Vector3(0, 1.4, 0)
	add_child(_voz)


func configurar(id: int, personaje: String) -> void:
	peer_id = id
	if id != Red.mi_id():
		_voz.bus = Micro.bus_jugador(id)   # su volumen también vale acá
	if personaje == clave and _modelo != null:
		return
	clave = personaje
	if _modelo:
		_modelo.queue_free()
	_modelo = null
	_mod = null
	_malla = null
	var d := Catalogo.datos(clave)
	var escena: PackedScene = Catalogo.modelo(d["escena"])
	if escena == null:
		return
	_modelo = escena.instantiate()
	_modelo.rotation.y = PI
	_modelo.scale = Vector3.ONE * float(d["escala"])
	add_child(_modelo)
	var anim: AnimationPlayer = _modelo.find_child("AnimationPlayer", true, false)
	if anim:
		anim.stop()  # parado: la pose de reposo, no la de sentado
	var sk: Skeleton3D = _modelo.find_child("Skeleton3D", true, false)
	for m in _modelo.find_children("*", "MeshInstance3D", true, false):
		_malla = m
		break
	_formas.clear()
	if _malla and _malla.mesh:
		for i in _malla.mesh.get_blend_shape_count():
			_formas[str(_malla.mesh.get_blend_shape_name(i))] = i
	if sk:
		sk.reset_bone_poses()
		_mod = MiradaModifier.new()
		_mod.personaje = self
		sk.add_child(_mod)
		_brazos_abajo(sk)
		for i in 5:
			_mod.dedos_r[i] = 0.3
			_mod.dedos_l[i] = 0.3
	_sonrisa = 1.0  # sonríe al aparecer


## Calcula dónde quedan las manos con los brazos colgando al costado.
func _brazos_abajo(sk: Skeleton3D) -> void:
	if not is_inside_tree():
		return
	var a_mio := global_transform.affine_inverse() * sk.global_transform
	for lado in ["R", "L"]:
		var b1 := sk.find_bone("upper_arm." + lado)
		var b2 := sk.find_bone("forearm." + lado)
		var b3 := sk.find_bone("hand." + lado)
		if b1 < 0 or b2 < 0 or b3 < 0:
			continue
		var hombro := a_mio * sk.get_bone_global_rest(b1).origin
		var codo := a_mio * sk.get_bone_global_rest(b2).origin
		var mano := a_mio * sk.get_bone_global_rest(b3).origin
		var largo := hombro.distance_to(codo) + codo.distance_to(mano)
		var x := hombro.x + signf(hombro.x) * 0.07
		var obj := Vector3(x, hombro.y - largo * 0.93, hombro.z - 0.04)
		var polo := Vector3(hombro.x * 2.5, hombro.y - largo * 0.5, hombro.z + 0.5)
		if lado == "R":
			_mod.mano_r = obj
			_mod.codo_r = polo
		else:
			_mod.mano_l = obj
			_mod.codo_l = polo


func _ready() -> void:
	if _modelo:
		var sk: Skeleton3D = _modelo.find_child("Skeleton3D", true, false)
		if sk and _mod:
			_brazos_abajo(sk)


# --- Misma API que el Personaje (voz, boca) para que el micrófono funcione igual ---

func set_mirada(_yaw: float, _pitch: float) -> void:
	pass


func set_boca(apertura: float) -> void:
	_boca_obj = clampf(apertura, 0.0, 1.0)


func empujar_voz(frames: PackedVector2Array, nivel: float, perdidos: int = 0) -> void:
	if _voz_cola == null:
		_voz.play()
		_voz_cola = VozCola.new(_voz.get_stream_playback(), Micro.FRECUENCIA_VOZ)
	_voz_cola.empujar(frames, perdidos)
	_boca_voz = maxf(_boca_voz, nivel)


func _process(delta: float) -> void:
	_t += delta
	if _voz_cola:
		_voz_cola.actualizar(delta)
	_boca_voz = move_toward(_boca_voz, 0.0, delta * 3.0)
	_boca = lerpf(_boca, maxf(_boca_obj, _boca_voz), 1.0 - exp(-delta * 20.0))
	_sonrisa = maxf(_sonrisa - delta * 0.5, 0.0)
	_proximo_parpadeo -= delta
	if _proximo_parpadeo <= 0.0:
		_parpadeo = 0.16
		_proximo_parpadeo = randf_range(2.0, 5.0)
	_parpadeo = maxf(_parpadeo - delta, 0.0)
	var ojos := 1.0 - absf(_parpadeo - 0.08) / 0.08 if _parpadeo > 0.0 else 0.0
	_forma("jaw_open", _boca * 0.9)
	_forma("mouth_O", _boca * 0.25)
	_forma("blink_L", ojos)
	_forma("blink_R", ojos)
	_forma("smile", clampf(_sonrisa * 2.0, 0.0, 1.0))
	if _mod:
		# Se balancea un poco y mira apenas para los costados: no queda duro como estatua.
		_mod.yaw = sin(_t * 0.4) * 0.15
		_mod.pitch = -0.05 + sin(_t * 0.7) * 0.03
	if _modelo:
		_modelo.rotation.z = sin(_t * 0.9) * 0.015


func _forma(nombre: String, valor: float) -> void:
	if _malla and _formas.has(nombre):
		_malla.set_blend_shape_value(_formas[nombre], valor)
