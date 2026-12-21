extends VBoxContainer
## Selector de personaje con vista previa 3D (gira despacito y pone caras).
## Emite "elegido(clave)" cuando cambiás.

signal elegido(clave: String)

var clave := ""
var _vista: SubViewport
var _soporte: Node3D
var _modelo: Node3D
var _malla: MeshInstance3D
var _lbl_nombre: Label
var _lbl_desc: Label
var _botones: Dictionary = {}
var _t := 0.0
var _tam := Vector2i(260, 240)


func _init(tam: Vector2i = Vector2i(260, 240)) -> void:
	_tam = tam


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.custom_minimum_size = Vector2(_tam)
	add_child(cont)
	_vista = SubViewport.new()
	_vista.own_world_3d = true
	_vista.transparent_bg = true
	_vista.size = _tam
	cont.add_child(_vista)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.45, 0.3)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vista.add_child(we)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.95, 2.3)
	cam.fov = 38
	_vista.add_child(cam)
	cam.look_at(Vector3(0, 0.6, 0))
	var luz := DirectionalLight3D.new()
	luz.rotation = Vector3(-0.7, 0.5, 0)
	luz.light_color = Color(1, 0.85, 0.65)
	luz.light_energy = 1.4
	_vista.add_child(luz)
	var contra := OmniLight3D.new()
	contra.position = Vector3(-1, 1.6, -1)
	contra.light_color = Color(1, 0.5, 0.3)
	contra.light_energy = 1.5
	_vista.add_child(contra)
	_soporte = Node3D.new()
	_vista.add_child(_soporte)
	var silla := Bodegon.silla(Geo.madera(Color(0.3, 0.15, 0.07), Color(0.13, 0.05, 0.02), 1, 0.4))
	silla.position = Vector3(0, -0.22, -0.1)
	_soporte.add_child(silla)

	_lbl_nombre = Tema.titulo("", 24)
	_lbl_nombre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_lbl_nombre)
	_lbl_desc = Tema.label("", 15, Color(1, 0.92, 0.8, 0.8))
	_lbl_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_desc.custom_minimum_size.x = _tam.x
	add_child(_lbl_desc)
	var fila := HBoxContainer.new()
	fila.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(fila)
	var grupo := ButtonGroup.new()
	for c in Catalogo.ORDEN:
		var b := Button.new()
		b.text = Catalogo.nombre(c)
		b.toggle_mode = true
		b.button_group = grupo
		b.pressed.connect(_on_boton.bind(c))
		fila.add_child(b)
		_botones[c] = b


func mostrar(c: String) -> void:
	if not Catalogo.existe(c) or c == clave:
		return
	clave = c
	if _botones.has(c):
		_botones[c].button_pressed = true
	var d := Catalogo.datos(c)
	_lbl_nombre.text = d["nombre"]
	_lbl_desc.text = d["descripcion"]
	if _modelo:
		_modelo.queue_free()
	_modelo = (load(d["escena"]) as PackedScene).instantiate()
	_soporte.add_child(_modelo)
	_malla = null
	for m in _modelo.find_children("*", "MeshInstance3D", true, false):
		_malla = m
		break
	var anim: AnimationPlayer = _modelo.find_child("AnimationPlayer", true, false)
	if anim and anim.has_animation("sentado_idle"):
		anim.get_animation("sentado_idle").loop_mode = Animation.LOOP_LINEAR
		anim.play("sentado_idle")


func _on_boton(c: String) -> void:
	Sonidos.tocar("click")
	mostrar(c)
	elegido.emit(c)


func _process(delta: float) -> void:
	_t += delta
	if _soporte:
		_soporte.rotation.y = sin(_t * 0.6) * 0.6
	if _malla and _malla.mesh:
		var i := _malla.find_blend_shape_by_name("smile")
		if i >= 0:
			_malla.set_blend_shape_value(i, clampf(sin(_t * 0.9) * 2.0, 0.0, 1.0))
		var j := _malla.find_blend_shape_by_name("jaw_open")
		if j >= 0:
			_malla.set_blend_shape_value(j, clampf(sin(_t * 9.0) * 0.4, 0.0, 0.4) if fmod(_t, 6.0) > 4.5 else 0.0)
