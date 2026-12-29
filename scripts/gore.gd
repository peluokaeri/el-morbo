class_name Gore
extends RefCounted
## Explosión con sangre del que pierde: chorro de gotas, pedazos que caen y quedan en el piso,
## y manchas (Decal) en el piso, la mesa y los personajes de al lado.
## Todo va adentro de un nodo "Sangre" de la Mesa, que se limpia al terminar la ronda.

const ROJO := Color(0.62, 0.0, 0.02)
const ROJO_OSCURO := Color(0.3, 0.0, 0.01)

const POLVO := Color(0.82, 0.76, 0.66)

static var _manchas: Array[Texture2D] = []


## 0 mucha, 1 poca, 2 nada (Opciones > Pantalla > Sangre).
static func nivel() -> int:
	return int(Ajustes.sangre) if Ajustes else 0
static var _orm: Texture2D = null


## Capa de render de los personajes: las manchas del lugar no los tocan (no los seguirían),
## a ellos se les ponen manchas propias pegadas a la cabeza y al pecho.
const CAPA_PERSONAJES := 2


## Explota una cabeza en "centro". frente: hacia dónde miraba. color_piel: para los pedazos.
static func explotar(contenedor: Node3D, centro: Vector3, frente: Vector3, color_piel: Color) -> void:
	_texturas()
	var n := nivel()
	var gotas := _particulas([520, 140, 260][n], 0.032 if n < 2 else 0.045, Color(0.6, 0.0, 0.02) if n < 2 else POLVO, 2.5, 6.5, 900.0)
	contenedor.add_child(gotas)
	gotas.global_position = centro
	gotas.emitting = true
	if n == 2:
		return
	if n == 1:
		var piso1 := Vector3(centro.x, 0.0, centro.z)
		_mancha(contenedor, piso1 - frente * 0.1, Vector3.UP, 1.0, 0.0)
		return
	var trozos := _particulas(34, 0.07, Color.WHITE, 1.5, 4.0, 900.0, true, color_piel)
	contenedor.add_child(trozos)
	trozos.global_position = centro
	trozos.emitting = true
	# Charco abajo de la silla y salpicaduras por el piso
	var piso := Vector3(centro.x, 0.0, centro.z)
	_mancha(contenedor, piso - frente * 0.1, Vector3.UP, 1.8, 0.0)
	for i in 14:
		var ang := randf() * TAU
		var r := randf_range(0.5, 2.6)
		_mancha(contenedor, piso + Vector3(cos(ang) * r, 0, sin(ang) * r), Vector3.UP, randf_range(0.5, 1.4), 0.0)
	# Sobre la mesa, hacia adelante (ahí cae el cuerpo)
	var mesa_y := Bodegon.ALTO_MESA + 0.03
	for i in 10:
		var p := centro + frente * randf_range(0.3, 1.5) + Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5))
		if Vector2(p.x, p.z).length() < Bodegon.RADIO_MESA:
			_mancha(contenedor, Vector3(p.x, mesa_y, p.z), Vector3.UP, randf_range(0.5, 1.0), 0.0)


## La primera explosión de la noche trababa el juego un instante (pelu, 2026-12-29): la primera vez
## que se dibujan las gotas, los pedazos, el chorro y las manchas Godot arma sus shaders, y las
## texturas de las manchas se generan acá. Esto los dibuja una vez, chiquitos, delante de la cámara
## mientras está el cartel de reglas, y los saca enseguida.
static func precalentar(padre: Node3D, camara: Camera3D) -> void:
	_texturas()
	if camara == null:
		return
	var delante := camara.global_position - camara.global_basis.z * 0.6
	var nodos: Array[Node3D] = []
	var gotas := _particulas(4, 0.002, Color(0.6, 0.0, 0.02), 0.01, 0.02, 900.0)
	var polvo := _particulas(4, 0.002, POLVO, 0.01, 0.02, 900.0)
	var trozos := _particulas(4, 0.002, Color.WHITE, 0.01, 0.02, 900.0, true, Color(0.5, 0.4, 0.3))
	var ch := chorro()
	ch.amount = 4
	var mu := munon()
	mu.scale = Vector3.ONE * 0.01
	var d := _decal(0.02, 0.25)
	d.cull_mask = 1
	for n in [gotas, polvo, trozos, ch, mu, d]:
		padre.add_child(n)
		n.global_position = delante
		nodos.append(n)
	for n in [gotas, polvo, trozos, ch]:
		n.emitting = true
	await padre.get_tree().create_timer(0.4).timeout
	for n in nodos:
		if is_instance_valid(n):
			n.queue_free()


## Tiro que no mata: un chorro de gotas para atrás y manchas en la mesa y el piso.
static func herida(contenedor: Node3D, punto: Vector3, dir: Vector3) -> void:
	_texturas()
	var n := nivel()
	var gotas := _particulas([160, 40, 60][n], 0.026, Color(0.6, 0.0, 0.02) if n < 2 else POLVO, 1.5, 4.0, 900.0)
	contenedor.add_child(gotas)
	gotas.global_position = punto
	var pm := gotas.process_material as ParticleProcessMaterial
	pm.direction = (dir + Vector3(0, 0.4, 0)).normalized()
	pm.spread = 35.0
	gotas.emitting = true
	if n > 0:
		return
	var mesa_y := Bodegon.ALTO_MESA + 0.03
	var frente := Vector3(-punto.x, 0, -punto.z).normalized()
	for i in 4:
		var p := punto + frente * randf_range(0.15, 0.6) + Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25))
		if Vector2(p.x, p.z).length() < Bodegon.RADIO_MESA:
			_mancha(contenedor, Vector3(p.x, mesa_y, p.z), Vector3.UP, randf_range(0.35, 0.7), 0.0)
	var piso := Vector3(punto.x, 0.0, punto.z) + Vector3(dir.x, 0, dir.z).normalized() * 0.5
	_mancha(contenedor, piso, Vector3.UP, randf_range(0.6, 1.1), 0.0)


## Mancha para un personaje: se proyecta desde "origen" hacia "punto". La posición final
## queda en la meta "destino" (hay que ponerla después de agregarla a su hueso).
static func mancha_personaje(origen: Vector3, punto: Vector3, fuerza: float) -> Decal:
	_texturas()
	var dir := punto - origen
	dir.y *= 0.3
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var d := _decal(randf_range(0.3, 0.5) * (0.6 + fuerza * 0.5), 0.45)
	d.cull_mask = CAPA_PERSONAJES
	d.modulate.a = clampf(0.6 + fuerza * 0.4, 0.0, 1.0)
	d.set_meta("destino", _orientar(punto - dir * 0.2, -dir, d.size.y))
	return d


## El cuello cortado: un disco de carne roja.
static func munon() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var esfera := SphereMesh.new()
	esfera.radius = 0.075
	esfera.height = 0.07
	m.mesh = esfera
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.02, 0.03)
	mat.roughness = 0.2
	m.material_override = mat
	m.position = Vector3(0, 0.07, 0)
	m.layers = CAPA_PERSONAJES
	return m


## Chorro de sangre que sale del cuello (apunta a +Y del hueso).
static func chorro() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 220
	p.lifetime = 1.4
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	p.position = Vector3(0, 0.08, 0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 22.0
	pm.initial_velocity_min = 1.8
	pm.initial_velocity_max = 3.4
	pm.gravity = Vector3(0, -9.8, 0)
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.color = Color(0.6, 0.0, 0.02)
	p.process_material = pm
	var esfera := SphereMesh.new()
	esfera.radius = 0.014
	esfera.height = 0.028
	esfera.radial_segments = 6
	esfera.rings = 3
	p.draw_pass_1 = esfera
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.2
	p.material_override = mat
	return p


## Una mancha que se proyecta en la dirección -normal (piso: normal = arriba).
static func _mancha(contenedor: Node3D, pos: Vector3, normal: Vector3, tam: float, profundidad: float) -> void:
	var d := _decal(tam, maxf(profundidad, 0.25))
	d.cull_mask = 1   # solo el lugar (los personajes están en otra capa)
	d.modulate = Color(1, 1, 1, randf_range(0.85, 1.0))
	contenedor.add_child(d)
	d.global_transform = _orientar(pos, normal, d.size.y)


static func _decal(tam: float, profundidad: float) -> Decal:
	var d := Decal.new()
	d.texture_albedo = _manchas[randi() % _manchas.size()]
	d.texture_orm = _brillo()
	d.size = Vector3(tam, profundidad, tam)
	d.upper_fade = 0.1
	d.lower_fade = 0.1
	d.albedo_mix = 1.0
	return d


## Transform de un Decal que se proyecta en la dirección -normal sobre "pos".
static func _orientar(pos: Vector3, normal: Vector3, profundidad: float) -> Transform3D:
	var arriba := normal.normalized()
	var lateral := arriba.cross(Vector3.FORWARD if absf(arriba.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var adelante := lateral.cross(arriba)
	var b := Basis(lateral, arriba, adelante) * Basis(Vector3.UP, randf() * TAU)
	return Transform3D(b, pos + arriba * (profundidad * 0.4))


## Textura de una mancha (para la cámara ensuciada).
static func textura_mancha() -> Texture2D:
	_texturas()
	return _manchas[randi() % _manchas.size()]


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
