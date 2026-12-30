class_name PlatoLavable
extends Node3D
## Plato que se limpia pasando la esponja. Poner como raiz e instanciar adentro un plato_sucio_N.glb,
## o llamar a PlatoLavable.crear(escena). Todo en coordenadas locales del plato.
const LADO := 128          # resolucion de la mascara
const DIAMETRO := 0.26     # metros que cubre la textura
const SHADER := preload("mugre.gdshader")
const ESPUMA := preload("espuma.png")
var limpio := 0.0          # 0 a 1
var restos: Array[Node3D] = []
var _img: Image
var _tex: ImageTexture
var _peso := PackedFloat32Array()   # cuanta mugre visible tenia cada punto
var _r := PackedFloat32Array()      # mugre que queda
var _g := PackedFloat32Array()      # espuma
var _total := 0.0
var _queda := 0.0
var _sucia := false
var _con_espuma := false
var _espuma_t := 0.0
static var _pesos := {}             # textura -> [mugre de cada punto, total]: se calcula una sola vez

static func crear(escena: PackedScene) -> PlatoLavable:
	var p := PlatoLavable.new()
	p.add_child(escena.instantiate())
	return p

func _ready() -> void:
	var malla: MeshInstance3D = find_child("Mugre", true, false)
	var viejo: BaseMaterial3D = malla.mesh.surface_get_material(0)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("mugre", viejo.albedo_texture)
	mat.set_shader_parameter("mugre_normal", viejo.normal_texture)
	mat.set_shader_parameter("mugre_orm", viejo.roughness_texture)
	mat.set_shader_parameter("espuma", ESPUMA)
	malla.set_surface_override_material(0, mat)
	for n in find_children("Resto_*", "Node3D", true, false): restos.append(n)
	_r.resize(LADO * LADO); _g.resize(LADO * LADO); _r.fill(1.0)
	var clave := viejo.albedo_texture.resource_path
	if clave == "" or not _pesos.has(clave):
		_pesos[clave] = _pesar(viejo.albedo_texture)
	_peso = _pesos[clave][0]
	_total = _pesos[clave][1]
	_queda = _total
	_img = Image.create(LADO, LADO, false, Image.FORMAT_RG8)
	_tex = ImageTexture.new()
	_subir(); mat.set_shader_parameter("mascara", _tex)

static func _pesar(tex: Texture2D) -> Array:
	var a := tex.get_image()
	if a.is_compressed(): a.decompress()
	a.convert(Image.FORMAT_RGBA8)
	a.resize(LADO, LADO, Image.INTERPOLATE_BILINEAR)
	var d := a.get_data()
	var peso := PackedFloat32Array(); peso.resize(LADO * LADO)
	var total := 0.0
	for i in LADO * LADO:
		var v := d[i * 4 + 3] / 255.0
		if v > 0.2:
			peso[i] = v
			total += v
	return [peso, total]

## punto: posicion local de la esponja. radio en metros. fuerza: cuanto saca en esta pasada (0 a 1);
## conviene que dependa de lo que se movio el mouse (por ejemplo metros * 12), asi hay que fregar.
func pasar_esponja(punto: Vector3, radio := 0.042, fuerza := 0.25) -> void:
	var c := (Vector2(punto.x, punto.z) / DIAMETRO + Vector2(0.5, 0.5)) * LADO
	var r := radio / DIAMETRO * LADO
	for y in range(maxi(0, int(c.y - r)), mini(LADO, int(c.y + r) + 2)):
		for x in range(maxi(0, int(c.x - r)), mini(LADO, int(c.x + r) + 2)):
			var k := 1.0 - smoothstep(0.55, 1.0, Vector2(x + 0.5, y + 0.5).distance_to(c) / r)
			if k <= 0.0: continue
			var i := y * LADO + x
			var antes := _r[i]
			_r[i] = maxf(0.0, antes - fuerza * k)
			_g[i] = minf(1.0, _g[i] + fuerza * k * 1.2)
			_queda -= _peso[i] * (antes - _r[i])
	limpio = 1.0 - _queda / maxf(_total, 0.001)
	_sucia = true; _con_espuma = true

## Resto (fideos, puchos...) que la esponja esta tocando, o null. El juego lo empuja o lo hace saltar afuera.
func resto_tocado(punto: Vector3, radio := 0.045) -> Node3D:
	for n in restos:
		if n.visible and Vector2(n.position.x - punto.x, n.position.z - punto.z).length() < radio: return n
	return null

## Al enjuagar o terminar: borra lo que quede.
func enjuagar() -> void:
	_r.fill(0.0); _g.fill(0.0); _queda = 0.0; limpio = 1.0; _sucia = true

func _process(delta: float) -> void:
	_espuma_t += delta
	if _espuma_t < 1.0 / 30.0: return   # 30 veces por segundo alcanzan
	if _con_espuma:        # la espuma se va sola
		_con_espuma = false
		var baja := _espuma_t * 0.28
		for i in _g.size():
			if _g[i] > 0.0:
				_g[i] = maxf(0.0, _g[i] - baja); _con_espuma = true
		_sucia = true
	_espuma_t = 0.0
	if _sucia: _subir(); _sucia = false

func _subir() -> void:
	var b := PackedByteArray(); b.resize(LADO * LADO * 2)
	for i in LADO * LADO:
		b[i * 2] = int(_r[i] * 255.0); b[i * 2 + 1] = int(_g[i] * 255.0)
	_img.set_data(LADO, LADO, false, Image.FORMAT_RG8, b)
	if _tex.get_width() == 0: _tex.set_image(_img)
	else: _tex.update(_img)
