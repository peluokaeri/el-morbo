extends PopupPanel
## Solo para desarrollo (pelu, 2026-12-29), como los bots: existe solo en el editor (Red.bots_permitidos).
## F10 en la mesa: elegís un evento y a quién le toca, y lo largás ya.

const EventosScript := preload("res://scripts/eventos.gd")

var mesa: Node
var _evento: OptionButton
var _quien: OptionButton
var _premio: OptionButton
var _premios: Array = []
var _claves: Array = []
var _ids: Array = []


func _ready() -> void:
	var col := Tema.columna(10)
	add_child(col)
	col.add_child(Tema.negrita("Probar un evento (solo en el editor)"))
	_evento = OptionButton.new()
	for c in EventosScript.EVENTOS:
		_claves.append(c)
		_evento.add_item(str(EventosScript.EVENTOS[c].nombre))
	col.add_child(_evento)
	col.add_child(Tema.label("A quién le toca (si le toca a uno):", 22))
	_quien = OptionButton.new()
	col.add_child(_quien)
	var lanzar := Tema.boton_texto("Lanzar", 26, Tema.TINTA, true)
	lanzar.pressed.connect(_lanzar)
	col.add_child(lanzar)
	# Premios sorpresa: se lo trae el mozo, como si hubieras ganado.
	col.add_child(Tema.label("Premio sorpresa (se lo trae el mozo):", 22))
	_premio = OptionButton.new()
	for t in Sorpresas.NOMBRES:
		_premios.append(t)
		_premio.add_item(Sorpresas.NOMBRES[t][0])
	col.add_child(_premio)
	var dar := Tema.boton_texto("Que lo gane", 26, Tema.TINTA, true)
	dar.pressed.connect(_dar)
	col.add_child(dar)


func abrir() -> void:
	_quien.clear()
	_ids = [0]
	_quien.add_item("Al azar")
	for id in Red.jugadores:
		_ids.append(id)
		_quien.add_item(Red.nombre_de(id) + (" (vos)" if id == Red.mi_id() else ""))
	popup_centered()


func _dar() -> void:
	var a: int = _ids[maxi(_quien.selected, 0)]
	a = Red.mi_id() if a == 0 else a
	mesa.premios.probar(a, _premios[maxi(_premio.selected, 0)])
	hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _lanzar() -> void:
	var clave: String = _claves[_evento.selected]
	var a: int = _ids[maxi(_quien.selected, 0)]
	if mesa.eventos.activo != "":
		mesa.aviso_temporal("Ya hay un evento andando")
		return
	mesa.eventos.forzar(clave, a)
	hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
