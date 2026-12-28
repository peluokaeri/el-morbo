class_name BarraVoz
extends Control
## Nivel del micrófono: palitos verdes dibujados sobre el papel.

const PALITOS := 23

var nivel := 0.0:
	set(v):
		nivel = v
		queue_redraw()
var se_oye := false


func _init() -> void:
	custom_minimum_size = Vector2(388, 36)


func _draw() -> void:
	var paso := size.x / PALITOS
	var hasta := int(ceil(clampf(nivel, 0.0, 1.0) * PALITOS))
	for i in PALITOS:
		var prendido := i < hasta
		var alto := size.y * (0.35 + 0.6 * absf(sin(i * 0.9 + 0.4))) if prendido else 10.0
		var color := (Tema.VERDE if se_oye else Color(Tema.TINTA, 0.55)) if prendido else Color(Tema.TINTA, 0.22)
		draw_rect(Rect2(i * paso, (size.y - alto) / 2.0, paso - 5.0, alto), color)
