class_name Geo
extends RefCounted
## Herramientas para armar objetos 3D por código mientras no haya modelos de Blender:
## piezas torneadas (botellas, platos, vasos), cajas, materiales y textos.

const SH_MADERA := preload("res://shaders/madera.gdshader")


## Malla torneada (como en un torno): perfil de puntos (radio, altura) de abajo hacia arriba.
## Para objetos cerrados, empezá y terminá el perfil con radio 0.
static func torneado(perfil: PackedVector2Array, lados: int = 24) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := perfil.size()
	var normales: Array[Vector2] = []
	var largo_acum: Array[float] = [0.0]
	for j in n:
		var a := perfil[maxi(j - 1, 0)]
		var b := perfil[mini(j + 1, n - 1)]
		var t := b - a
		normales.append(Vector2(t.y, -t.x).normalized())
		if j > 0:
			largo_acum.append(largo_acum[j - 1] + perfil[j].distance_to(perfil[j - 1]))
	var total := maxf(largo_acum[n - 1], 0.0001)
	for i in lados:
		var a0 := TAU * float(i) / float(lados)
		var a1 := TAU * float(i + 1) / float(lados)
		for j in n - 1:
			var quad := [
				[a0, j], [a1, j], [a1, j + 1],
				[a0, j], [a1, j + 1], [a0, j + 1],
			]
			for v in quad:
				var ang: float = v[0]
				var k: int = v[1]
				var r := perfil[k].x
				var c := cos(ang)
				var s := sin(ang)
				var nn := normales[k]
				st.set_normal(Vector3(nn.x * c, nn.y, nn.x * s))
				st.set_uv(Vector2(ang / TAU, largo_acum[k] / total))
				st.add_vertex(Vector3(r * c, perfil[k].y, r * s))
	st.generate_tangents()
	return st.commit()


# --- Materiales --------------------------------------------------------------

static func mat(color: Color, rugosidad: float = 0.7, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rugosidad
	m.metallic = metal
	return m


static func madera(base: Color, veta: Color, eje: int = 0, brillo: float = 0.45, escala: float = 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_MADERA
	m.set_shader_parameter("color_base", base)
	m.set_shader_parameter("color_veta", veta)
	m.set_shader_parameter("eje", eje)
	m.set_shader_parameter("brillo", brillo)
	m.set_shader_parameter("escala", escala)
	m.set_shader_parameter("semilla", randf() * 10.0)
	return m


static func vidrio(color: Color, rugosidad: float = 0.05) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = rugosidad
	m.metallic_specular = 0.9
	m.rim_enabled = true
	m.rim = 0.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func emisivo(color: Color, energia: float = 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energia
	return m


static func shader(sh: Shader, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


# --- Piezas ------------------------------------------------------------------

static func malla(padre: Node3D, mesh: Mesh, material: Material, pos: Vector3,
		rot: Vector3 = Vector3.ZERO, escala: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.scale = escala
	padre.add_child(mi)
	return mi


static func caja(padre: Node3D, tam: Vector3, pos: Vector3, material: Material,
		rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = tam
	return malla(padre, b, material, pos, rot)


static func cilindro(padre: Node3D, r_arriba: float, r_abajo: float, alto: float, pos: Vector3,
		material: Material, rot: Vector3 = Vector3.ZERO, lados: int = 16) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_arriba
	c.bottom_radius = r_abajo
	c.height = alto
	c.radial_segments = lados
	c.rings = 1
	return malla(padre, c, material, pos, rot)


static func esfera(padre: Node3D, radio: float, pos: Vector3, material: Material,
		escala: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = radio
	s.height = radio * 2.0
	s.radial_segments = 20
	s.rings = 10
	return malla(padre, s, material, pos, Vector3.ZERO, escala)


static func toroide(padre: Node3D, r_int: float, r_ext: float, pos: Vector3, material: Material,
		rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = r_int
	t.outer_radius = r_ext
	t.rings = 16
	t.ring_segments = 8
	return malla(padre, t, material, pos, rot)


static func texto(padre: Node3D, txt: String, tam: int, pos: Vector3, color: Color,
		rot: Vector3 = Vector3.ZERO, pixel: float = 0.0015) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.font_size = tam
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 0
	l.position = pos
	l.rotation = rot
	l.double_sided = false
	padre.add_child(l)
	return l
