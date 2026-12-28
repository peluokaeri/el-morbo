class_name EstiloChapa
extends StyleBox
## Chapa pintada del bodegón: fondo liso, borde dorado y filete fino por adentro.

const BORDO := Color("#871c18")
const DORADO := Color("#e0a63a")

var fondo := BORDO
var filo := DORADO
var filete := false      ## línea fina interior (carteles de los minijuegos, tragamonedas)
var halo := 0.0          ## brillo alrededor (elegido)


static func crear(f: Color, b: Color, margen_x: float, margen_y: float, con_filete := false, h := 0.0) -> EstiloChapa:
	var e := EstiloChapa.new()
	e.fondo = f
	e.filo = b
	e.filete = con_filete
	e.halo = h
	e.content_margin_left = margen_x
	e.content_margin_right = margen_x
	e.content_margin_top = margen_y
	e.content_margin_bottom = margen_y
	return e


func _draw(ci: RID, r: Rect2) -> void:
	for i in 3:
		RenderingServer.canvas_item_add_rect(ci, Rect2(r.position + Vector2(-1, 3.0 + 3.0 * i), r.size + Vector2(2, 0)), Color(0, 0, 0, 0.15))
	if halo > 0.0:
		for i in 7:
			RenderingServer.canvas_item_add_rect(ci, r.grow(3.0 + 3.0 * i), Color(1.0, 0.77, 0.35, 0.09 * halo))
	RenderingServer.canvas_item_add_rect(ci, r, fondo)
	_marco(ci, r.grow(-3.0), 3.0, filo)
	if filete:
		_marco(ci, r.grow(-10.0), 1.5, filo.lightened(0.25))


func _marco(ci: RID, r: Rect2, g: float, c: Color) -> void:
	RenderingServer.canvas_item_add_rect(ci, Rect2(r.position, Vector2(r.size.x, g)), c)
	RenderingServer.canvas_item_add_rect(ci, Rect2(r.position.x, r.end.y - g, r.size.x, g), c)
	RenderingServer.canvas_item_add_rect(ci, Rect2(r.position, Vector2(g, r.size.y)), c)
	RenderingServer.canvas_item_add_rect(ci, Rect2(r.end.x - g, r.position.y, g, r.size.y), c)
