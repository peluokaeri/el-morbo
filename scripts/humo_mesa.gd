class_name HumoMesa
extends MeshInstance3D
## El humo de la parrilla adentro de la escena (no es un dibujo encima de la pantalla): llena el
## bar desde la cocina, tapa todo y se abre en la zona del que sopla (shaders/humo_mesa.gdshader).
## Mientras no hay humo no se dibuja y no cuesta nada.

const SH := preload("res://shaders/humo_mesa.gdshader")
const MAX_ZONAS := 10               ## igual que en el shader
const AVANCE := 2.4                 ## metros por segundo que avanza desde la cocina
const ADELANTE := 0.3               ## la zona de cada uno, corrida desde la silla hacia la mesa

static var _nubes: NoiseTexture2D

var _mat: ShaderMaterial
var _t := 0.0
var _frente := 0.0
var _tope := 0.0
var _tope_meta := 0.0


static func nubes() -> NoiseTexture2D:
	if _nubes == null:
		var r := FastNoiseLite.new()
		r.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		r.frequency = 0.016
		r.fractal_octaves = 4
		_nubes = NoiseTexture2D.new()
		_nubes.width = 256
		_nubes.height = 256
		_nubes.seamless = true
		_nubes.generate_mipmaps = false
		_nubes.noise = r
	return _nubes


func _init() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	_mat = ShaderMaterial.new()
	_mat.shader = SH
	_mat.render_priority = 127      # encima de todo lo transparente (vidrios, papelitos)
	_mat.set_shader_parameter("nubes", nubes())
	q.material = _mat
	mesh = q
	custom_aabb = AABB(Vector3(-50, -50, -50), Vector3(100, 100, 100))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func empezar(desde: Vector3) -> void:
	_frente = 0.0
	_mat.set_shader_parameter("origen", desde)
	_mat.set_shader_parameter("pasos", [5, 8, 10][Ajustes.calidad])
	visible = true


## Para el que entra cuando el bar ya estaba lleno: no lo ve llenarse de nuevo.
func ya_estaba() -> void:
	_frente = 20.0
	_tope = 1.0


## Se va del todo en un par de segundos.
func terminar() -> void:
	_tope_meta = 0.0


## zonas: [posición de la silla, nivel de 0 a 1] de cada uno. tapa: cuánto puede tapar como mucho.
func poner(zonas: Array, tapa: float) -> void:
	var v := PackedVector4Array()
	v.resize(MAX_ZONAS)
	var n := mini(zonas.size(), MAX_ZONAS)
	var suma := 0.0
	for i in n:
		var p: Vector3 = zonas[i][0]
		var c := Vector2(p.x, p.z)
		c -= c.normalized() * ADELANTE
		v[i] = Vector4(c.x, c.y, zonas[i][1], 1.0)
		suma += zonas[i][1]
	_mat.set_shader_parameter("zonas", v)
	_mat.set_shader_parameter("cuantas", n)
	_mat.set_shader_parameter("fondo", suma / maxi(n, 1))
	_tope_meta = tapa


## Dibuja un rato el humo sin que se vea, para que la placa lo tenga listo antes del evento.
func precalentar() -> void:
	visible = true
	await get_tree().create_timer(0.4).timeout
	if _tope_meta <= 0.0:
		visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_frente += delta * AVANCE
	_tope = move_toward(_tope, _tope_meta, delta * (2.0 if _tope_meta > _tope else 0.6))
	_mat.set_shader_parameter("t", _t)
	_mat.set_shader_parameter("frente", _frente)
	_mat.set_shader_parameter("tope", _tope)
	if _tope <= 0.0 and _tope_meta <= 0.0 and _frente > AVANCE:
		visible = false
