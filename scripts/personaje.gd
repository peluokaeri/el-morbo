extends Node3D
## Personaje sentado a la mesa, con su modelo de Blender (ver Catalogo).
## Mira hacia -Z (hacia el centro de la mesa).
##
## - La cabeza gira hacia donde mira el jugador (MiradaModifier, sincronizado por red).
## - El papelito con el número va pegado a la frente (BoneAttachment3D en el hueso "head"):
##   si no te mira, no se lo podés leer.
## - La boca se abre con la shape key "jaw_open" según el volumen de la voz.
## - Parpadea solo y cambia la cara con set_expresion().
## - La voz de ese jugador sale de su cabeza (AudioStreamPlayer3D).

var peer_id := 0
var es_local := false
var clave := ""

var _modelo: Node3D = null
var _skeleton: Skeleton3D = null
var _malla: MeshInstance3D = null
var _anim: AnimationPlayer = null
var _mirada_mod: MiradaModifier = null
var _cabeza_att: BoneAttachment3D = null
var _papel: Node3D
var _lbl_numero: Label3D
var _lbl_nombre: Label3D
var _foco_turno: SpotLight3D
var _confeti: GPUParticles3D
var _silla: Node3D
var _voz: AudioStreamPlayer3D
var _voz_playback: AudioStreamGeneratorPlayback = null

var _mirada_obj := Vector2.ZERO   ## (yaw, pitch) objetivo
var _mirada := Vector2.ZERO
var _boca_obj := 0.0
var _boca_voz := 0.0
var _boca := 0.0
var _proximo_parpadeo := 2.0
var _parpadeo := 0.0
var _expresion := ""
var _expresion_t := 0.0
var _formas: Dictionary = {}  ## nombre de shape key -> índice


func configurar(id: int, nombre: String, personaje: String, local: bool) -> void:
	peer_id = id
	es_local = local
	if _papel == null:
		_armar_fijo()
	if personaje != clave:
		clave = personaje
		_cargar_modelo()
	_lbl_nombre.text = nombre
	_lbl_nombre.visible = not local
	if _mirada_mod:
		_mirada_mod.ocultar_cabeza = local  # en primera persona no me veo la cara


## Texto del papelito. Vacío = sin papelito.
func set_cartel(texto: String, color: Color = Color(0.12, 0.1, 0.35)) -> void:
	_papel.visible = texto != "" and not es_local
	_lbl_numero.text = texto
	_lbl_numero.modulate = color


func set_resaltado(activo: bool) -> void:
	_foco_turno.visible = activo
	_lbl_nombre.modulate = Color(1, 0.85, 0.3) if activo else Color(1, 1, 1, 0.85)
	_lbl_nombre.font_size = 64 if activo else 44


## yaw: giro horizontal (0 = mirando al centro de la mesa), pitch: arriba/abajo. En radianes.
func set_mirada(yaw: float, pitch: float) -> void:
	_mirada_obj = Vector2(yaw, pitch)


func celebrar() -> void:
	_confeti.restart()
	_confeti.emitting = true
	set_expresion("smile", 2.5)


## Dónde va la cámara del jugador local (los ojos del personaje).
func posicion_ojos() -> Vector3:
	if _skeleton:
		var i := _skeleton.find_bone("head")
		if i >= 0:
			var rest := _skeleton.get_bone_global_rest(i)
			return _skeleton.global_transform * (rest.origin + Vector3(0, 0.14, 0.1))
	return global_transform * Vector3(0, 1.25, -0.05)


# --- Voz y cara ------------------------------------------------------------

## Apertura de boca que llega por red (cuando no hay voz dentro del juego, ej. Discord).
func set_boca(apertura: float) -> void:
	_boca_obj = clampf(apertura, 0.0, 1.0)


## Audio de la voz de este jugador (mono a Micro.FRECUENCIA_VOZ) para que suene desde su cabeza.
func empujar_voz(frames: PackedVector2Array, nivel: float) -> void:
	if _voz_playback == null:
		_voz.play()
		_voz_playback = _voz.get_stream_playback()
	if _voz_playback and _voz_playback.get_frames_available() >= frames.size():
		_voz_playback.push_buffer(frames)
	_boca_voz = maxf(_boca_voz, nivel)


## Cara por un rato: smile, frown, angry, sad, eyes_wide, squint.
func set_expresion(nombre: String, duracion: float = 2.0) -> void:
	_expresion = nombre
	_expresion_t = duracion


func _process(delta: float) -> void:
	if _papel == null:
		return
	_mirada = _mirada.lerp(_mirada_obj, 1.0 - exp(-delta * 10.0))
	if _mirada_mod:
		_mirada_mod.yaw = _mirada.x
		_mirada_mod.pitch = _mirada.y
	# Boca: la voz que suena manda; si no, lo que llega por red.
	_boca_voz = move_toward(_boca_voz, 0.0, delta * 3.0)
	_boca = lerpf(_boca, maxf(_boca_obj, _boca_voz), 1.0 - exp(-delta * 20.0))
	# Parpadeo
	_proximo_parpadeo -= delta
	if _proximo_parpadeo <= 0.0:
		_parpadeo = 0.16
		_proximo_parpadeo = randf_range(2.0, 6.0)
	_parpadeo = maxf(_parpadeo - delta, 0.0)
	var ojos := 1.0 - absf(_parpadeo - 0.08) / 0.08 if _parpadeo > 0.0 else 0.0
	_expresion_t = maxf(_expresion_t - delta, 0.0)
	var peso_expr := clampf(_expresion_t * 2.0, 0.0, 1.0)
	_set_forma("jaw_open", _boca * 0.9)
	_set_forma("mouth_O", _boca * 0.25)
	_set_forma("blink_L", ojos)
	_set_forma("blink_R", ojos)
	for f in ["smile", "frown", "angry", "sad", "eyes_wide", "squint"]:
		_set_forma(f, peso_expr if f == _expresion else 0.0)


func _set_forma(nombre: String, valor: float) -> void:
	if _malla and _formas.has(nombre):
		_malla.set_blend_shape_value(_formas[nombre], valor)


# --- Armado ----------------------------------------------------------------

func _cargar_modelo() -> void:
	# El papelito y la voz se guardan antes de borrar el modelo viejo
	_papel.reparent(self, false)
	_voz.reparent(self, false)
	if _modelo:
		_modelo.queue_free()
	_modelo = null
	_skeleton = null
	_malla = null
	_mirada_mod = null
	var d := Catalogo.datos(clave)
	var escena: PackedScene = load(d["escena"])
	if escena == null:
		push_error("No pude cargar el personaje " + clave)
		return
	_modelo = escena.instantiate()
	_modelo.rotation.y = PI  # el modelo mira a +Z; acá se mira a -Z
	_modelo.scale = Vector3.ONE * float(d["escala"])
	_modelo.position.y = float(d["alto"])
	add_child(_modelo)
	_skeleton = _modelo.find_child("Skeleton3D", true, false)
	for m in _modelo.find_children("*", "MeshInstance3D", true, false):
		_malla = m
		break
	_formas.clear()
	if _malla and _malla.mesh:
		for i in _malla.mesh.get_blend_shape_count():
			_formas[str(_malla.mesh.get_blend_shape_name(i))] = i
	_anim = _modelo.find_child("AnimationPlayer", true, false)
	if _anim and _anim.has_animation("sentado_idle"):
		_anim.get_animation("sentado_idle").loop_mode = Animation.LOOP_LINEAR
		_anim.play("sentado_idle")
		_anim.seek(randf() * _anim.current_animation_length)  # que no respiren todos al mismo tiempo
	if _skeleton:
		_mirada_mod = MiradaModifier.new()
		_skeleton.add_child(_mirada_mod)
		_mirada_mod.ocultar_cabeza = es_local
		# Papelito y voz pegados a la cabeza (espacio del modelo: la cara mira a +Z)
		_cabeza_att = BoneAttachment3D.new()
		_cabeza_att.bone_name = "head"
		_skeleton.add_child(_cabeza_att)
		_papel.reparent(_cabeza_att, false)
		_papel.position = d["papel"]
		_papel.rotation = Vector3(float(d["papel_giro"]), 0.0, 0.05)
		_voz.reparent(_cabeza_att, false)
		_voz.position = Vector3(0, 0.05, 0.1)
	_silla.position.y = float(d["alto"]) - 0.2


func _armar_fijo() -> void:
	_silla = Bodegon.silla(Geo.madera(Color(0.3, 0.15, 0.07), Color(0.13, 0.05, 0.02), 1, 0.4))
	_silla.position = Vector3(0, 0, 0.12)
	add_child(_silla)

	# El papelito (post-it) con el número. Mira a +Z (la cara del modelo).
	_papel = Node3D.new()
	var hoja := QuadMesh.new()
	hoja.size = Vector2(0.2, 0.14)
	var papel_mat := Geo.mat(Color(0.98, 0.93, 0.6), 0.95)
	papel_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	Geo.malla(_papel, hoja, papel_mat, Vector3.ZERO)
	Geo.caja(_papel, Vector3(0.2, 0.024, 0.002), Vector3(0, 0.058, -0.002), Geo.mat(Color(0.9, 0.85, 0.5), 0.9))  # cinta
	_lbl_numero = Label3D.new()
	_lbl_numero.font_size = 110
	_lbl_numero.pixel_size = 0.001
	_lbl_numero.outline_size = 0
	_lbl_numero.double_sided = false          # de atrás no se lee
	_lbl_numero.shaded = true
	_lbl_numero.position = Vector3(0, -0.005, 0.003)
	_lbl_numero.modulate = Color(0.12, 0.1, 0.35)
	_papel.add_child(_lbl_numero)
	_papel.visible = false
	add_child(_papel)

	# Voz: sale de la cabeza (se mueve a la cabeza cuando carga el modelo)
	_voz = AudioStreamPlayer3D.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = Micro.FRECUENCIA_VOZ
	gen.buffer_length = 0.5
	_voz.stream = gen
	_voz.unit_size = 4.0
	_voz.max_db = 6.0
	_voz.volume_db = 4.0
	_voz.position = Vector3(0, 1.3, 0)
	add_child(_voz)

	# Nombre flotando (chiquito)
	_lbl_nombre = Label3D.new()
	_lbl_nombre.font_size = 44
	_lbl_nombre.pixel_size = 0.002
	_lbl_nombre.outline_size = 14
	_lbl_nombre.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_lbl_nombre.no_depth_test = true
	_lbl_nombre.position = Vector3(0, 1.9, 0)
	add_child(_lbl_nombre)

	# Foco que lo ilumina cuando es su turno
	_foco_turno = SpotLight3D.new()
	_foco_turno.position = Vector3(0, 2.9, -0.3)
	_foco_turno.rotation.x = -PI / 2 + 0.1
	_foco_turno.light_color = Color(1.0, 0.85, 0.55)
	_foco_turno.light_energy = 8.0
	_foco_turno.spot_angle = 16.0
	_foco_turno.spot_range = 4.0
	_foco_turno.light_volumetric_fog_energy = 2.0
	_foco_turno.visible = false
	add_child(_foco_turno)

	_confeti = _crear_confeti()
	_confeti.position = Vector3(0, 1.6, 0)
	add_child(_confeti)


func _crear_confeti() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 2.5
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 50.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 3.5
	pm.gravity = Vector3(0, -3.5, 0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.angular_velocity_min = -400.0
	pm.angular_velocity_max = 400.0
	var colores := Gradient.new()
	colores.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	colores.colors = PackedColorArray([Color(1, 0.3, 0.3), Color(1, 0.85, 0.2), Color(0.3, 0.8, 1), Color(0.5, 1, 0.4), Color(1, 0.5, 0.9)])
	var tex := GradientTexture1D.new()
	tex.gradient = colores
	pm.color_initial_ramp = tex
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.03, 0.018)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = mat
	p.draw_pass_1 = quad
	return p
