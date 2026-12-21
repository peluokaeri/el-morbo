extends Node
## Ajustes de pantalla y de dispositivos de audio. Se guardan en user://config.cfg y se aplican al arrancar.

const RUTA_CFG := "user://config.cfg"
const MODOS := ["Ventana", "Pantalla completa", "Pantalla completa (sin bordes)"]
const RESOLUCIONES := [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]

var modo := 0
var resolucion := Vector2i(1280, 720)
var vsync := true


func _ready() -> void:
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	modo = int(cfg.get_value("pantalla", "modo", 0))
	resolucion = cfg.get_value("pantalla", "resolucion", Vector2i(1280, 720))
	vsync = bool(cfg.get_value("pantalla", "vsync", true))
	_aplicar_dispositivo("salida", String(cfg.get_value("audio", "salida", "Default")))
	_aplicar_dispositivo("entrada", String(cfg.get_value("audio", "entrada", "Default")))
	if DisplayServer.get_name() != "headless":
		aplicar_pantalla.call_deferred()


func aplicar_pantalla() -> void:
	var w := get_window()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	match modo:
		1:
			w.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		2:
			w.mode = Window.MODE_FULLSCREEN
		_:
			w.mode = Window.MODE_WINDOWED
			var pantalla := DisplayServer.screen_get_usable_rect(w.current_screen).size
			var tam := Vector2i(mini(resolucion.x, pantalla.x), mini(resolucion.y, pantalla.y))
			w.size = tam
			w.position = DisplayServer.screen_get_usable_rect(w.current_screen).position + (pantalla - tam) / 2
	# En pantalla completa el juego se dibuja a la resolución elegida y se escala (si es menor que el monitor).
	if modo != 0:
		w.content_scale_size = Vector2i.ZERO
		var monitor := DisplayServer.screen_get_size(w.current_screen)
		get_viewport().scaling_3d_scale = clampf(float(resolucion.y) / float(monitor.y), 0.5, 1.0)
	else:
		get_viewport().scaling_3d_scale = 1.0


func set_pantalla(nuevo_modo: int, nueva_res: Vector2i, nuevo_vsync: bool) -> void:
	modo = nuevo_modo
	resolucion = nueva_res
	vsync = nuevo_vsync
	_guardar("pantalla", "modo", modo)
	_guardar("pantalla", "resolucion", resolucion)
	_guardar("pantalla", "vsync", vsync)
	aplicar_pantalla()


## Alterna ventana / pantalla completa (F11 o Alt+Enter).
func alternar_pantalla_completa() -> void:
	set_pantalla(0 if modo != 0 else 2, resolucion, vsync)


func dispositivos(cual: String) -> PackedStringArray:
	return AudioServer.get_output_device_list() if cual == "salida" else AudioServer.get_input_device_list()


func dispositivo(cual: String) -> String:
	return AudioServer.output_device if cual == "salida" else AudioServer.input_device


func set_dispositivo(cual: String, nombre: String) -> void:
	_aplicar_dispositivo(cual, nombre)
	_guardar("audio", cual, nombre)


func _aplicar_dispositivo(cual: String, nombre: String) -> void:
	if not dispositivos(cual).has(nombre):
		nombre = "Default"
	if cual == "salida":
		AudioServer.output_device = nombre
	else:
		AudioServer.input_device = nombre


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed):
			alternar_pantalla_completa()
			get_viewport().set_input_as_handled()


func _guardar(seccion: String, clave: String, valor) -> void:
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	cfg.set_value(seccion, clave, valor)
	cfg.save(RUTA_CFG)
