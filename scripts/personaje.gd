extends Node3D
## Personaje sentado a la mesa. Por ahora es un animal "placeholder" hecho con formas,
## hasta que estén los modelos de Blender. Mira hacia -Z (hacia el centro de la mesa).
##
## La cabeza gira hacia donde mira el jugador (se sincroniza por red), y el papelito
## con el número está pegado en la frente: si no te mira, no se lo podés leer.
##
## Ganchos para el modelo final (no hace falta tocar el resto del juego):
##   cargar_modelo(escena)   -> reemplaza el placeholder por el .glb/.tscn del personaje
##   set_boca(0..1)          -> abre la mandíbula (se mueve con el micrófono)
##   set_expresion(nombre)   -> expresiones con shape keys

const ALTURA_CUELLO := 1.08
const ALTURA_OJOS := 1.27

var peer_id := 0
var es_local := false

var _cuerpo: Node3D          ## todo lo visible del personaje (se reemplaza por el modelo)
var _torso: Node3D
var _cabeza: Node3D          ## pivote en el cuello
var _mandibula: Node3D
var _papel: Node3D
var _lbl_numero: Label3D
var _lbl_nombre: Label3D
var _foco_turno: SpotLight3D
var _confeti: GPUParticles3D
var _modelo: Node3D = null

var _mirada_obj := Vector2.ZERO   ## (yaw, pitch) objetivo
var _mirada := Vector2.ZERO
var _boca_obj := 0.0
var _boca := 0.0
var _tiempo := 0.0


func configurar(id: int, nombre: String, color: Color, local: bool) -> void:
	peer_id = id
	es_local = local
	if _cuerpo == null:
		_armar(color)
	_lbl_nombre.text = nombre
	# En primera persona no me veo la cabeza ni mi propio papelito.
	_cabeza.visible = not local
	_lbl_nombre.visible = not local


## Texto del papelito. Vacío = sin papelito.
func set_cartel(texto: String, color: Color = Color(0.12, 0.1, 0.35)) -> void:
	_papel.visible = texto != ""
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


func posicion_ojos() -> Vector3:
	return global_transform * Vector3(0, ALTURA_OJOS, -0.02)


# --- Ganchos para arte / voz ---------------------------------------------

func set_boca(apertura: float) -> void:
	_boca_obj = clampf(apertura, 0.0, 1.0)


func set_expresion(_nombre: String) -> void:
	pass  # TODO modelo final: shape keys (blend shapes) en el MeshInstance3D de la cara


func cargar_modelo(escena: PackedScene) -> void:
	if _modelo:
		_modelo.queue_free()
	_modelo = escena.instantiate()
	add_child(_modelo)
	_cuerpo.visible = false


func _process(delta: float) -> void:
	if _cabeza == null:
		return
	_tiempo += delta
	var k := 1.0 - exp(-delta * 10.0)
	_mirada = _mirada.lerp(_mirada_obj, k)
	# La cabeza gira hasta ~75°, el resto lo acompaña el torso.
	var yaw_cabeza := clampf(_mirada.x, -1.3, 1.3)
	_cabeza.rotation = Vector3(_mirada.y * 0.85, yaw_cabeza, 0)
	_torso.rotation.y = _mirada.x * 0.25
	_boca = lerpf(_boca, _boca_obj, 1.0 - exp(-delta * 18.0))
	if _mandibula:
		_mandibula.rotation.x = _boca * 0.5
	# Respira un poquito para que no parezca estatua
	_torso.position.y = sin(_tiempo * 1.7 + peer_id) * 0.004


# --- Placeholder ---------------------------------------------------------

func _armar(color: Color) -> void:
	_cuerpo = Node3D.new()
	add_child(_cuerpo)

	var madera := Geo.madera(Color(0.3, 0.15, 0.07), Color(0.13, 0.05, 0.02), 1, 0.4)
	var silla := Bodegon.silla(madera)
	silla.position = Vector3(0, 0, 0.02)
	_cuerpo.add_child(silla)

	var piel := Geo.mat(color, 0.85)
	var piel_osc := Geo.mat(color.darkened(0.35), 0.85)
	var ropa := Geo.mat(Color(0.88, 0.86, 0.8), 0.9)  # delantal/camisa clara

	# Piernas (fijas) y torso (gira un poco con la mirada)
	for x in [-0.11, 0.11]:
		Geo.caja(_cuerpo, Vector3(0.14, 0.13, 0.42), Vector3(x, 0.55, -0.12), piel_osc)
		Geo.caja(_cuerpo, Vector3(0.13, 0.48, 0.13), Vector3(x, 0.26, -0.31), piel_osc)
		Geo.caja(_cuerpo, Vector3(0.14, 0.06, 0.2), Vector3(x, 0.03, -0.36), Geo.mat(Color(0.1, 0.07, 0.05), 0.5))
	_torso = Node3D.new()
	_cuerpo.add_child(_torso)
	var cap := CapsuleMesh.new()
	cap.radius = 0.24
	cap.height = 0.7
	Geo.malla(_torso, cap, ropa, Vector3(0, 0.84, 0.03), Vector3(-0.1, 0, 0))
	Geo.esfera(_torso, 0.2, Vector3(0, 0.92, -0.08), ropa, Vector3(1.1, 1.0, 0.7))
	# Brazos apoyados en la mesa
	for x in [-0.28, 0.28]:
		var brazo := CapsuleMesh.new()
		brazo.radius = 0.06
		brazo.height = 0.45
		Geo.malla(_torso, brazo, ropa, Vector3(x, 0.83, -0.2), Vector3(PI / 2 - 0.2, 0, 0))
		Geo.esfera(_torso, 0.06, Vector3(x * 0.9, 0.78, -0.43), piel, Vector3(1.0, 0.7, 1.2))

	# Cabeza con pivote en el cuello
	_cabeza = Node3D.new()
	_cabeza.position = Vector3(0, ALTURA_CUELLO, -0.02)
	_torso.add_child(_cabeza)
	Geo.cilindro(_cabeza, 0.08, 0.1, 0.12, Vector3(0, 0.02, 0), piel_osc)
	var cara := Node3D.new()
	cara.position = Vector3(0, 0.2, 0)
	_cabeza.add_child(cara)
	Geo.esfera(cara, 0.21, Vector3.ZERO, piel, Vector3(1.0, 0.95, 1.0))
	for x in [-0.2, 0.2]:
		Geo.esfera(cara, 0.08, Vector3(x, 0.1, 0.03), piel_osc, Vector3(0.5, 1.0, 1.0))
	# Ojos desparejos a propósito, para que quede rancio
	var blanco := Geo.mat(Color(0.95, 0.93, 0.85), 0.3)
	var negro := Geo.mat(Color(0.03, 0.03, 0.03), 0.15)
	Geo.esfera(cara, 0.058, Vector3(-0.08, 0.04, -0.165), blanco)
	Geo.esfera(cara, 0.046, Vector3(0.085, 0.06, -0.17), blanco)
	Geo.esfera(cara, 0.024, Vector3(-0.08, 0.04, -0.218), negro)
	Geo.esfera(cara, 0.02, Vector3(0.09, 0.055, -0.212), negro)
	# Cejas
	Geo.caja(cara, Vector3(0.08, 0.015, 0.02), Vector3(-0.08, 0.11, -0.19), Geo.mat(color.darkened(0.6), 0.9), Vector3(0, 0, 0.2))
	Geo.caja(cara, Vector3(0.07, 0.015, 0.02), Vector3(0.085, 0.115, -0.19), Geo.mat(color.darkened(0.6), 0.9), Vector3(0, 0, -0.35))
	# Hocico y nariz
	Geo.esfera(cara, 0.1, Vector3(0, -0.06, -0.16), piel_osc, Vector3(1.1, 0.8, 1.0))
	Geo.esfera(cara, 0.03, Vector3(0, -0.02, -0.255), negro, Vector3(1.3, 0.9, 1.0))
	# Mandíbula separada (pivote atrás, para abrir la boca)
	_mandibula = Node3D.new()
	_mandibula.position = Vector3(0, -0.11, -0.06)
	cara.add_child(_mandibula)
	Geo.esfera(_mandibula, 0.08, Vector3(0, -0.01, -0.1), piel_osc, Vector3(1.0, 0.45, 1.0))
	Geo.caja(_mandibula, Vector3(0.1, 0.012, 0.06), Vector3(0, 0.02, -0.14), Geo.mat(Color(0.4, 0.05, 0.05), 0.6))

	# El papelito pegado en la frente, un poco inclinado
	_papel = Node3D.new()
	_papel.position = Vector3(0, 0.17, -0.17)
	_papel.rotation = Vector3(0.35, 0, 0.06)
	cara.add_child(_papel)
	var hoja := QuadMesh.new()
	hoja.size = Vector2(0.24, 0.16)
	var papel_mat := Geo.mat(Color(0.98, 0.93, 0.6), 0.95)  # tipo post-it amarillo
	papel_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	Geo.malla(_papel, hoja, papel_mat, Vector3.ZERO, Vector3(0, PI, 0))
	Geo.caja(_papel, Vector3(0.24, 0.028, 0.002), Vector3(0, 0.066, 0.002), Geo.mat(Color(0.9, 0.85, 0.5), 0.9))  # cinta
	_lbl_numero = Label3D.new()
	_lbl_numero.font_size = 128
	_lbl_numero.pixel_size = 0.001
	_lbl_numero.outline_size = 0
	_lbl_numero.double_sided = false          # de atrás no se lee
	_lbl_numero.shaded = true
	_lbl_numero.position = Vector3(0, -0.005, -0.003)
	_lbl_numero.rotation = Vector3(0, PI, 0)  # mira hacia adelante de la cara (-Z)
	_lbl_numero.modulate = Color(0.12, 0.1, 0.35)
	_papel.add_child(_lbl_numero)
	_papel.visible = false

	# Nombre flotando (chiquito)
	_lbl_nombre = Label3D.new()
	_lbl_nombre.font_size = 44
	_lbl_nombre.pixel_size = 0.002
	_lbl_nombre.outline_size = 14
	_lbl_nombre.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_lbl_nombre.no_depth_test = true
	_lbl_nombre.position = Vector3(0, 1.72, 0)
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
