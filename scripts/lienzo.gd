class_name Lienzo
extends Control
## Raíz de cada pantalla de interfaz. Se diseña siempre para 1080 de alto y se escala sola:
## se ve del mismo tamaño en 720p, 1080p o 4K. No toca la escala de la ventana (ni el mouse).

const ALTO := 1080.0
const ANCHO_MIN := 1720.0   ## en monitores 4:3 se achica un poco más para que entre todo


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Tema.obtener()


func _enter_tree() -> void:
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()


func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(_ajustar)


func _ajustar() -> void:
	var v := get_viewport().get_visible_rect().size
	var e := minf(v.y / ALTO, v.x / ANCHO_MIN)
	scale = Vector2(e, e)
	position = Vector2.ZERO
	size = v / e


## De píxeles de la ventana (por ejemplo, lo que da unproject_position) a este lienzo.
func a_lienzo(p: Vector2) -> Vector2:
	return p / scale.x
