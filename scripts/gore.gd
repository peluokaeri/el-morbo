class_name Gore
extends RefCounted
## Explosión con sangre del que pierde: chorro de gotas, pedazos que caen y quedan en el piso,
## y manchas (Decal) en el piso, la mesa y los personajes de al lado.
## Todo va adentro de un nodo "Sangre" de la Mesa, que se limpia al terminar la ronda.

const ROJO := Color(0.62, 0.0, 0.02)
const ROJO_OSCURO := Color(0.3, 0.0, 0.01)

static var _manchas: Array[Texture2D] = []
static var _orm: Texture2D = null


## centro: dónde explota (más o menos el pecho). frente: hacia dónde mira el que explota.
## color_piel: el color del personaje, para algunos pedazos.
static func explotar(contenedor: Node3D, centro: Vector3, frente: Vector3, color_piel: Color, otros: Array) -> void:
	_texturas()
	# Gotas
	var gotas := _particulas(600, 0.035, Color(0.6, 0.0, 0.02), 2.5, 7.0, 900.0)
	contenedor.add_child(gotas)
	gotas.global_position = centro
	gotas.emitting = true
	# Pedazos (quedan tirados hasta que termina la ronda)
	var trozos := _particulas(60, 0.1, Color.WHITE, 1.5, 4.5, 900.0, true, color_piel)
	contenedor.add_child(trozos)
	trozos.global_position = centro
	trozos.emitting = true
	# Charco y salpicaduras en el piso alrededor de la silla
	var piso := Vector3(centro.x, 0.0, centro.z)
	_mancha(contenedor, piso, Vector3.UP, 2.6, 0.0)
	for i in 16:
		var ang := randf() * TAU
		var r := randf_range(0.5, 2.6)
		_mancha(contenedor, piso + Vector3(cos(ang) * r, 0, sin(ang) * r), Vector3.UP, randf_range(0.6, 1.6), 0.0)
	# Sobre la mesa, hacia adelante
	var mesa_y := Bodegon.ALTO_MESA + 0.03
	for i in 10:
		var p := centro + frente * randf_range(0.3, 1.5) + Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5))
		var plano := Vector2(p.x, p.z)
		if plano.length() < Bodegon.RADIO_MESA:
			_mancha(contenedor, Vector3(p.x, mesa_y, p.z), Vector3.UP, randf_range(0.5, 1.0), 0.0)
	# A los demás les salpica de frente (la mancha se proyecta desde el que explotó)
	for o in otros:
		var destino: Vector3 = o.global_position + Vector3(0, 1.08, 0)
		var dir: Vector3 = (destino - centro)
		dir.y = 0.0
		if dir.length() < 0.01:
			continue
		dir = dir.normalized()
		for i in 5:
			var p2 := destino + Vector3(randf_range(-0.2, 0.2), randf_range(-0.18, 0.3), randf_range(-0.2, 0.2))
			_mancha(contenedor, p2 - dir * 0.3, -dir, randf_range(0.4, 0.65), 0.5)


## Una mancha que se proyecta en la dirección -normal (piso: normal = arriba).
static func _mancha(contenedor: Node3D, pos: Vector3, normal: Vector3, tam: float, profundidad: float) -> void:
	var d := Decal.new()
	d.texture_albedo = _manchas[randi() % _manchas.size()]
	d.modulate = Color(1, 1, 1, randf_range(0.85, 1.0))
	d.size = Vector3(tam, maxf(profundidad, 0.25), tam)
	d.upper_fade = 0.1
	d.lower_fade = 0.1
	d.albedo_mix = 1.0
	d.texture_orm = _brillo()
	contenedor.add_child(d)
	var arriba := normal.normalized()
	var lateral := arriba.cross(Vector3.FORWARD if absf(arriba.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var adelante := lateral.cross(arriba)
	var b := Basis(lateral, arriba, adelante) * Basis(Vector3.UP, randf() * TAU)
	d.global_transform = Transform3D(b, pos + arriba * (d.size.y * 0.4))


static func _particulas(cantidad: int, tam: float, color: Color, vmin: float, vmax: float,
		vida: float, trozos: bool = false, color_piel: Color = Color.WHITE) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = cantidad
	p.lifetime = vida
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-5, -3, -5), Vector3(10, 6, 10))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 120.0
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = vmax
	pm.gravity = Vector3(0, -9.8, 0)
	pm.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	pm.collision_friction = 1.0
	pm.collision_bounce = 0.05 if not trozos else 0.2
	pm.collision_use_scale = true
	pm.scale_min = 0.4
	pm.scale_max = 1.6
	if trozos:
		pm.angular_velocity_min = -500.0
		pm.angular_velocity_max = 500.0
		var colores := Gradient.new()
		colores.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		colores.offsets = PackedFloat32Array([0.0, 0.35, 0.6, 0.8])
		colores.colors = PackedColorArray([ROJO, Color(0.75, 0.3, 0.3), color_piel, Color(0.9, 0.86, 0.75)])
		var tex := GradientTexture1D.new()
		tex.gradient = colores
		pm.color_initial_ramp = tex
	else:
		pm.color = color
	p.process_material = pm
	var malla: Mesh
	if trozos:
		var caja := BoxMesh.new()
		caja.size = Vector3(tam, tam * 0.6, tam * 0.8)
		malla = caja
	else:
		var esfera := SphereMesh.new()
		esfera.radius = tam / 2.0
		esfera.height = tam
		esfera.radial_segments = 6
		esfera.rings = 3
		malla = esfera
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE if trozos else color
	mat.roughness = 0.25
	mat.metallic_specular = 0.8
	p.draw_pass_1 = malla
	p.material_override = mat
	return p


## Piso y mesa para que las gotas y los pedazos se queden encima (no atraviesen).
static func colisiones(padre: Node3D) -> void:
	var piso := GPUParticlesCollisionBox3D.new()
	piso.size = Vector3(Bodegon.ANCHO, 1.0, Bodegon.LARGO)
	piso.position = Vector3(0, -0.5, 0)
	padre.add_child(piso)
	var mesa := GPUParticlesCollisionBox3D.new()
	# Un cuadrado adentro de la tapa redonda: lo que cae en la mesa se queda arriba.
	var lado := Bodegon.RADIO_MESA * 1.41
	mesa.size = Vector3(lado, 0.06, lado)
	mesa.position = Vector3(0, Bodegon.ALTO_MESA - 0.01, 0)
	padre.add_child(mesa)


## Sangre mojada: poca rugosidad (brilla). ORM = oclusión, rugosidad, metal.
static func _brillo() -> Texture2D:
	if _orm == null:
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(1.0, 0.12, 0.0, 1.0))
		_orm = ImageTexture.create_from_image(img)
	return _orm


static func _texturas() -> void:
	if not _manchas.is_empty():
		return
	for v in 3:
		_manchas.append(_generar_mancha(v))


## Mancha de sangre dibujada por código: un charco irregular, gotas y salpicaduras.
static func _generar_mancha(semilla: int) -> Texture2D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234 + semilla * 77
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var blobs: Array = []
	blobs.append([Vector2(64, 64), rng.randf_range(22, 30)])
	for i in 7:
		var ang := rng.randf() * TAU
		blobs.append([Vector2(64, 64) + Vector2(cos(ang), sin(ang)) * rng.randf_range(15, 30), rng.randf_range(9, 16)])
	for i in 22:
		var ang := rng.randf() * TAU
		blobs.append([Vector2(64, 64) + Vector2(cos(ang), sin(ang)) * rng.randf_range(32, 58), rng.randf_range(1.5, 5.0)])
	var ruido := FastNoiseLite.new()
	ruido.seed = semilla
	ruido.frequency = 0.08
	for y in n:
		for x in n:
			var p := Vector2(x, y)
			var campo := 0.0
			for b in blobs:
				var d: float = p.distance_to(b[0]) / b[1]
				campo = maxf(campo, 1.0 - d)
			campo += ruido.get_noise_2d(x, y) * 0.25
			if campo > 0.0:
				var a := clampf(campo * 10.0, 0.0, 1.0)
				var c := ROJO_OSCURO.lerp(ROJO, clampf(campo * 1.5, 0.0, 1.0))
				img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	return ImageTexture.create_from_image(img)
