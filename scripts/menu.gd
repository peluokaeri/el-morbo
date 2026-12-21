extends Control
## Menú de entrada: nombre, crear partida o unirse con la IP del host.

const RUTA_CFG := "user://config.cfg"

var _nombre: LineEdit
var _ip: LineEdit
var _estado: Label
var _maximo: SpinBox
var _botones: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Tema.obtener()
	var fondo := ColorRect.new()
	fondo.color = Color(0.1, 0.05, 0.025)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)

	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centro)
	var fila_central := HBoxContainer.new()
	fila_central.add_theme_constant_override("separation", 24)
	centro.add_child(fila_central)
	var panel_pj := PanelContainer.new()
	fila_central.add_child(panel_pj)
	var caja_pj := VBoxContainer.new()
	panel_pj.add_child(caja_pj)
	caja_pj.add_child(Tema.titulo("Elegí tu personaje", 26))
	var selector = preload("res://scripts/selector_personaje.gd").new(Vector2i(340, 340))
	caja_pj.add_child(selector)
	selector.mostrar(Red._personaje_preferido(0))
	selector.elegido.connect(Red.elegir_personaje)
	var panel := PanelContainer.new()
	fila_central.add_child(panel)
	var caja := VBoxContainer.new()
	caja.custom_minimum_size = Vector2(420, 0)
	caja.add_theme_constant_override("separation", 10)
	panel.add_child(caja)

	var titulo := Tema.titulo("EL MORBO", 72)
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caja.add_child(titulo)
	var sub := Tema.label("Bodegón de minijuegos · v" + Red.VERSION, 16, Color(1, 0.9, 0.75, 0.7))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caja.add_child(sub)
	caja.add_child(HSeparator.new())

	caja.add_child(_texto("Tu nombre"))
	_nombre = LineEdit.new()
	_nombre.placeholder_text = "Ej: Pelu"
	_nombre.max_length = 20
	caja.add_child(_nombre)

	var fila_max := HBoxContainer.new()
	fila_max.add_child(_texto("Si sos host: números del 1 al"))
	_maximo = SpinBox.new()
	_maximo.min_value = 5
	_maximo.max_value = 1000
	fila_max.add_child(_maximo)
	caja.add_child(fila_max)
	var crear := Button.new()
	crear.text = "Crear partida (soy el host)"
	crear.pressed.connect(_on_crear)
	caja.add_child(crear)
	caja.add_child(HSeparator.new())

	caja.add_child(_texto("IP del host (la de Tailscale/ZeroTier)"))
	_ip = LineEdit.new()
	_ip.placeholder_text = "Ej: 100.101.102.103  (o 127.0.0.1 para probar en la misma PC)"
	caja.add_child(_ip)
	var unirse := Button.new()
	unirse.text = "Unirse"
	unirse.pressed.connect(_on_unirse)
	caja.add_child(unirse)
	_ip.text_submitted.connect(func(_t): _on_unirse())

	var micro := CheckBox.new()
	micro.text = "Usar micrófono (chat de voz en el juego, mejor con auriculares)"
	micro.button_pressed = Micro.activo
	micro.toggled.connect(Micro.set_activo)
	caja.add_child(micro)

	_estado = Label.new()
	_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_estado.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_estado.add_theme_color_override("font_color", Color(1, 0.6, 0.45))
	caja.add_child(_estado)

	_botones = [crear, unirse]

	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	_nombre.text = cfg.get_value("menu", "nombre", "")
	_ip.text = cfg.get_value("menu", "ip", "")
	_maximo.value = cfg.get_value("partida", "maximo", 100)

	Red.error_conexion.connect(_on_error)


func mostrar_estado(texto: String) -> void:
	_estado.text = texto


func _texto(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


func _guardar() -> void:
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	cfg.set_value("menu", "nombre", _nombre.text.strip_edges())
	cfg.set_value("menu", "ip", _ip.text.strip_edges())
	cfg.set_value("partida", "maximo", int(_maximo.value))
	cfg.save(RUTA_CFG)


func _nombre_ok() -> bool:
	if _nombre.text.strip_edges() == "":
		mostrar_estado("Poné un nombre primero.")
		_nombre.grab_focus()
		return false
	return true


func _on_crear() -> void:
	if not _nombre_ok():
		return
	_guardar()
	Red.hostear(_nombre.text.strip_edges())


func _on_unirse() -> void:
	if not _nombre_ok():
		return
	if _ip.text.strip_edges() == "":
		mostrar_estado("Poné la IP del host.")
		return
	_guardar()
	mostrar_estado("Conectando a %s..." % _ip.text.strip_edges())
	_set_botones(false)
	Red.unirse(_ip.text, _nombre.text.strip_edges())


func _on_error(motivo: String) -> void:
	mostrar_estado(motivo)
	_set_botones(true)


func _set_botones(activos: bool) -> void:
	for b in _botones:
		b.disabled = not activos
