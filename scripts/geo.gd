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


## Junta las piezas quietas y opacas que cuelgan de "raiz" en pocas mallas (el color pasa a los vértices),
## para que la placa haga muchos menos dibujos. La madera y lo que brilla se junta solo con lo de su mismo
## material. "saltear" recibe un nodo y dice si no hay que tocarlo ni a él
## ni a lo que tiene adentro. Con "celda" se agrupa por zonas, así lo que queda fuera de cámara no se dibuja.
static func juntar(raiz: Node3D, saltear: Callable, celda: float = 4.5) -> int:
	var grupos := {}
	_buscar_quietas(raiz, raiz, Transform3D.IDENTITY, saltear, celda, grupos)
	var cuantas := 0
	for clave in grupos:
		var piezas: Array = grupos[clave]
		if piezas.size() < 2:
			continue
		var pos := PackedVector3Array()
		var nor := PackedVector3Array()
		var col := PackedColorArray()
		var ind := PackedInt32Array()
		var loc := PackedFloat32Array()
		var orig: Material = (piezas[0][0] as MeshInstance3D).material_override
		var es_madera := orig is ShaderMaterial
		for par in piezas:
			var mi: MeshInstance3D = par[0]
			var t: Transform3D = par[1]
			var bn := t.basis.inverse().transposed()
			var color: Color = Color.WHITE if es_madera else mi.material_override.albedo_color
			var a := mi.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var base := pos.size()
			for i in v.size():
				pos.append(t * v[i])
				nor.append((bn * n[i]).normalized())
				col.append(color)
				if es_madera:   # la veta sigue a cada pieza: el shader necesita la posición original
					loc.append_array([v[i].x, v[i].y, v[i].z])
			if a[Mesh.ARRAY_INDEX] == null:
				for i in v.size():
					ind.append(base + i)
			else:
				for i in a[Mesh.ARRAY_INDEX]:
					ind.append(base + i)
			mi.queue_free()
			cuantas += 1
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nor
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_INDEX] = ind
		var formato := 0
		if es_madera:
			arr[Mesh.ARRAY_CUSTOM0] = loc
			formato = Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		var malla_nueva := ArrayMesh.new()
		malla_nueva.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, formato)
		var m := orig
		if es_madera:
			m = orig.duplicate()
			m.set_shader_parameter("juntada", true)
		elif not orig.emission_enabled:
			m = mat(Color.WHITE, orig.roughness, orig.metallic)
			m.cull_mode = orig.cull_mode
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
		malla(raiz, malla_nueva, m, Vector3.ZERO).cast_shadow = (piezas[0][0] as MeshInstance3D).cast_shadow
	return cuantas


static func _buscar_quietas(raiz: Node3D, nodo: Node, t: Transform3D, saltear: Callable, celda: float, grupos: Dictionary) -> void:
	for h in nodo.get_children():
		if not (h is Node3D) or saltear.call(h):
			continue
		var th: Transform3D = t * (h as Node3D).transform
		_buscar_quietas(raiz, h, th, saltear, celda, grupos)
		if not (h is MeshInstance3D) or not h.visible or h.get_child_count() > 0:
			continue
		var m = h.material_override
		if h.mesh == null or m == null or th.basis.determinant() < 0.0:
			continue
		var tipo := ""
		if m is ShaderMaterial:
			if m.shader != SH_MADERA:
				continue
			tipo = str(m.get_instance_id())
		elif m.albedo_texture or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		elif m.emission_enabled:
			tipo = str(m.get_instance_id())
		else:
			tipo = "%.1f|%.1f|%d" % [m.roughness, m.metallic, m.cull_mode]
		var clave := "%s|%d|%d|%d" % [tipo, h.cast_shadow, floori(th.origin.x / celda), floori(th.origin.z / celda)]
		if not grupos.has(clave):
			grupos[clave] = []
		grupos[clave].append([h, th])
