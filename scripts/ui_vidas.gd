class_name UiVidas
extends HBoxContainer
## Tus vidas en la ruleta, en fósforos: prendidos los que te quedan, quemados los que perdiste.

var _quedan := -1
var _total := 0
var _fosforos: HBoxContainer
var _texto: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 26)
	_fosforos = Tema.fila(0)
	add_child(_fosforos)
	_texto = Tema.suelto("", 34)
	_texto.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_texto)


func poner(quedan: int, total: int) -> void:
	if quedan == _quedan and total == _total:
		return
	var perdio := _quedan >= 0 and quedan < _quedan
	_quedan = quedan
	_total = total
	for f in _fosforos.get_children():
		_fosforos.remove_child(f)
		f.queue_free()
	for i in maxi(total, quedan):
		_fosforos.add_child(Tema.icono("fosforo" if i < quedan else "fosforo_quemado", 140))
	_texto.text = "Te queda 1 vida" if quedan == 1 else ("Te quedan %d vidas" % quedan if quedan > 0 else "")
	if perdio and is_inside_tree():
		modulate = Color(2.0, 0.8, 0.6)
		create_tween().tween_property(self, "modulate", Color.WHITE, 0.7)
