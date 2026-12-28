class_name Fosforos3D
extends Node3D
## Las vidas de cada uno en la ruleta, arriba de la cabeza: fósforos prendidos y quemados.

const PIXEL := 0.0009
const SEPARACION := 0.055

const PRENDIDO: Texture2D = preload("res://datos/ui/fosforo.png")
const QUEMADO: Texture2D = preload("res://datos/ui/fosforo_quemado.png")

var _puesto := Vector2i(-1, -1)


func poner(quedan: int, total: int) -> void:
	if _puesto == Vector2i(quedan, total):
		return
	_puesto = Vector2i(quedan, total)
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var n := maxi(quedan, total)
	for i in n:
		var s := Sprite3D.new()
		s.texture = PRENDIDO if i < quedan else QUEMADO
		s.pixel_size = PIXEL
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.shaded = false
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		# Corrido en píxeles y no en metros: así quedan en fila desde cualquier cámara
		s.offset = Vector2((i - (n - 1) / 2.0) * SEPARACION / PIXEL, 0)
		add_child(s)
