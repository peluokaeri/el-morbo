extends Node3D
## Personaje sentado a la mesa. Por ahora es un animal "placeholder" hecho con formas,
## hasta que estén los modelos de Blender. Mira hacia -Z (hacia el centro de la mesa).
##
## Ganchos para el modelo final (no hace falta tocar el resto del juego):
##   cargar_modelo(escena)   -> reemplaza el placeholder por el .glb/.tscn del personaje
##   set_boca(0..1)          -> abre la mandíbula (después: volumen del micrófono)
##   set_expresion(nombre)   -> expresiones con shape keys

const ALTURA_OJOS := 1.25

var peer_id := 0
var es_local := false

var _cuerpo: Node3D          ## todo lo visible del personaje (se reemplaza por el modelo)
var _cabeza: Node3D
var _mandibula: Node3D
var _lbl_nombre: Label3D
var _lbl_cartel: Label3D
var _modelo: Node3D = null


func configurar(id: int, nombre: String, color: Color, local: bool) -> void:
	peer_id = id
	es_local = local
	if _cuerpo == null:
		_armar(color)
	_lbl_nombre.text = nombre
	# En primera persona no me veo la cabeza ni mi propio cartel.
	_cabeza.visible = not local
	_lbl_nombre.visible = not local
	_lbl_cartel.visible = not local


func set_cartel(texto: String) -> void:
	_lbl_cartel.text = texto


func set_resaltado(activo: bool) -> void:
	_lbl_nombre.modulate = Color(1, 0.85, 0.2) if activo else Color(1, 1, 1)
	_lbl_nombre.text = ("▶ %s ◀" if activo else "%s") % Red.nombre_de(peer_id)


func posicion_ojos() -> Vector3:
	return global_transform * Vector3(0, ALTURA_OJOS, -0.05)


# --- Ganchos para arte / voz ---------------------------------------------

func set_boca(apertura: float) -> void:
	if _mandibula:
		_mandibula.rotation.x = lerpf(0.0, 0.45, clampf(apertura, 0.0, 1.0))
	# TODO modelo final: rotar el hueso/nodo de la mandíbula del .glb


func set_expresion(_nombre: String) -> void:
	pass  # TODO modelo final: shape keys (blend shapes) en el MeshInstance3D de la cara


func cargar_modelo(escena: PackedScene) -> void:
	if _modelo:
		_modelo.queue_free()
	_modelo = escena.instantiate()
	add_child(_modelo)
	_cuerpo.visible = false


# --- Placeholder ---------------------------------------------------------

func _armar(color: Color) -> void:
	_cuerpo = Node3D.new()
	add_child(_cuerpo)

	var madera := _mat(Color(0.33, 0.18, 0.09), 0.7)
	var piel := _mat(color, 0.85)
	var piel_osc := _mat(color.darkened(0.35), 0.85)

	# Silla
	_caja(_cuerpo, Vector3(0.5, 0.05, 0.5), Vector3(0, 0.45, 0), madera)
	_caja(_cuerpo, Vector3(0.5, 0.6, 0.05), Vector3(0, 0.78, 0.25), madera)
	for x in [-0.22, 0.22]:
		for z in [-0.22, 0.22]:
			_caja(_cuerpo, Vector3(0.04, 0.45, 0.04), Vector3(x, 0.225, z), madera)

	# Cuerpo (sentado, un poco encorvado)
	var torso := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.23
	cap.height = 0.72
	torso.mesh = cap
	torso.material_override = piel
	torso.position = Vector3(0, 0.82, 0.02)
	torso.rotation.x = -0.12
	_cuerpo.add_child(torso)
	# Piernas
	for x in [-0.11, 0.11]:
		_caja(_cuerpo, Vector3(0.14, 0.12, 0.42), Vector3(x, 0.53, -0.14), piel_osc)
		_caja(_cuerpo, Vector3(0.13, 0.45, 0.13), Vector3(x, 0.24, -0.33), piel_osc)
	# Brazos apoyados hacia la mesa
	for x in [-0.27, 0.27]:
		_caja(_cuerpo, Vector3(0.11, 0.11, 0.42), Vector3(x, 0.82, -0.2), piel)

	# Cabeza
	_cabeza = Node3D.new()
	_cabeza.position = Vector3(0, 1.25, -0.02)
	_cuerpo.add_child(_cabeza)
	_esfera(_cabeza, 0.21, Vector3.ZERO, piel)
	# Orejas
	for x in [-0.2, 0.2]:
		_esfera(_cabeza, 0.08, Vector3(x, 0.1, 0.02), piel_osc)
	# Ojos (desparejos a propósito, para que quede rancio)
	var blanco := _mat(Color(0.95, 0.93, 0.85), 0.3)
	var negro := _mat(Color(0.05, 0.05, 0.05), 0.2)
	_esfera(_cabeza, 0.06, Vector3(-0.08, 0.05, -0.17), blanco)
	_esfera(_cabeza, 0.048, Vector3(0.085, 0.07, -0.175), blanco)
	_esfera(_cabeza, 0.025, Vector3(-0.08, 0.05, -0.225), negro)
	_esfera(_cabeza, 0.02, Vector3(0.09, 0.065, -0.218), negro)
	# Hocico
	_esfera(_cabeza, 0.1, Vector3(0, -0.05, -0.17), piel_osc)
	_esfera(_cabeza, 0.025, Vector3(0, -0.01, -0.265), negro)
	# Mandíbula separada (pivote atrás, para abrir la boca)
	_mandibula = Node3D.new()
	_mandibula.position = Vector3(0, -0.11, -0.08)
	_cabeza.add_child(_mandibula)
	_caja(_mandibula, Vector3(0.14, 0.04, 0.16), Vector3(0, 0, -0.09), piel_osc)

	# Carteles flotantes
	_lbl_nombre = _label3d(48, Vector3(0, 1.62, 0))
	_lbl_cartel = _label3d(140, Vector3(0, 1.92, 0))
	_lbl_cartel.modulate = Color(1, 0.95, 0.75)


func _mat(c: Color, rugosidad: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rugosidad
	return m


func _caja(padre: Node3D, tam: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = tam
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	return mi


func _esfera(padre: Node3D, radio: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = radio
	s.height = radio * 2.0
	mi.mesh = s
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	return mi


func _label3d(tam: int, pos: Vector3) -> Label3D:
	var l := Label3D.new()
	l.font_size = tam
	l.pixel_size = 0.002
	l.outline_size = 18
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = pos
	add_child(l)
	return l
