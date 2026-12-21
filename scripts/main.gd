extends Node
## Raíz del juego: alterna entre el menú y la mesa del bodegón.

const MenuScript = preload("res://scripts/menu.gd")
const MesaScript = preload("res://scripts/mesa.gd")

var _actual: Node = null


func _ready() -> void:
	Red.conectado.connect(_ir_a_mesa)
	Red.desconectado.connect(_ir_a_menu)
	_ir_a_menu("")


func _ir_a_menu(motivo: String) -> void:
	var menu: Control = MenuScript.new()
	menu.name = "Menu"
	_cambiar(menu)
	if motivo != "":
		menu.mostrar_estado(motivo)


func _ir_a_mesa() -> void:
	var mesa: Node3D = MesaScript.new()
	mesa.name = "Mesa"  # mismo camino en todas las PCs: /root/Main/Mesa
	_cambiar(mesa)


func _cambiar(nuevo: Node) -> void:
	if _actual:
		remove_child(_actual)
		_actual.queue_free()
	_actual = nuevo
	add_child(nuevo)
