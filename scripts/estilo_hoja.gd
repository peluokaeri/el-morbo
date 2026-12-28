class_name EstiloHoja
extends StyleBox
## Hoja de carpeta rayada, con margen rojo y agujeros (tu papel en el impostor).

const RENGLON := 64.0

var papel: Texture2D = preload("res://datos/ui/blanco.jpg")


static func crear() -> EstiloHoja:
	var e := EstiloHoja.new()
	e.content_margin_left = 140
	e.content_margin_right = 60
	e.content_margin_top = 58
	e.content_margin_bottom = 50
	return e


func _draw(ci: RID, r: Rect2) -> void:
	for i in 4:
		RenderingServer.canvas_item_add_rect(ci, Rect2(r.position + Vector2(-2, 5.0 + 5.0 * i), r.size + Vector2(4, 0)), Color(0, 0, 0, 0.13))
	RenderingServer.canvas_item_add_texture_rect(ci, r, papel.get_rid())
	var y := r.position.y + RENGLON
	while y < r.end.y - 8.0:
		RenderingServer.canvas_item_add_rect(ci, Rect2(r.position.x, y, r.size.x, 2), Color(0.38, 0.52, 0.68, 0.55))
		y += RENGLON
	RenderingServer.canvas_item_add_rect(ci, Rect2(r.position.x + 96, r.position.y, 3, r.size.y), Color(0.8, 0.25, 0.22, 0.6))
	for f in [0.17, 0.5, 0.83]:
		RenderingServer.canvas_item_add_circle(ci, Vector2(r.position.x + 50, r.position.y + r.size.y * f), 16.0, Color("#1c120b"), true)
