class_name EstiloPizarron
extends StyleBox
## Pizarrón con marco de madera.

const MARCO := 22.0

var pizarra: Texture2D = preload("res://datos/ui/pizarron.jpg")
var madera: Texture2D = preload("res://datos/ui/madera.jpg")


static func crear(margen_x: float, margen_y: float) -> EstiloPizarron:
	var e := EstiloPizarron.new()
	e.content_margin_left = margen_x + MARCO
	e.content_margin_right = margen_x + MARCO
	e.content_margin_top = margen_y + MARCO
	e.content_margin_bottom = margen_y + MARCO
	return e


func _draw(ci: RID, r: Rect2) -> void:
	for i in 4:
		RenderingServer.canvas_item_add_rect(ci, Rect2(r.position + Vector2(-2, 5.0 + 5.0 * i), r.size + Vector2(4, 0)), Color(0, 0, 0, 0.13))
	var m := MARCO
	var t := madera.get_rid()
	var ancho := Rect2(0, 0, 1000, 40)
	# Parantes parados (la veta va acostada: se dibujan transpuestos, con ancho y alto cambiados) y después los travesaños
	for x in [r.position.x, r.end.x - m]:
		RenderingServer.canvas_item_add_texture_rect_region(ci, Rect2(x, r.position.y, r.size.y, m), t, Rect2(0, 90, 1000, 40), Color(0.86, 0.86, 0.86), true)
	for y in [r.position.y, r.end.y - m]:
		RenderingServer.canvas_item_add_texture_rect_region(ci, Rect2(r.position.x, y, r.size.x, m), t, ancho)
	RenderingServer.canvas_item_add_rect(ci, Rect2(r.position, Vector2(r.size.x, 2)), Color(1, 0.86, 0.66, 0.35))
	var d := r.grow(-m)
	RenderingServer.canvas_item_add_texture_rect(ci, d, pizarra.get_rid())
	# Sombra del marco sobre la pizarra
	for i in 5:
		var g := 3.0 + 4.0 * i
		RenderingServer.canvas_item_add_rect(ci, Rect2(d.position, Vector2(d.size.x, g)), Color(0, 0, 0, 0.1))
		RenderingServer.canvas_item_add_rect(ci, Rect2(d.position, Vector2(g, d.size.y)), Color(0, 0, 0, 0.07))
