class_name UiPausa
extends Control
## Pausa (ESC): a la izquierda la comanda con las opciones y las teclas; a la derecha, el volumen
## de cada jugador y de tu micrófono, sin entrar a ningún menú.

signal seguir
signal opciones

const TECLAS := [["E", "Usar lo que mirás"], ["T", "Gestos"], ["B", "Susurrar al de al lado"], ["C", "Usar tu premio sorpresa"], ["Y", "Chat"], ["M", "Mutearte"], ["Tab", "Puntos"], ["F11", "Pantalla completa"]]

var _volumenes: PanelContainer
var _volver: Button
var _lista: UiVolumenes


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sombra := ColorRect.new()
	sombra.color = Color(0.04, 0.02, 0.01, 0.55)
	sombra.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sombra.mouse_filter = Control.MOUSE_FILTER_IGNORE   # un clic afuera de los papeles vuelve al juego
	add_child(sombra)

	var papel := Tema.comanda()
	papel.position = Vector2(70, 66)
	papel.custom_minimum_size.x = 520
	Tema.torcer(papel, -0.8)
	add_child(papel)
	var caja := Tema.columna(8)
	papel.add_child(caja)
	caja.add_child(Tema.titulo("Pausa", 58))
	caja.add_child(HSeparator.new())
	var b := Tema.boton_chapa("Seguir jugando")
	b.pressed.connect(func(): seguir.emit())
	caja.add_child(b)
	_renglon(caja, "Opciones").pressed.connect(func(): opciones.emit())
	if Red.codigo_sala != "":
		var cod := _renglon(caja, "Copiar el código")
		cod.tooltip_text = "Lo copia sin mostrarlo. Pasalo por privado."
		cod.pressed.connect(func():
			DisplayServer.clipboard_set(Red.codigo_sala)
			cod.text = "Copiado"
			get_tree().create_timer(1.5).timeout.connect(func():
				if is_instance_valid(cod):
					cod.text = "Copiar el código"))
	_volver = _renglon(caja, "Volver al lobby")
	_volver.pressed.connect(Juego.volver_al_lobby)
	_renglon(caja, "Salir de la mesa").pressed.connect(Red.salir)
	var aire := Control.new()
	aire.custom_minimum_size.y = 14
	caja.add_child(aire)
	caja.add_child(Tema.negrita("Teclas"))
	var grilla := GridContainer.new()
	grilla.columns = 2
	grilla.add_theme_constant_override("h_separation", 26)
	grilla.add_theme_constant_override("v_separation", 8)
	caja.add_child(grilla)
	for t in TECLAS:
		var f := Tema.fila(12)
		f.add_child(Tema.tecla(t[0]))
		f.add_child(Tema.label(t[1]))
		grilla.add_child(f)

	_volumenes = Tema.comanda()
	_volumenes.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_volumenes.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_volumenes.offset_left = -50
	_volumenes.offset_right = -50
	_volumenes.offset_top = 42
	_volumenes.custom_minimum_size.x = 580
	Tema.torcer(_volumenes, 0.8)
	Tema.a_medida(_volumenes)
	add_child(_volumenes)
	_lista = UiVolumenes.new()
	_volumenes.add_child(_lista)


func _renglon(caja: Control, texto: String) -> Button:
	var b := Tema.boton_texto(texto, 30, Tema.TINTA, true)
	b.add_theme_font_override("font", Tema.IMPRESA_NEGRITA)
	caja.add_child(b)
	return b


func abrir() -> void:
	visible = true
	_volver.visible = Red.soy_host()
	_lista.armar()


## Si M cambió el micrófono con la pausa abierta.
func actualizar() -> void:
	_lista.actualizar()
