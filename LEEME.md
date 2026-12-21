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
La voz va **dentro del juego**: hablás por tu micrófono y se escucha desde la cabeza de tu personaje (con sonido 3D). Usen **auriculares** para que no se acople. **M** mutea. En **Opciones** (menú principal o ESC) ajustás los volúmenes (general, voces, efectos) y podés activar **push to talk** (por defecto la **V**, se puede cambiar). Si estás muteado o no apretás la tecla, la boca de tu personaje no se mueve.

### Pasarle el juego a los amigos

- Opción fácil: que instalen Godot 4.8 y abran este proyecto igual que vos.
- Opción .exe: en Godot, **Proyecto → Exportar… → Agregar → Windows Desktop** (la primera vez te pide bajar las *export templates*, aceptá). Exportá, y pasales el `.exe` + `.pck` en un zip.

## Lobby

Al entrar quedan todos parados en fila en el bodegón, y van apareciendo a medida que se suman.
Con las flechitas abajo de tu personaje lo cambiás (es el **único** lugar donde se elige personaje). Arriba el host elige el minijuego (y hasta qué número),
y con **EMPEZAR** se sientan todos a la mesa. Desde la pausa (ESC) el host puede volver al lobby.

## Personajes

Se eligen solo en el lobby. En el menú principal, **Personajes** los muestra todos: **El Tano**, **Don Mono HDP**, **Beto**, **Trapstar**, **babycacapoop**, **Drowned** y **Gustavo Chupete**.
Los modelos están en `personajes/` y se configuran en `scripts/catalogo.gd` (tamaño, altura en la silla y dónde va el papelito).
Las manos quedan quietas sobre la mesa, a los costados del anotador. En primera persona no se dibujan tu cabeza ni tu cuello
y la cámara va un poquito adelante, así te ves el cuerpo y las manos sin cosas raras; los demás te ven entero.

## Minijuego 1: El número en la frente

- Cada uno tiene un papelito pegado en la frente con un número. Ves el de los demás **solo si te están mirando** (el papelito sigue la cabeza), y el tuyo nunca. Así que: "¡mirame que no te veo el número!".
- **No hay turnos**: se organizan hablando ("che, ahora pregunto yo"). Preguntás lo que quieras para acercarte a tu número y los demás contestan.
- **2 intentos** cada uno. Para adivinar mirás tu **anotador** sobre la mesa (abajo, adelante tuyo): aparece **[E] Adivinar**. Con **E** tu personaje agarra la hoja del anotador (que desaparece de la mesa) y la sostiene en pinza de una esquina, así todos ven que vas a jugarte. Escribís el número, **Enter** confirma y **Esc** la suelta sin gastar intento.
- Si le pegás, ganaste: seguís en la mesa mirando y hablando. Si errás los dos, se te hincha la cabeza y explota, el cuerpo cae sobre la mesa y la sangre queda en el lugar hasta la próxima ronda (a los de al lado los salpica un rato, y la cámara también, apenas un segundo).
- Muerto pasás a **espectador**: ves la mesa desde arriba en 3 tomas (click, espacio o 1 2 3 para cambiar). Los muertos no hablan, solo escuchan.
- **Mano a mano**: si quedan dos y uno adivina, el otro tiene **1 minuto** para preguntar y jugarse, con los intentos que le queden (si no intentó nunca, conserva los 2). Si no adivina a tiempo, explota.
- Si queda uno solo sin adivinar y los demás están todos muertos, tiene una **última chance** de un solo intento (también con 1 minuto).
- Cuando ya nadie puede adivinar, aparece el cartel con los ganadores (o "Perdieron todos") y vuelven al lobby.
- Puntos: el primero en adivinar se lleva N (cantidad de jugadores), el segundo N-1… Los que quedan afuera, 0.
- El host elige el número máximo en el lobby, y con **R** arranca una ronda nueva en la mesa.

En la mesa no hay interfaz: solo los controles chiquitos arriba a la izquierda.

Controles:
- **Mouse**: mirar alrededor (tu cabeza gira igual para los demás). Click vuelve a capturar el mouse.
- **E** (mirando tu anotador): agarrar la hoja para adivinar. **Enter** confirma, **Esc** la suelta.
- **ESC**: pausa (seguir, que me escuchen, opciones, salir).
- **V** (si activaste push to talk): mantener para hablar.
- **TAB** (mantener): ver la tabla de puntos.
- **M**: mutear/desmutear el micrófono. La boca de cada personaje se mueve con su voz, y la voz suena desde su cabeza (si mirás a la izquierda, el que tenés a la derecha se escucha a la derecha).
- **R** (host, entre rondas): nueva ronda.

## Cómo está armado el código

| Archivo | Qué hace |
|---|---|
| `scripts/menu.gd` | Menú principal: Jugar, Personajes (galería), Modos de juego, Opciones, Salir |
| `scripts/red.gd` (autoload `Red`) | Conexión ENet host/cliente, lista de jugadores y asientos |
| `scripts/juego.gd` (autoload `Juego`) | Sistema compartido: puntajes, rondas, arranca/cierra minijuegos |
| `scripts/lobby.gd`, `scripts/figura_lobby.gd` | Lobby: jugadores parados en fila, cambio de personaje, el host elige el minijuego |
| `scripts/gore.gd` | Explosión del que pierde: gotas, pedazos y manchas de sangre |
| `scripts/mesa.gd` | Personajes en la mesa, cámara en primera persona, sincroniza mirada y boca, lobby |
| `scripts/bodegon.gd` | El escenario armado por código (hasta tener el modelado) |
| `scripts/geo.gd` | Ayudas para armar objetos (piezas torneadas, materiales) |
| `scripts/tema.gd` | Estilo de la interfaz |
| `scripts/sonidos.gd` (autoload `Sonidos`) | Sonidos sintetizados |
| `scripts/microfono.gd` (autoload `Micro`) | Chat de voz: micrófono, compresión, envío y volumen para la boca |
| `shaders/` | Materiales: baldosas, madera, revoque, mantel, tele |
| `scripts/personaje.gd` | Personaje sentado: modelo, animación, mirada, boca (jaw_open), parpadeo, caras, papelito, voz 3D |
| `scripts/catalogo.gd` | Lista de personajes elegibles |
| `scripts/mirada_modifier.gd` | Gira pecho, cuello y cabeza hacia donde mira el jugador, y mueve brazos (IK) y dedos |
| `scripts/panel_opciones.gd` | Opciones: volúmenes y push to talk (menú y pausa) |
| `minijuegos/minijuego.gd` | Clase base `Minijuego`: jugadores, avisos, fin con puntos (los turnos son opcionales) |
| `minijuegos/numero_cabeza.gd` | Minijuego 1 |

El host es la autoridad: reparte los números y valida cada jugada.

### Sumar un minijuego nuevo

1. Crear `minijuegos/mi_juego.gd` con `extends Minijuego`.
2. Sobreescribir `_al_preparar()` (preparar la mesa), `_al_iniciar_servidor()` (lógica del host), `puede_jugar(id)`, etc.
3. Registrarlo en `MINIJUEGOS` dentro de `scripts/juego.gd` y arrancarlo desde `mesa.gd`.

### Sumar un personaje

Exportar el `.glb` desde Blender con el esqueleto estándar (50 huesos: cada dedo con 3 falanges `indice_01.R`… que se doblan sobre su eje X), las shape keys
(`jaw_open`, `smile`, `blink_L`, ...) y la animación `sentado_idle`, copiarlo a `personajes/`
y agregarlo en `scripts/catalogo.gd`.

## Pendiente / ideas

- Escenario del bodegón modelado (hoy es con formas básicas).
- Que los que entran tarde puedan mirar como espectadores.
