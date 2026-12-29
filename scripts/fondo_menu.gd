extends SubViewportContainer
## Fondo del menú principal: el bodegón de verdad, con el barman y algunos personajes
## sentados a la mesa mirando para todos lados, y la cámara que da una vuelta lenta.

const PersonajeScript := preload("res://scripts/personaje.gd")
const RADIO_SILLAS := 1.42
const CUANTOS := 5

var _vista: SubViewport
var _cam: Camera3D
var _t := 0.0
var _sentados: Array = []
var _miradas: Array = []   # [yaw, pitch, objetivo_yaw, objetivo_pitch, espera] por personaje


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vista = SubViewport.new()
	_vista.own_world_3d = true
	_vista.msaa_3d = Viewport.MSAA_2X
	add_child(_vista)
	_vista.add_child(Bodegon.new())
	# Recién ahora, con el bar armado: si los modelos se cargan en otro hilo mientras se arma, a veces se cuelga.
	Catalogo.precargar()
	var barman := preload("res://scripts/bartender.gd").new()
	barman.position = Vector3(-1.4, 0, -Bodegon.LARGO / 2.0 + 1.25 - 0.62)
	_vista.add_child(barman)
	# Unos cuantos personajes al azar, cada uno en su silla
	var claves: Array = Catalogo.ORDEN.duplicate()
	claves.shuffle()
	var n := mini(CUANTOS, claves.size())
	for i in n:
		var p = PersonajeScript.new()
		_vista.add_child(p)
		var ang := -float(i) * TAU / float(n) + 0.4
		p.position = Vector3(sin(ang), 0, cos(ang)) * RADIO_SILLAS
		p.look_at(Vector3.ZERO, Vector3.UP)
		p.configurar(0, "", claves[i], false)
		_sentados.append(p)
		_miradas.append([0.0, 0.0, 0.0, 0.0, randf_range(0.5, 3.0)])
	_cam = Camera3D.new()
	_cam.fov = 46
	_vista.add_child(_cam)
	_mover_camara()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	_mover_camara()
	# Miran para un lado y para el otro, cada tanto
	for i in _sentados.size():
		var m: Array = _miradas[i]
		m[4] -= delta
		if m[4] <= 0.0:
			m[2] = randf_range(-0.9, 0.9)
			m[3] = randf_range(-0.25, 0.15)
			m[4] = randf_range(1.5, 4.5)
		var k := 1.0 - exp(-delta * 3.0)
		m[0] = lerpf(m[0], m[2], k)
		m[1] = lerpf(m[1], m[3], k)
		var p = _sentados[i]
		if is_instance_valid(p):
			p.set_mirada(m[0], m[1])


## Vuelta lenta alrededor de la mesa, a la altura de alguien parado, mirando al centro.
func _mover_camara() -> void:
	var ang := 0.6 + _t * 0.05
	var pos := Vector3(sin(ang) * 3.5, 1.95, cos(ang) * 3.3)
	_cam.transform = Transform3D(Basis(), pos).looking_at(Vector3(0, 0.9, 0), Vector3.UP)
