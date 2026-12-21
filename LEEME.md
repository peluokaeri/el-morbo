# El Morbo

Party game de minijuegos en un bodegón argentino. Godot 4.8, multijugador host + amigos (sin servidores).

## Abrirlo

1. Bajá **Godot 4.8 (versión estándar, no la .NET)** de https://godotengine.org/download
2. Abrí Godot → **Importar** → elegí el `project.godot` de esta carpeta.
3. **F5** para jugar.

## Probar solo en tu PC (antes de llamar a los pibes)

En el editor: **Depurar → Personalizar instancias de ejecución…** → activá *Habilitar múltiples instancias* y poné 3.
Al apretar F5 se abren 3 ventanas: en una tocás **Crear partida**, en las otras ponés la IP `127.0.0.1` y **Unirse**.

## Jugar con amigos por internet

Usamos **Tailscale** (gratis) para que parezca que están todos en la misma red:

1. Todos instalan Tailscale (https://tailscale.com/download) y entran con su cuenta.
2. El host invita a los amigos a su red: en el panel de Tailscale → *Share* de su máquina, o *Invite users*.
3. El host abre el juego y toca **Crear partida**. Arriba a la izquierda le aparece su IP (empieza con `100.`).
4. Los amigos ponen esa IP y tocan **Unirse**.
5. La primera vez Windows pregunta por el firewall: **Permitir** (redes privadas y públicas).

El puerto es el **7777 UDP**. Todos tienen que tener la misma versión del juego.
La voz va por **Discord** por ahora.

### Pasarle el juego a los amigos

- Opción fácil: que instalen Godot 4.8 y abran este proyecto igual que vos.
- Opción .exe: en Godot, **Proyecto → Exportar… → Agregar → Windows Desktop** (la primera vez te pide bajar las *export templates*, aceptá). Exportá, y pasales el `.exe` + `.pck` en un zip.

## Minijuego 1: El número en la frente

- Cada uno tiene un número arriba de la cabeza. Ves el de todos menos el tuyo.
- En tu turno preguntás en voz alta lo que quieras para acercarte a tu número; los demás contestan.
- **Pasar turno** o **¡Adivinar!**. Si le pegás quedás ganador en ese orden; si no, pasa el turno.
- Los turnos van en sentido horario. El último que queda sin adivinar pierde.
- Puntos: el primero se lleva N (cantidad de jugadores), el segundo N-1… el último 0.
- El host elige el número máximo y los segundos por turno (0 = sin límite), y puede cortar el minijuego.

Controles: click derecho + mouse para mirar alrededor, ruedita del mouse para centrar.

## Cómo está armado el código

| Archivo | Qué hace |
|---|---|
| `scripts/red.gd` (autoload `Red`) | Conexión ENet host/cliente, lista de jugadores y asientos |
| `scripts/juego.gd` (autoload `Juego`) | Sistema compartido: puntajes, rondas, arranca/cierra minijuegos |
| `scripts/mesa.gd` | El bodegón, la mesa, la cámara en primera persona y el lobby |
| `scripts/personaje.gd` | Personaje sentado (placeholder). Ganchos: `cargar_modelo()`, `set_boca()`, `set_expresion()` |
| `minijuegos/minijuego.gd` | Clase base `Minijuego`: turnos en sentido horario, timer, avisos, fin con puntos |
| `minijuegos/numero_cabeza.gd` | Minijuego 1 |

El host es la autoridad: reparte los números y valida cada jugada.

### Sumar un minijuego nuevo

1. Crear `minijuegos/mi_juego.gd` con `extends Minijuego`.
2. Sobreescribir `_al_preparar()` (UI), `_al_iniciar_servidor()` (lógica del host), `puede_jugar(id)`, etc.
3. Registrarlo en `MINIJUEGOS` dentro de `scripts/juego.gd` y agregar su botón en el lobby (`mesa.gd`).

### Cuando estén los modelos de Blender

Exportar cada personaje como `.glb` (cara mirando hacia -Z, sentado, origen en el piso bajo la silla)
y llamar `personaje.cargar_modelo(load("res://personajes/don_mono.glb"))`.
Mandíbula separada → `set_boca(0..1)`; expresiones con shape keys → `set_expresion("nombre")`.

## Pendiente / ideas

- Elegir personaje en el lobby.
- Boca movida por el micrófono (volumen local enviado por red).
- Escenario del bodegón modelado (hoy es con formas básicas).
- Que los que entran tarde puedan mirar como espectadores.
