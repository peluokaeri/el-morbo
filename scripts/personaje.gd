extends Node3D
## Personaje sentado a la mesa, con su modelo de Blender (ver Catalogo).
## Mira hacia -Z (hacia el centro de la mesa), +X es su derecha.
##
## - La cabeza gira hacia donde mira el jugador (MiradaModifier, sincronizado por red).
## - Las manos van apoyadas en la mesa (IK) y cada tanto hace gestos: golpea con los dedos,
##   cruza los brazos, se apoya el mentón. Cuando habla, gesticula con la derecha.
## - Adelante suyo, sobre la mesa, tiene un anotador. Para adivinar agarra la hoja
##   con la mano derecha y se la pone adelante de la cara (todos lo ven).
## - El papelito con el número va pegado a la frente (hueso "head").
## - Boca (jaw_open) con la voz, parpadeo y caras. La voz sale de su cabeza.

const MESA_Y := 0.805          ## altura de las muñecas apoyadas en el mantel

var peer_id := 0
var es_local := false
var clave := ""

var _modelo: Node3D = null
var _skeleton: Skeleton3D = null
var _malla: MeshInstance3D = null
var _anim: AnimationPlayer = null
var _mod: MiradaModifier = null
var _cabeza_att: BoneAttachment3D = null
var _papel: Node3D
var _lbl_numero: Label3D
var _lbl_nombre: Label3D
var _foco: SpotLight3D
var _confeti: GPUParticles3D
var _silla: Node3D
var _voz: AudioStreamPlayer3D
var _voz_playback: AudioStreamGeneratorPlayback = null

# Anotador y hoja
var _anotador: Node3D
var _lbl_anotador: Label3D
var _lbl_intentos: Label3D
var _prompt: Label3D
var _hoja: Node3D
var _lbl_hoja_frente: Label3D
var _lbl_hoja_dorso: Label3D
var _estado_papel := ""        ## "", "agarrando", "leyendo", "mostrando", "dejando"
var _t_papel := 0.0

# Gestos
var _gesto := "mesa"           ## mesa, cruzado, menton
var _t_gesto := 4.0
var _tamborileo := 0.0         ## segundos que le quedan golpeando con los dedos
var _mano_tambor := "R"
var _mano_r := Vector3.ZERO
var _mano_l := Vector3.ZERO
var _codo_r := Vector3.ZERO
var _codo_l := Vector3.ZERO
var _ojos_local := Vector3(0, 1.25, -0.05)
var _z_mano := -0.38
var _z_pecho := -0.22
var _t := 0.0

var _mirada_obj := Vector2.ZERO
var _mirada := Vector2.ZERO
var _boca_obj := 0.0
var _boca_voz := 0.0
var _boca := 0.0
var _proximo_parpadeo := 2.0
var _parpadeo := 0.0
var _expresion := ""
var _expresion_t := 0.0
var _formas: Dictionary = {}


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
	if _mod:
		_mod.ocultar_cabeza = local


# --- Papelito en la frente ---------------------------------------------------

## Texto del papelito de la frente. Vacío = sin papelito.
func set_cartel(texto: String, color: Color = Color(0.12, 0.1, 0.35)) -> void:
	_papel.visible = texto != "" and not es_local
	_lbl_numero.text = texto
	_lbl_numero.modulate = color


## Foco de luz arriba (cuando está adivinando).
func set_resaltado(activo: bool) -> void:
	_foco.visible = activo


func set_mirada(yaw: float, pitch: float) -> void:
	_mirada_obj = Vector2(yaw, pitch)


func celebrar() -> void:
	_confeti.restart()
	_confeti.emitting = true
	set_expresion("smile", 3.0)


func posicion_ojos() -> Vector3:
	if _skeleton:
		var i := _skeleton.find_bone("head")
		if i >= 0:
			var rest := _skeleton.get_bone_global_rest(i)
			return _skeleton.global_transform * (rest.origin + Vector3(0, 0.14, 0.1))
	return global_transform * Vector3(0, 1.25, -0.05)


# --- Anotador y hoja -----------------------------------------------------------

func posicion_anotador() -> Vector3:
	return _anotador.global_position


## Texto del anotador: intentos que quedan (lo ven todos).
func set_intentos(restantes: int, maximo: int) -> void:
	if maximo <= 0:
		_lbl_intentos.text = ""
		return
	var t := ""
	for i in maximo:
		t += "● " if i < restantes else "○ "
	_lbl_intentos.text = t.strip_edges()


func set_texto_anotador(texto: String, color: Color = Color(0.15, 0.12, 0.35)) -> void:
	_lbl_anotador.text = texto
	_lbl_anotador.modulate = color


func mostrar_prompt(visible_: bool) -> void:
	_prompt.visible = visible_ and es_local


func puede_agarrar() -> bool:
	return _estado_papel == ""


func agarrar_papel() -> void:
	_estado_papel = "agarrando"
	_t_papel = 0.0
	_gesto = "mesa"
	_lbl_hoja_frente.text = "_"
	_lbl_hoja_dorso.text = ""
	_lbl_hoja_dorso.modulate = Color(0.1, 0.1, 0.3)
	_hoja.visible = true
	set_resaltado(true)


## Lo que el jugador va escribiendo (solo lo ve él: está del lado de adentro de la hoja).
func escribir(texto: String) -> void:
	_lbl_hoja_frente.text = texto if texto != "" else "_"


func mostrar_resultado(valor: int, acerto: bool) -> void:
	var txt := "%d %s" % [valor, "✔" if acerto else "✘"]
	var col := Color(0.05, 0.45, 0.1) if acerto else Color(0.75, 0.08, 0.05)
	_lbl_hoja_dorso.text = txt
	_lbl_hoja_dorso.modulate = col
	_lbl_hoja_frente.text = txt
	_estado_papel = "mostrando"
	_t_papel = 0.0
	_hoja.visible = true
	if acerto:
		celebrar()
	else:
		set_expresion("angry" if randf() < 0.5 else "frown", 2.5)


func soltar_papel() -> void:
	if _estado_papel != "":
		_estado_papel = "dejando"
		_t_papel = 0.0
	set_resaltado(false)


# --- Voz y cara ------------------------------------------------------------

func set_boca(apertura: float) -> void:
	_boca_obj = clampf(apertura, 0.0, 1.0)


func empujar_voz(frames: PackedVector2Array, nivel: float) -> void:
	if _voz_playback == null:
		_voz.play()
		_voz_playback = _voz.get_stream_playback()
	if _voz_playback and _voz_playback.get_frames_available() >= frames.size():
		_voz_playback.push_buffer(frames)
	_boca_voz = maxf(_boca_voz, nivel)


## smile, frown, angry, sad, eyes_wide, squint
func set_expresion(nombre: String, duracion: float = 2.0) -> void:
	_expresion = nombre
	_expresion_t = duracion


# --- Cada frame ----------------------------------------------------------------

func _process(delta: float) -> void:
	if _papel == null:
		return
	_t += delta
	_mirada = _mirada.lerp(_mirada_obj, 1.0 - exp(-delta * 10.0))
	_boca_voz = move_toward(_boca_voz, 0.0, delta * 3.0)
	_boca = lerpf(_boca, maxf(_boca_obj, _boca_voz), 1.0 - exp(-delta * 20.0))
	_cara(delta)
	_gestos(delta)
	_papel_en_mano(delta)
	if _mod:
		_mod.yaw = _mirada.x
		_mod.pitch = _mirada.y
		_mod.mano_r = _mano_r
		_mod.mano_l = _mano_l
		_mod.codo_r = _codo_r
		_mod.codo_l = _codo_l


func _cara(delta: float) -> void:
	_proximo_parpadeo -= delta
	if _proximo_parpadeo <= 0.0:
		_parpadeo = 0.16
		_proximo_parpadeo = randf_range(2.0, 6.0)
	_parpadeo = maxf(_parpadeo - delta, 0.0)
	var ojos := 1.0 - absf(_parpadeo - 0.08) / 0.08 if _parpadeo > 0.0 else 0.0
	_expresion_t = maxf(_expresion_t - delta, 0.0)
	var peso := clampf(_expresion_t * 2.0, 0.0, 1.0)
	_set_forma("jaw_open", _boca * 0.9)
	_set_forma("mouth_O", _boca * 0.25)
	_set_forma("blink_L", ojos)
	_set_forma("blink_R", ojos)
	for f in ["smile", "frown", "angry", "sad", "eyes_wide", "squint"]:
		_set_forma(f, peso if f == _expresion else 0.0)


func _gestos(delta: float) -> void:
	var ocupado := _estado_papel != ""
	# Elegir gesto cada tanto
	_t_gesto -= delta
	if _t_gesto <= 0.0 and not ocupado:
		if _gesto != "mesa":
			_gesto = "mesa"
			_t_gesto = randf_range(5.0, 12.0)
		else:
			var r := randf()
			_gesto = "cruzado" if r < 0.35 else ("menton" if r < 0.6 else "mesa")
			_t_gesto = randf_range(4.0, 8.0)
			if _gesto == "mesa":
				_tamborileo = randf_range(1.2, 2.5)
				_mano_tambor = "R" if randf() < 0.5 else "L"
	if ocupado:
		_gesto = "mesa"
	var oy := _ojos_local.y
	var mr := Vector3(0.17, MESA_Y, _z_mano)
	var ml := Vector3(-0.17, MESA_Y, _z_mano)
	var cr := Vector3(0.7, 0.75, 0.15)
	var cl := Vector3(-0.7, 0.75, 0.15)
	match _gesto:
		"cruzado":
			mr = Vector3(-0.04, 0.9, _z_pecho - 0.06)
			ml = Vector3(0.05, 0.94, _z_pecho - 0.03)
			cr = Vector3(0.6, 0.1, -0.4)
			cl = Vector3(-0.6, 0.1, -0.4)
		"menton":
			mr = Vector3(0.03, oy - 0.17, _z_pecho - 0.12)
			cr = Vector3(0.3, 0.3, -0.8)
	# Gesticula con la derecha cuando habla
	if _gesto == "mesa" and not ocupado and _boca > 0.2:
		mr += Vector3(-0.02, 0.06 + 0.04 * sin(_t * 7.0), 0.02)
	# Respira: las manos se mueven un poquito
	mr += Vector3(sin(_t * 0.7) * 0.01, 0, cos(_t * 0.5) * 0.01)
	ml += Vector3(sin(_t * 0.6 + 1.0) * 0.01, 0, cos(_t * 0.45 + 2.0) * 0.01)
	var k := 1.0 - exp(-delta * 5.0)
	if not ocupado:
		_mano_r = _mano_r.lerp(mr, k)
		_codo_r = _codo_r.lerp(cr, k)
	_mano_l = _mano_l.lerp(ml, k)
	_codo_l = _codo_l.lerp(cl, k)
	# Dedos: golpecitos en la mesa, y los mueve un poco siempre
	_tamborileo = maxf(_tamborileo - delta, 0.0)
	if _mod:
		for i in 4:
			var tambor := 0.0
			if _tamborileo > 0.0 and _gesto == "mesa":
				tambor = -0.55 * maxf(0.0, sin(_t * 11.0 - float(i) * 0.9))
			var nervio := sin(_t * (1.3 + i * 0.4) + peer_id + i) * 0.06
			if _mano_tambor == "R":
				_mod.dedos_r[i] = tambor + nervio
				_mod.dedos_l[i] = nervio * 0.7
			else:
				_mod.dedos_l[i] = tambor + nervio
				_mod.dedos_r[i] = nervio * 0.7
		if _estado_papel in ["leyendo", "mostrando"]:
			for i in 4:
				_mod.dedos_r[i] = 0.5  # sostiene la hoja


func _papel_en_mano(delta: float) -> void:
	var oy := _ojos_local.y
	var pad := _anotador.position + Vector3(0, 0.03, 0.02)
	var leer := Vector3(0.05, oy - 0.14, -0.3)
	var mostrar := Vector3(0.0, oy - 0.04, -0.42)
	var k := 1.0 - exp(-delta * 9.0)
	_t_papel += delta
	var objetivo := _mano_r
	var plano := 0.0   # 1 = hoja acostada en la mesa, 0 = parada
	match _estado_papel:
		"agarrando":
			objetivo = pad
			plano = 1.0
			if _t_papel > 0.35:
				_estado_papel = "leyendo"
				_t_papel = 0.0
		"leyendo":
			objetivo = leer
		"mostrando":
			objetivo = mostrar + Vector3(0, sin(_t_papel * 3.0) * 0.01, 0)
			if _t_papel > 3.0:
				_estado_papel = "dejando"
				_t_papel = 0.0
		"dejando":
			objetivo = pad
			plano = 1.0
			if _t_papel > 0.45:
				_estado_papel = ""
				_hoja.visible = false
				set_resaltado(false)
		_:
			return
	_mano_r = _mano_r.lerp(objetivo, k)
	_codo_r = _codo_r.lerp(Vector3(0.55, 0.55, 0.0), k)
	# La hoja va en la punta de los dedos
	var adelante := Vector3(0, 0.02, -0.12) if plano < 0.5 else Vector3(0, -0.02, -0.08)
	_hoja.position = _hoja.position.lerp(_mano_r + adelante, k * 1.5)
	var giro := lerpf(0.0, -PI / 2, plano)
	_hoja.rotation.x = lerp_angle(_hoja.rotation.x, giro + 0.15, k)


func _set_forma(nombre: String, valor: float) -> void:
	if _malla and _formas.has(nombre):
		_malla.set_blend_shape_value(_formas[nombre], valor)


# --- Armado ----------------------------------------------------------------

func _cargar_modelo() -> void:
	_papel.reparent(self, false)
	_voz.reparent(self, false)
	if _modelo:
		_modelo.queue_free()
	_modelo = null
	_skeleton = null
	_malla = null
	_mod = null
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
	_z_mano = float(d.get("mano_z", -0.38))
	_z_pecho = float(d.get("pecho_z", -0.22))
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
		_anim.seek(randf() * _anim.current_animation_length)
	if _skeleton:
		_mod = MiradaModifier.new()
		_mod.personaje = self
		_skeleton.add_child(_mod)
		_mod.ocultar_cabeza = es_local
		_cabeza_att = BoneAttachment3D.new()
		_cabeza_att.bone_name = "head"
		_skeleton.add_child(_cabeza_att)
		_papel.reparent(_cabeza_att, false)
		_papel.position = d["papel"]
		_papel.rotation = Vector3(float(d["papel_giro"]), 0.0, 0.05)
		_voz.reparent(_cabeza_att, false)
		_voz.position = Vector3(0, 0.05, 0.1)
	_silla.position.y = float(d["alto"]) - 0.2
	_ojos_local = to_local(posicion_ojos()) if is_inside_tree() else Vector3(0, 1.25, -0.05)
	_anotador.position = Vector3(0.0, 0.779, _z_mano - 0.07)
	_mano_r = Vector3(0.17, MESA_Y, _z_mano)
	_mano_l = Vector3(-0.17, MESA_Y, _z_mano)
	_codo_r = Vector3(0.7, 0.75, 0.15)
	_codo_l = Vector3(-0.7, 0.75, 0.15)


func _armar_fijo() -> void:
	_silla = Bodegon.silla(Geo.madera(Color(0.3, 0.15, 0.07), Color(0.13, 0.05, 0.02), 1, 0.4))
	_silla.position = Vector3(0, 0, 0.12)
	add_child(_silla)

	# Papelito (post-it) de la frente. Mira a +Z (la cara del modelo).
	_papel = Node3D.new()
	var hoja := QuadMesh.new()
	hoja.size = Vector2(0.2, 0.14)
	var papel_mat := Geo.mat(Color(0.98, 0.93, 0.6), 0.95)
	papel_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	Geo.malla(_papel, hoja, papel_mat, Vector3.ZERO)
	Geo.caja(_papel, Vector3(0.2, 0.024, 0.002), Vector3(0, 0.058, -0.002), Geo.mat(Color(0.9, 0.85, 0.5), 0.9))
	_lbl_numero = _label(110, 0.001, false)
	_lbl_numero.position = Vector3(0, -0.005, 0.003)
	_papel.add_child(_lbl_numero)
	_papel.visible = false
	add_child(_papel)

	# Anotador sobre la mesa, con lápiz
	_anotador = Node3D.new()
	add_child(_anotador)
	var blanco := Geo.mat(Color(0.93, 0.91, 0.85), 0.9)
	Geo.caja(_anotador, Vector3(0.15, 0.012, 0.11), Vector3(0, 0.006, 0), blanco)
	Geo.caja(_anotador, Vector3(0.15, 0.006, 0.012), Vector3(0, 0.013, -0.05), Geo.mat(Color(0.5, 0.1, 0.08), 0.6))  # espiral/tapa
	var lapiz := Geo.cilindro(_anotador, 0.004, 0.004, 0.13, Vector3(0.105, 0.006, 0.0), Geo.mat(Color(0.95, 0.75, 0.15), 0.6), Vector3(PI / 2, 0.25, 0))
	lapiz.name = "Lapiz"
	_lbl_anotador = _label(40, 0.001, false)
	_lbl_anotador.rotation.x = -PI / 2
	_lbl_anotador.position = Vector3(0, 0.0125, 0.005)
	_anotador.add_child(_lbl_anotador)
	_lbl_intentos = _label(34, 0.001, false)
	_lbl_intentos.rotation.x = -PI / 2
	_lbl_intentos.position = Vector3(0, 0.0125, 0.035)
	_lbl_intentos.modulate = Color(0.6, 0.1, 0.08)
	_anotador.add_child(_lbl_intentos)
	_prompt = Label3D.new()
	_prompt.text = "[E]  Adivinar"
	_prompt.font_size = 30
	_prompt.pixel_size = 0.0012
	_prompt.outline_size = 10
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.modulate = Color(1, 0.92, 0.7)
	_prompt.position = Vector3(0, 0.09, 0)
	_prompt.visible = false
	_anotador.add_child(_prompt)

	# La hoja que se agarra para adivinar
	_hoja = Node3D.new()
	add_child(_hoja)
	var q := QuadMesh.new()
	q.size = Vector2(0.15, 0.11)
	var hoja_mat := Geo.mat(Color(0.95, 0.93, 0.87), 0.9)
	hoja_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	Geo.malla(_hoja, q, hoja_mat, Vector3.ZERO)
	_lbl_hoja_frente = _label(90, 0.001, false)
	_lbl_hoja_frente.position = Vector3(0, 0.005, 0.002)        # mira al que la sostiene (+Z)
	_hoja.add_child(_lbl_hoja_frente)
	var ayuda := _label(18, 0.001, false)
	ayuda.text = "Enter: confirmar   ·   Esc: soltar"
	ayuda.modulate = Color(0.3, 0.3, 0.3)
	ayuda.position = Vector3(0, -0.042, 0.002)
	ayuda.name = "Ayuda"
	_hoja.add_child(ayuda)
	_lbl_hoja_dorso = _label(90, 0.001, false)
	_lbl_hoja_dorso.position = Vector3(0, 0, -0.002)
	_lbl_hoja_dorso.rotation.y = PI                             # mira a los demás (-Z)
	_hoja.add_child(_lbl_hoja_dorso)
	_hoja.visible = false

	# Voz: sale de la cabeza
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
	_voz.position = Vector3(0, 1.3, 0)
	add_child(_voz)

	_lbl_nombre = Label3D.new()
	_lbl_nombre.font_size = 40
	_lbl_nombre.pixel_size = 0.002
	_lbl_nombre.outline_size = 12
	_lbl_nombre.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_lbl_nombre.modulate = Color(1, 1, 1, 0.7)
	_lbl_nombre.position = Vector3(0, 1.9, 0)
	add_child(_lbl_nombre)

	_foco = SpotLight3D.new()
	_foco.position = Vector3(0, 2.9, -0.3)
	_foco.rotation.x = -PI / 2 + 0.1
	_foco.light_color = Color(1.0, 0.85, 0.55)
	_foco.light_energy = 8.0
	_foco.spot_angle = 16.0
	_foco.spot_range = 4.0
	_foco.light_volumetric_fog_energy = 2.0
	_foco.visible = false
	add_child(_foco)

	_confeti = _crear_confeti()
	_confeti.position = Vector3(0, 1.6, 0)
	add_child(_confeti)


func _label(tam: int, pixel: float, doble: bool) -> Label3D:
	var l := Label3D.new()
	l.font_size = tam
	l.pixel_size = pixel
	l.outline_size = 0
	l.double_sided = doble
	l.shaded = true
	l.modulate = Color(0.12, 0.1, 0.35)
	return l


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
