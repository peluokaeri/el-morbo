class_name Logo
extends Control
## El cartel fileteado del juego, colgado de dos cadenas. El origen está en el techo, en el
## medio del cartel: así, rotándolo, se hamaca como un cartel de verdad.

const ANCHO := 760.0
const ALTO := 287.0

var chapa: TextureRect


func _init(cadena := 64.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for x in [-243.0, 243.0]:
		var c := ColorRect.new()
		c.color = Color("#5a5247")
		# Sobra para arriba: al hamacarse no se ve dónde termina
		c.position = Vector2(x - 3.0, -300)
		c.size = Vector2(6, cadena + 326.0)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	chapa = TextureRect.new()
	chapa.texture = preload("res://datos/ui/chapa.png")
	chapa.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chapa.position = Vector2(-ANCHO / 2.0, cadena)
	chapa.size = Vector2(ANCHO, ALTO)
	chapa.pivot_offset = chapa.size / 2.0
	chapa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(chapa)
	var arriba := Tema.titulo("La cuenta,", 92, Tema.DORADO)
	arriba.position = Vector2(0, 60)
	var abajo := Tema.titulo("por favor", 62, Color("#fff1cf"))
	abajo.position = Vector2(0, 152)
	for l in [arriba, abajo]:
		l.size.x = ANCHO
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chapa.add_child(l)
