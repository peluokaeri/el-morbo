extends Node
## Ajustes de pantalla y de dispositivos de audio. Se guardan en user://config.cfg y se aplican al arrancar.

const RUTA_CFG := "user://config.cfg"
const MODOS := ["Ventana", "Pantalla completa", "Pantalla completa (sin bordes)"]
const RESOLUCIONES := [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]

var modo := 0
var resolucion := Vector2i(1280, 720)
var vsync := true
## Calidad gráfica: 0 baja, 1 media, 2 alta. Para PCs que no tiran el juego fluido.
const CALIDADES := ["Baja (PC floja)", "Media", "Alta"]
var calidad := 2
## Sangre (solo en esta PC, para streams): 0 mucha, 1 poca, 2 nada (en vez de sangre, polvo).
const SANGRES := ["Mucha", "Poca", "Nada (polvo en vez de sangre)"]
var sangre := 0


## El juego se llamaba "El Morbo" y Godot guarda las opciones en una carpeta con el nombre del juego.
## Al cambiarlo a "La cuenta, por favor" (2026-12-28), la primera vez se copian las opciones viejas.
func _init() -> void:
	if FileAccess.file_exists("user://config.cfg"):
		return
	var viejo := OS.get_user_data_dir().get_base_dir().path_join("El Morbo").path_join("config.cfg")
	if FileAccess.file_exists(viejo):
		DirAccess.copy_absolute(viejo, OS.get_user_data_dir().path_join("config.cfg"))


func _ready() -> void:
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	modo = int(cfg.get_value("pantalla", "modo", 0))
	resolucion = cfg.get_value("pantalla", "resolucion", Vector2i(1280, 720))
	vsync = bool(cfg.get_value("pantalla", "vsync", true))
	calidad = clampi(int(cfg.get_value("pantalla", "calidad", 2)), 0, 2)
	sangre = clampi(int(cfg.get_value("juego", "sangre", 0)), 0, 2)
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
	var escala := 1.0
	if modo != 0:
		w.content_scale_size = Vector2i.ZERO
		var monitor := DisplayServer.screen_get_size(w.current_screen)
		escala = clampf(float(resolucion.y) / float(monitor.y), 0.5, 1.0)
	aplicar_calidad(escala)


## Aplica la calidad a la ventana y a todos los entornos (WorldEnvironment) que haya en la escena.
func aplicar_calidad(escala_pantalla: float = -1.0) -> void:
	var vp := get_viewport()
	if escala_pantalla < 0.0:
		escala_pantalla = 1.0
		if modo != 0:
			var monitor := DisplayServer.screen_get_size(get_window().current_screen)
			escala_pantalla = clampf(float(resolucion.y) / float(monitor.y), 0.5, 1.0)
	# Baja: el 3D se dibuja al 75 % y se agranda con FSR (casi no se nota y rinde mucho más).
	if calidad == 0:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		vp.scaling_3d_scale = escala_pantalla * 0.75
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = escala_pantalla
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X][calidad]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if calidad == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	var filtro: RenderingServer.ShadowQuality = [RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][calidad]
	RenderingServer.positional_soft_shadow_filter_set_quality(filtro)
	RenderingServer.directional_soft_shadow_filter_set_quality(filtro)
	RenderingServer.environment_set_ssao_quality(
		RenderingServer.ENV_SSAO_QUALITY_LOW if calidad == 1 else RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50, 300)
	for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		aplicar_entorno((we as WorldEnvironment).environment)
	get_tree().call_group("bodegon", "aplicar_calidad", calidad)


## Lo que pesa de cada entorno: niebla volumétrica (solo alta), sombreado de rincones (SSAO) y brillo.
func aplicar_entorno(env: Environment) -> void:
	if env == null:
		return
	if not env.has_meta("niebla_orig"):
		env.set_meta("niebla_orig", env.volumetric_fog_enabled)
		env.set_meta("ssao_orig", env.ssao_enabled)
		env.set_meta("glow_orig", env.glow_enabled)
	env.volumetric_fog_enabled = bool(env.get_meta("niebla_orig")) and calidad == 2
	env.ssao_enabled = bool(env.get_meta("ssao_orig")) and calidad >= 1
	env.glow_enabled = bool(env.get_meta("glow_orig")) and calidad >= 1


func set_sangre(nueva: int) -> void:
	sangre = clampi(nueva, 0, 2)
	_guardar("juego", "sangre", sangre)


func set_calidad(nueva: int) -> void:
	calidad = clampi(nueva, 0, 2)
	_guardar("pantalla", "calidad", calidad)
	aplicar_calidad()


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
