# La cuenta, por favor

(Antes se llamaba El Morbo. El repositorio y las carpetas siguen con el nombre viejo.)

Party game de minijuegos en un bodegón argentino. Godot 4.8, multijugador host + amigos (sin servidores propios: salas con código por Epic Online Services, o por IP).

## Abrirlo

1. Bajá **Godot 4.8 (versión estándar, no la .NET)** de https://godotengine.org/download
2. Abrí Godot → **Importar** → elegí el `project.godot` de esta carpeta.
3. **F5** para jugar.

## Probar solo en tu PC (antes de llamar a los pibes)

En el editor: **Depurar → Personalizar instancias de ejecución…** → activá *Habilitar múltiples instancias* y poné 3.
Al apretar F5 se abren 3 ventanas: en una abrís **Avanzado: jugar por IP** y tocás **Crear partida por IP**, en las otras ponés la IP `127.0.0.1` y **Unirse**.
(Con Epic no se puede probar en una sola PC: las 3 ventanas serían el mismo jugador anónimo.)

## Jugar con amigos por internet: sala con código (Epic Online Services)

1. El host toca **Crear sala**. Arriba a la izquierda del lobby aparece el código, tipo **MESA-4821** (click para copiarlo).
2. Los demás lo escriben (alcanza con los 4 números) y tocan **Entrar**.

No hace falta Tailscale ni abrir puertos: se conectan P2P y, si el router no deja, por los relays de Epic.
El login es anónimo (Device ID): nadie necesita cuenta de Epic.
Todos tienen que tener la misma versión del juego. Si alguien entra con una vieja, le sale "Hay una versión nueva" con un botón para bajarla
(el link se configura en **Proyecto → Configuración del proyecto → morbo/descarga_url**, y viaja con la sala del host).

La voz va **dentro del juego**: hablás por tu micrófono y se escucha desde la cabeza de tu personaje (con sonido 3D). Usen **auriculares** para que no se acople. **M** mutea. En **Opciones** (menú principal o ESC) ajustás los volúmenes (general, voces, efectos) y podés activar **push to talk** (por defecto la **V**, se puede cambiar). Si estás muteado o no apretás la tecla, la boca de tu personaje no se mueve.

### Configurar Epic (una sola vez, lo hace el dueño del juego)

1. Entrá a https://dev.epicgames.com/portal con tu cuenta de Epic, creá tu **organización** y aceptá los términos.
2. **Crear producto** → nombre "El Morbo".
3. En el producto: **Product Settings**. Ahí están el **Product ID**, y en *Sandboxes / Deployments* el **Sandbox ID** y el **Deployment ID** (usá el deployment del sandbox Live o uno de Dev).
4. Pestaña **Clients** → **Add new client policy**: nombre "Morbo P2P", tipo **Peer2Peer**. Guardar.
5. **Add new client**: nombre "Morbo juego", policy "Morbo P2P". Te da **Client ID** y **Client Secret**.
6. Copiá `eos_credenciales.ejemplo.cfg` como `eos_credenciales.cfg` (al lado de `project.godot`) y completá los 5 datos.

`eos_credenciales.cfg` **no va al repo** (está en `.gitignore`). Al exportar se mete dentro del `.exe`, así que tus amigos no necesitan nada.
Sin ese archivo el juego anda igual, pero solo por IP.

### Exportar el .exe para Windows

1. La primera vez: **Editor → Administrar plantillas de exportación → Descargar e instalar**.
2. **Proyecto → Exportar…** → ya está el preset **Windows** → **Exportar proyecto** (sacale el tilde a *Exportar con depuración*).
   Ya viene apuntando a la carpeta `exportar/` del proyecto (existe siempre): dejá la ruta como está y dale Guardar.
   Si preferís otra carpeta, elegila con el botón **Examinar** (la carpeta tiene que existir).
3. Quedan `LaCuentaPorFavor.exe` + `EOSSDK-Win64-Shipping.dll`, `libeosg...dll` y `xaudio2_9redist.dll`. Pasá **toda la carpeta** en un zip.
4. Para una versión nueva: subí `Red.VERSION` y `config/version`, exportá de nuevo y reemplazá el zip en el link de descarga.

### Por IP (Tailscale o misma red), como antes

En **Jugar → Avanzado: jugar por IP**. Todos instalan Tailscale (https://tailscale.com/download), el host toca **Crear partida por IP**
y pasa su IP (empieza con `100.`), los demás la ponen y tocan **Unirse**. Puerto **7777 UDP**; la primera vez Windows pregunta por el firewall: **Permitir**.

## Lobby

Al entrar quedan todos parados en fila en el bodegón, y van apareciendo a medida que se suman.
Con las flechitas abajo de tu personaje lo cambiás (es el **único** lugar donde se elige personaje). Arriba el host elige el minijuego (y hasta qué número),
y con **EMPEZAR** se sientan todos a la mesa. Desde la pausa (ESC) el host puede volver al lobby.

## Personajes

Se eligen solo en el lobby. En el menú principal, **Personajes** los muestra todos: **El Tano**, **Don Mono HDP**, **Beto**, **Trapstar**, **babycacapoop**, **Drowned**, **Gustavo Chupete**, **Marselo** y **Lil Jirafa**.
Los modelos están en `personajes/` y se configuran en `scripts/catalogo.gd` (tamaño, altura en la silla y dónde va el papelito).
Las manos quedan quietas sobre la mesa, a los costados del anotador. En primera persona no se dibujan tu cabeza ni tu cuello
y la cámara va un poquito adelante, así te ves el cuerpo y las manos sin cosas raras; los demás te ven entero.

## Minijuego 1: El número en la frente

- Cada uno tiene un papelito pegado en la frente con un número. Ves el de los demás **solo si te están mirando** (el papelito sigue la cabeza), y el tuyo nunca. Así que: "¡mirame que no te veo el número!".
- **Turnos de 1 minuto** (como en ¿Quién soy?): en tu turno hacés una pregunta para acercarte a tu número ("¿es más de 50?") y los demás contestan. Para pasar el turno apretás el **botón rojo** de la mesa (mirándolo, **E**). Si se acaba el minuto, pasa solo.
- **2 intentos** cada uno. Para adivinar mirás tu **anotador** sobre la mesa (abajo, adelante tuyo): aparece **[E] Adivinar**. Con **E** tu personaje agarra la hoja del anotador (que desaparece de la mesa) y la sostiene en pinza de una esquina, así todos ven que vas a jugarte. Escribís el número, **Enter** confirma y **Esc** la suelta sin gastar intento.
- Si le pegás, ganaste: seguís en la mesa mirando y hablando. Si errás los dos, se te hincha la cabeza y explota, el cuerpo cae sobre la mesa y la sangre queda en el lugar hasta la próxima ronda (a los de al lado los salpica un rato, y la cámara también, apenas un segundo).
- Muerto pasás a **espectador** con 4 cámaras (click o 1 2 3 4 para cambiar, abajo a la izquierda dice cuál es). La **Cámara 4** es un director, como en una serie: muestra al que habla, al del turno, o la mesa entera si hablan varios, y corta a la cabeza que se está inflando. Los muertos escuchan a todos y siguen hablando entre ellos, pero los vivos no los escuchan.
- **Mano a mano**: si quedan dos y uno adivina, el otro tiene **1 minuto** para preguntar y jugarse, con los intentos que le queden (si no intentó nunca, conserva los 2). Si no adivina a tiempo, explota.
- Si queda uno solo sin adivinar y los demás están todos muertos, tiene una **última chance** de un solo intento (también con 1 minuto).
- Cuando ya nadie puede adivinar, aparece el cartel con los ganadores (o "Perdieron todos") y vuelven al lobby.
- Puntos: el primero en adivinar se lleva N (cantidad de jugadores), el segundo N-1… Los que quedan afuera, 0.
- El host elige el número máximo en el lobby, y con **R** arranca una ronda nueva en la mesa.

En la mesa no hay interfaz: solo los controles chiquitos arriba a la izquierda.

Controles:
- **Mouse**: mirar alrededor (tu cabeza gira igual para los demás). Click vuelve a capturar el mouse.
- **Clic derecho** (mantener): zoom, para ver de lejos.
- **E** (mirando tu anotador): agarrar la hoja para adivinar. **Enter** confirma, **Esc** la suelta.
- **ESC**: pausa (seguir, que me escuchen, opciones, salir).
- **V** (si activaste push to talk): mantener para hablar.
- **TAB** (mantener): ver la tabla de puntos.
- **B** (mantener): susurrarle al de al lado (el que estás mirando). Solo te escucha él.
- **M**: mutear/desmutear el micrófono. La boca de cada personaje se mueve con su voz, y la voz suena desde su cabeza (si mirás a la izquierda, el que tenés a la derecha se escucha a la derecha).
- **R** (host, entre rondas): nueva ronda (del último minijuego que jugaron).
- **T** (mantener): ruleta de gestos. Mové el mouse hacia el gesto y soltá T: corazón, fuck you, ñaca ñaca,
  joya, saludar, "¿qué querés?", señalar y rock. Las manos siguen a tu cabeza, así que apuntan a donde mirás.
- **F11** o **Alt+Enter**: pantalla completa.

## Minijuego 2: ¿Quién soy?

- Cada uno tiene en la frente un famoso (o alguien del Discord) que ven todos menos vos. La lista está en `datos/famosos.txt`: se pueden sumar más renglones.
- **Con turnos**, en el sentido del reloj, arrancando alguien al azar. En tu turno tenés **1 minuto** para hacer UNA pregunta de sí o no; los demás contestan hablando. Para pasar, mirá el **botón rojo** que está en la mesa a tu izquierda y apretá **E** (tu mano lo aprieta y al segundo pasa el turno), o **Enter**. El botón va pasando de jugador en jugador y muestra el tiempo que queda. E hace lo que estés mirando: botón o anotador.
- O en vez de preguntar adivinás: mirás tu anotador, **E**, escribís el nombre y **Enter** (no importan tildes ni mayúsculas, y acepta apodos como "Messi" o "el Indio"). Adivinar usa tu turno.
- **2 intentos**. Si le pegás te quedás en la mesa contestando; si errás los dos, te explota la cabeza.
- Mano a mano y última chance, igual que en el del número.

## Minijuego 3: El impostor

- Sin papeles ni anotador en la mesa. Al empezar, a cada uno le sale en el medio de su pantalla lo que le tocó: el mismo famoso para todos, menos para el impostor, que ve **SOS EL IMPOSTOR**. 15 segundos para leerlo; después se vuelve a ver con **Q**. Nadie ve lo de los demás.
- Arranca alguien al azar (cada ronda uno distinto) y en el sentido del reloj cada uno tiene **1 minuto** para decir UNA palabra que tenga que ver con el famoso. Se pasa con el **botón rojo + E** (o Enter). Es **una sola vuelta** de palabras. El impostor chamuya.
- Después, **1:30 de debate** hablando, y **1:00 de votación** (se puede seguir hablando): mirás al que sospechás y apretás **E**; tu personaje lo señala. Para cambiar el voto, E sobre otro. Arriba de cada uno se ve cuántos votos tiene, y arriba de tu elegido "TU VOTO". Si votaron todos, termina antes. Al más votado le explota la cabeza. Empate o sin votos: no se va nadie.
- Si era el impostor, ganan los inocentes. Si no, otra vuelta de palabras, debate y votación. Si quedan solo el impostor y uno más, gana el impostor.
- Mínimo 3 jugadores. 1 impostor.

## Para jugar en stream (alfa 0.1.11)

- La IP no aparece nunca en pantalla. Por IP, el host la copia con un botón en el lobby y se la pasa por privado; el campo para escribirla sale tapado.
- El código de sala sale tapado (MESA-••••): click lo copia, el ojito lo muestra 3 segundos. También se copia desde la pausa. El campo para escribirlo sale tapado.
- Con Epic todo pasa por los servidores de Epic (relay forzado, `HP2P.set_relay_control(ForceRelays)` en `red.gd`): nadie ve la IP de otro jugador.
- No hay lista de teclas en pantalla: están en la pausa (ESC). Cada tecla aparece cuando sirve ("E: tomar", "[E] Pasar turno"...). Arriba a la derecha solo queda el estado del micrófono cuando importa.

## Alfa 0.1.12

- Si alguien se cae, la ronda sigue sin él y la mesa avisa. Si vuelve a entrar con el mismo nombre, recupera su silla, su personaje y sus puntos. Si entra alguien con una ronda en curso, espera en el menú y se sienta apenas termina (antes lo rebotaba).
- Opciones > Pantalla > Calidad gráfica: Baja (sin niebla ni sombreado de rincones, 3D al 75 % con FSR), Media, Alta (como antes).
- Lobby, abajo a la izquierda: prueba de micrófono (barra que se pone verde cuando te escuchan, tu volumen, y "Escucharme" para oírte como te oyen los demás, con auriculares). "Volumen de los demás" (o Opciones, arriba) abre las opciones con el volumen de cada jugador: se guarda por nombre y vale también en la mesa. El que está hablando se marca en verde.
- Ícono nuevo (el Tano sobre el mantel) en el .exe y la ventana, y el menú tiene de fondo el bodegón en vivo con personajes sentados.

## Alfa 0.1.13

- Antes de cada minijuego sale un cartel con cómo se juega (8 s la primera vez en la noche, 3,5 s si se repite). El host espera ese tiempo para arrancar (`Juego.INTRO_*`, reglas en `Juego.MINIJUEGOS[...]["reglas"]`).
- Luz: el mantel ya no se quema tanto (lámpara más suave, mantel más apagado) y hay apliques en las paredes para que el fondo no quede negro.
- Bodegón: toneles, banderines celestes y blancos, potus, radio sobre el mostrador, cartel fileteado y camiseta enmarcada en la pared de adelante.
- Sonido: murmullo del bodegón de fondo y un tango que sale de la radio. Los dos los generé por código (`datos/audio/generar_audio.py`), así que no tienen derechos de nadie. Volumen de cada uno en Opciones > Sonido.

## Alfa 0.1.14

- Modelos nuevos de los 10 personajes (manos más chicas y del color de cada uno, dientes, caras).
- Primera persona: ya no se ve el agujero del cuello al mirar para abajo. Se achica la cabeza en vez del cuello, el cuerpo propio no dibuja caras traseras y lo que queda a menos de 31 cm de los ojos se desvanece (menos las manos).
- Revólver más grande (escala 1.9). Agarre según las fotos de pelu: tres dedos envuelven la culata, el pulgar arriba y el índice estirado al costado, que se dobla sobre el gatillo al disparar.
- Vaso con los dedos un poco separados (foto de la lata). Señalar con el pulgar recogido abajo, y rock con el pulgar afuera (fotos de pelu).

## Alfa 0.1.41

- Jonathan Quilates y Beto rehechos desde cero, al nivel de Camila-chan (cara, boca, ropa, cadenas, manos). Mismos nombres de archivo: trapstar.glb y beto.glb.
- El papel de la frente quedó apoyado en la cara nueva de los dos (antes flotaba adelante), y a Jonathan le asoma por arriba de los anteojos.
- La silla de Beto va 10 cm más atrás (`silla_atras` en catalogo.gd): el respaldo atravesaba el moño y la pollera.
- Caritas nuevas de los dos en la interfaz.
- El aviso de "hay una versión nueva" manda al launcher (`morbo/descarga_url`).

## Alfa 0.1.40

- Se sacó el evento del gol (y el cartel de pecho frío).
- La torta se sopla solo con el micrófono. No le toca a quien no tiene micrófono o está muteado; si nadie tiene, no sale.
- Se quema la parrilla: ahora el humo es uno solo para toda la mesa, les tapa la vista a todos y se va con lo que soplan entre todos. Mover el mouse también saca, pero mucho menos.
- La silla coja: barrita de equilibrio abajo con A y D (se marca la tecla que corrige), arranque suave y más tiempo para reaccionar. La cámara y los brazos siguen al cuerpo. Al caerte, la vista queda del mismo lado al que te caíste y sin tu cuerpo pegado a la cámara. Se levanta de a poco, con un bamboleo. Los demás ahora sí te ven caer (antes solo el host).
- Lavar los platos, rehecho: la pila sucia está sobre la mesa. Al que le toca se le pone la cámara desde arriba y friega con la esponja moviendo el mouse: sale la mugre, queda espuma, los restos se empujan afuera y el plato limpio brilla y se va al costado. Los demás lo ven fregar. Si te llega el turno antes de terminar, lo perdés (igual que antes).
- Gustavo: los gestos ya no salen de costado (tiene los hombros más anchos y el brazo iba para afuera).
- Tortazo nuevo desde los ojos del que lo recibe (hilo de la interfaz).
- Camila-chan: el papel de la frente va más adelante, el flequillo ya no tapa el número. La heladera del bar ahora dice FRIGO-RITA.

## Alfa 0.1.39

- Personaje nuevo: Camila-chan, la coneja emo (octavo personaje). Ojos a la misma altura que el resto, cuello apoyado en la mesa al morir, mochila contra el respaldo. Rinde igual que los demás.
- Interfaz: el panel de eventos de la sala con el estilo del juego, caritas nuevas de todos los personajes (con Tito y Camila-chan) y el aviso de La cuenta más corto.

## Alfa 0.1.38

- Se sacó la opción de apagar el ñaca ñaca.
- Sala: el host prende y apaga cada evento (botón "Eventos", con marcar todos y desmarcar todos). Con todos apagados no sale ninguno. Se guarda para la próxima.
- Solo en el editor (como los bots): F10 en la mesa abre un panel para largar cualquier evento y elegir a quién le toca, también a vos. F9 y F8 ahora también son solo del editor.
- Gustavo: la altura de la silla de cada personaje se pisaba desde la 0.1.35 (todos quedaban más bajos y Gustavo el que más). Ahora todos tienen los ojos a la misma altura.
- Nombres nuevos: Don Mario, Cacho Glamour y Jonathan Quilates.
- Cacho Glamour: dientes adentro de la boca y cigarrillo nuevo que sigue a la boca.
- Muerto: el cuello cortado queda apoyado sobre la mesa y entero en los 7 personajes, y el cuerpo ya no tiembla.
- La cuenta: mantené G y mirá a quién se la querés pasar (cualquiera en juego, no solo los de al lado). Mientras tenés G, solo vos ves su nombre y la cuenta se asoma hacia él; al soltar se la pasás; clic derecho o Escape cancela. La explicación sale en el medio al empezar y después se va. La cuenta es más chica y va adelante del anotador, sin pisar manos ni lápiz. El castigo sigue igual: pierde el turno.
- Tirones: la primera explosión ya no traba (se prepara mientras está el cartel de reglas) y al volver al menú el bar del fondo ya no se arma de nuevo.

## Alfa 0.1.37
- La rata vendedora ya no atraviesa la mesa: salta desde afuera del mantel, sube primero y después entra; al irse sale al borde y recién ahí cae al piso. Camina apenas arriba de la tela.

## Alfa 0.1.36
- El vendedor ahora es una rata de tamaño real: entra por la puerta, rodea la mesa por el piso, se sube de un salto entre dos sillas y se para sobre la mesa frente al que le quiere vender, con la valija abierta. Al negarle 3 veces con la cabeza, se va ofendida por el mismo camino. Todos la ven igual.
- Interfaz (hilo de la interfaz): crema que chorrea en el tortazo, humo con forma en la parrilla, cartel de "Pecho frío" dibujado y la opción del ñaca ñaca con el estilo de la sala.

## Alfa 0.1.35
- Eventos nuevos en el sorteo: **Modorra** (se te cierran los ojos; mové el mouse o te dormís sobre la mesa roncando 8 s; los demás te ven los párpados bajar y abrirse cuando te sacudís, y a Jonathan y Cacho se les resbalan los anteojos), **La silla coja** (equilibrio con A y D; si te caés mirás desde el piso 10 s) y **Feliz cumpleaños** (soplá las 5 velitas con el micrófono o con Espacio en 12 s, o tortazo en la cara).
- Sorpresas nuevas: **Gol** (la radio canta un gol; el que no festeja en 5 s con un gesto o hablando lleva "Pecho frío" 30 s), **Se quema la parrilla** (sale humo de la cocina y te tapa la vista; mové el mouse o soplá) y **El vendedor** (suena la puerta, entra la rata y te pone las medias en la cara hasta que niegues con la cabeza 3 veces).
- Opción de sala para el host: apagar el gesto ñaca ñaca para todos (no aparece en la rueda ni se puede hacer).
- Se sacaron de ¿Quién soy? e Impostor los nombres de los amigos del Discord.

## Alfa 0.1.34
- Eventos nuevos en el sorteo: **La cuenta, por favor** (la carpetita anda por la mesa; G se la pasa al vecino que mirás; el que la tiene al final pierde su próximo turno, en la ruleta ese turno no usa objetos; salen los que ya ganaron; una vez por minijuego como mucho), **A lavar los platos** (te tapan la vista y se te escucha bajito; Espacio para sacarlos; si te llega el turno con platos, lo perdés) y **El último paga** (todos hacen el gesto que aparece; el último o el que no lo hace escucha apagado 30 s).
- Los eventos tienen distinta probabilidad (peso en EVENTOS). La cuenta y los platos no salen en el Impostor.
- El mesero premia a todos los que adivinan en el número y en ¿Quién soy?.
- El preso que ya ganó queda mudo 30 s y se suelta.
- Personajes mejorados sin pelos ni plumas.
- Interfaz: naipes, gesto grande, párpados y platos (hilo de la interfaz).

## Alfa 0.1.33

- Personajes: quedan El Tano, Don Mono, Beto, Baby Cacapoop, Trapstar, Gustavo y Tito (nuevo, el oso). Drowned, Marselo y Lil Jirafa salen del juego (los modelos quedan en la carpeta). Se pueden repetir personajes.
- Modelos nuevos: la ropa (cuellos, corbata, capucha) sigue al cuerpo; al morir, cuello cortado con su ancho real en vez del punto y el óvalo rojo, y los brazos quedan apoyados sobre la mesa.
- El mozo le lleva el premio solo al que gana el minijuego (en número y ¿quién soy?, el primero que acierta).
- Si errás, los demás no ven lo que escribiste; vos ves "No era".
- Policía: 6 segundos de voz (medida con la voz que de verdad sale), el preso queda mudo hasta perder su próximo turno y con esposas puestas. Medidor de voz en lugar de números.
- Sin la noche completa ni el evento del apagón.
- Pantalla de carga al abrir: el bar se arma de a poco detrás, sin tildarse.
- Gestos: la muñeca ya no se retuerce al mirar muy de costado.

## Alfa 0.1.32

- Interfaz nueva en todo el juego: menú, opciones, lobby, turnos, reglas, papel del impostor, sorteo de eventos, gestos, puntos y pausa con el volumen de cada jugador.
- Chat en papelitos, vidas de la ruleta en fósforos, etiquetas nuevas en los ítems.

## Alfa 0.1.31

- Ruleta: "Mano larga" ahora te pone la cámara sobre los ítems del otro; elegís con A/D o ←/→ y E, y el ítem se guarda (no se usa al instante).
- Ruleta: ítems y balas con los modelos 3D nuevos; arriba ves tus propias vidas; si quedan solo balas de fogueo, se recarga.
- Chat de texto con la Y (para los que no tienen micrófono). Enter manda, Esc cancela.
- Impostor: en el debate, Enter = "votar ya"; con la mayoría pasa a votar. La votación termina sola cuando alguien ya tiene más de la mitad.
- Eventos más seguidos y sin límite por partida; se sacó el teléfono descompuesto; la cámara se mueve libre mientras sale el evento.
- Policía: si el preso gana el minijuego, pierde el premio y los puntos de ese minijuego.
- Sonidos grabados de verdad (CC0) para la lluvia y el disparo de fogueo.

## Alfa 0.1.30

Correcciones de la primera partida con amigos:
- Ruleta: a veces el juego disparaba solo por alguien y su cámara y su personaje temblaban. Era que el número de jugador que le tocó a esa persona caía en la zona reservada para los bots de prueba, y el host jugaba por ella. Los bots ahora usan números que nadie de verdad puede tener.
- Impostor: el cartel "SOS EL IMPOSTOR" (y el de tu famoso) ya no desaparece enseguida.
- Gestos: mirando muy al costado o muy arriba/abajo, los brazos ya no se van para cualquier lado (el gesto sigue a la cabeza hasta cierto ángulo).
- Bartender: ya no te trae otra cerveza sola. Solo trae cuando ganás el minijuego que se está jugando.
- El juego se llama **La cuenta, por favor**. El código de sala ahora es MESA-1234. Las opciones guardadas se mantienen.
- Ruleta: se sacaron los números de abajo de tus ítems (se eligen mirándolos + E, o con su tecla de la lista de abajo a la izquierda). Las balas de fogueo son todas grises.
- Personajes: bocas corregidas (el labio de abajo ya no se despega al girar la cabeza), dorso de las manos sin pozo, corbata de Baby Cacapoop de una pieza.

## Alfa 0.1.29

- Cuando le explota la cabeza a alguien, el cuello ya no queda estirado como un embudo con la textura corrida: lo que quedaba de la cabeza se mete adentro del cuello y el muñón de sangre tapa el corte.
- En Lil Jirafa el muñón ahora queda arriba de su cuello largo (antes quedaba escondido adentro).

## Alfa 0.1.28

- Cuando te morís, las manos quedan flojas sobre el mantel, con la palma para abajo y los dedos apenas doblados (antes quedaban en garra y con las muñecas hundidas en la mesa).
- El cartel de "tenías el número…" o "eras…" le aparece solo al que perdió; los demás ya lo sabían.
- La hoja que agarrás para adivinar parece una hoja de cuaderno de verdad: renglones, margen, el borde arrancado con los agujeritos del espiral y un poco curvada, iluminada por el bar. Las teclas ([Enter] confirmar, [Esc] soltar) van afuera, arriba de la hoja, y solo las ve el que la tiene.

## Alfa 0.1.27

- El bar más vivo, sin sumar gente (`scripts/bar_vivo.gd`). Luz más fría afuera de la mesa y cálida arriba del mantel, piso con baldosas flojas y agua cerca de la puerta, tele y heladera dadas vuelta (antes miraban a la pared), azulejos atrás de las botellas, cartel fileteado, fotos viejas de los personajes, billetes, almanaque y guirnalda de lamparitas.
- La vidriera da a la calle: neón, visillo, puerta con vidrio y un colectivo que pasa cada 25 a 55 segundos y barre el bar con los faros. Llueve dos de cada tres noches, lo sortea el host y es igual para todos. Cuando cae la policía, las luces se ven en el mismo vidrio.
- Rincón nuevo donde estaba la segunda mesa: metegol, cajones de cerveza y el pasaplatos con la cocina prendida. En el lobby el metegol se esconde porque ahí se paran los jugadores.
- La mesa tiene manchas, servilletas, un truco a medio jugar, porotos y corchos (nada donde van las manos; en la ruleta se esconde con la comida).
- El bar acompaña la partida: se apaga alrededor cuando alguien se infla o en el tiro de la ruleta, se pone rojo y se hamaca la lámpara cuando explota una cabeza, y titila la guirnalda cuando alguien gana. Se maneja con `call_group("bodegon", "set_animo", "tension" | "muerte" | "gana" | "normal", segundos)`.
- Sonidos nuevos en el volumen "Ambiente": gotas de lluvia, colectivo, cocina y la tribuna de la tele (`datos/audio/generar_bar.py`).
- Las piezas quietas del bar se juntan al arrancar (`Geo.juntar`) para que la placa dibuje casi lo mismo que antes. En calidad baja no hay humo ni vapor, y la sombra de la calle va solo en alta.

## Alfa 0.1.26

- Bots para probar solo (solo corriendo desde el editor de Godot; en el juego exportado no existen). En el lobby, el host tiene "+ Bot" y "− Bot": cada bot se sienta en una silla libre con un personaje al azar, mira al que tiene el turno y juega lo básico (pasa turno o adivina en el del número y en ¿Quién soy?, dice su palabra y vota en el Impostor, dispara en la ruleta). No hablan ni usan ítems.
- Bartender: el delantal ya no se va para adelante en las piernas (modelo corregido).

## Alfa 0.1.25

- Ñaca ñaca en primera persona: antes veías el dorso de la mano izquierda y el agujerito quedaba escondido atrás, con el índice y el pulgar como doblados para adentro. Ahora, solo en tu vista, esa mano va inclinada hacia la otra y se ve el aro con el índice entrando. Los demás lo siguen viendo igual que antes.

## Alfa 0.1.24

- Saqué el zumbido "de ventilador" del fondo: el ambiente del bodegón era ruido filtrado más un zumbido de heladera y de calle. Ahora el ambiente es solo algún ruido suave de cubiertos y vasos; la música de la radio no cambia.

## Alfa 0.1.23

- Ñaca ñaca más natural y un poco más rápido (2 idas y vueltas por segundo): el vaivén va directo a la muñeca (entra rápido y sale más lento) y la mano del agujerito acompaña un poquito. El corrector solo mantiene el índice apuntando al centro del aro.

## Alfa 0.1.22

- **Noche completa** (nuevo botón en el lobby, lo elige el host): el número, ¿Quién soy? y el Impostor (si son 3 o más) en orden al azar, y la **ruleta rusa cierra la noche**. Cada juego reparte sus puntos de siempre y se suman en un puntaje de la noche. Entre juego y juego aparece la tabla "Así va la noche" unos segundos y el próximo arranca solo. Si el host vuelve al lobby desde la pausa, la noche se corta.
- **Foto grupal** al final de la noche: todos vuelven a la mesa (los que explotaron también), miran a una cámara alta en la esquina del salón y sonríen, el ganador con corona 👑 y papelitos. Cuenta 3, 2, 1, flash, y la foto queda en pantalla como polaroid con la fecha y el ganador. Se guarda en cada PC en **Imágenes/La cuenta, por favor**. Durante la cuenta se pueden hacer gestos con la T.

## Alfa 0.1.21

- **Bartender más vivo**: si lo mirás y le hablás (o le hacés un gesto), te da bola a su manera, sin traerte nunca nada: asiente "ya va" y sigue limpiando el mismo vaso, niega con la cabeza, te mira con cara de "¿eh?" o se da vuelta y se hace el boludo. Como tiene máscara, contesta con un "mm-hm" por la nariz. Al fuck you o al ñaca ñaca se ofende y te da la espalda; a la joya o al saludo te asiente; con el rock cabecea. A la misma persona le contesta como mucho cada 12 segundos. Cada PC lo calcula sola con lo que ya sabe (adónde mira cada uno y si mueve la boca), no viaja nada nuevo por la red.

## Alfa 0.1.20

- **Cayó la policía** (evento sorpresa, sin jackpot): primero se escucha la sirena que se acerca, frena en la puerta y entran luces azul y roja por la vidriera. Durante 30 segundos, el que hable más de 12 segundos en total va **en cana** (cartel arriba de la cabeza) y **pierde su próximo turno**. En la ruleta dispara igual pero ese turno no puede usar objetos. En el Impostor no cae nunca. Arriba a la derecha ves cuánto hablaste.
- **Temblor** (evento sorpresa, una vez por noche): 5 segundos de sacudón, la lámpara se hamaca, se caen botellas de los estantes y se tuercen los cuadros, el reloj y el pizarrón. Todo queda así hasta volver al lobby.
- **Susurro**: mantené **B** y tu voz le llega solo al vecino de asiento para el lado que estás mirando (su personaje te escucha bajito y tu boca apenas se mueve). Los demás no te escuchan, pero ven un 🤫 arriba de tu cabeza. Susurrar no cuenta para la policía.
- Para probar en el host: **Shift+F9** larga la policía y **Ctrl+F9** el temblor.

## Alfa 0.1.19

- El número en la frente ahora tiene **turnos** con el botón rojo, igual que ¿Quién soy?. Siguen los 2 intentos, el mano a mano y la última chance.
- Espectador: cartel **Cámara 1 a 4**. La 4 es un director (`scripts/director.gd`) que va cortando al que habla, al del turno o a la explosión, con planos que cambian cada 3 a 11 segundos.
- Impostor: el host prende o apaga **categorías de famosos** en el lobby (las secciones `# ---` de `datos/famosos.txt`). Queda guardado en su PC y siempre tiene que quedar al menos una.
- Ruleta: más suspenso antes del gatillo. Bajan la música, el ambiente y las luces, suenan latidos cada vez más fuertes, y la espera entre el martillo y el tiro cambia cada vez (entre 0.7 y 2.2 segundos, la misma para todos).

## Alfa 0.1.18

- Gestos (T) con dos vistas: el que hace el gesto lo ve entero adelante de la cámara mirando al frente. Si hace falta, sus brazos se estiran, y eso solo lo ve él (`MiradaModifier.estira_brazos`). Los demás lo ven en una pose natural, a la altura del pecho, que no baja a la mesa aunque mires para abajo.
- Ñaca ñaca: el índice derecho apunta al centro del agujerito de la mano izquierda y entra y sale por el medio. Para eso se miden los dedos de cada personaje (`_medir_contacto` / `_ajustar_contacto`).
- Se sacó el Corazón de la rueda: con estos modelos los pulgares no llegan a bajar para cerrar la punta.
- Mientras hacés un gesto, tu cuerpo propio se desvanece solo muy cerca de la cámara, para que se vean las manos y los guantes.

## Alfa 0.1.17

- Las cejas de Don Mono, Drowned, Marselo y Lil Jirafa estaban al revés en los modelos: cuando se enojaban parecían tristes. Ya están corregidas en los .glb. El código usaba bien `angry`, `sad` y `frown`, así que no hubo que cambiarlo.

## Alfa 0.1.16

- Los 10 personajes (y el bartender) tienen texturas nuevas: una de color y un normal map por modelo, embebidas en el .glb. Los huesos, las caras y las medidas no cambian.
- Cada modelo tarda unos 0,4 s en cargar, así que el menú los empieza a cargar en segundo plano (`Catalogo.precargar` / `Catalogo.modelo`). Así no se traba cuando alguien entra a la sala.
- La primera vez que abras el proyecto, Godot reimporta los modelos (tarda uno o dos minutos).

## Alfa 0.1.15

- Caras con vida (las manos siguen quietas): a veces parpadean dos veces seguidas, y la cabeza tiene un vaivén mínimo encima de la mirada del jugador. Ante un tiro o una explosión, cierran los ojos de golpe, la cabeza salta para atrás, abren los ojos grandes y después ponen cara de asco o se ríen. Antes del gatillo achinan los ojos, y si era de fogueo se alivian (`personaje.reaccionar`).
- Opciones > Pantalla > Sangre: Mucha, Poca o Nada (en vez de sangre sale polvo). Es solo para tu PC, pensado para el stream.

## Minijuego 4: Ruleta rusa

- De 2 a 8 jugadores, **3 vidas** cada uno: los corazones arriba de la cabeza los ven todos.
- Al cargar el revólver se ve en la mesa y en un cartel cuántas balas son **de verdad** (rojas) y cuántas **de fogueo** (grises). Entran mezcladas: hay que acordarse.
- En tu turno: mirás a alguien + **E** = le disparás. **F** = te disparás a vos. Si te tirás a vos y era de fogueo, seguís jugando; si no, pasa el turno. Si se te acaba el minuto, te disparás a vos.
- Tiro de verdad: si le quedan vidas, cae de jeta sobre la mesa con sangre, a los 3 segundos se cura y se levanta mareado. Con la última vida le explota la cabeza en el acto, con medio segundo de cámara lenta.
- Durante la ruleta la mesa queda limpia (sin la comida del medio).
- Con cada carga se reparten **2 ítems** a cada uno (máximo 6): son objetos 3D en fila delante de cada jugador. En tu turno mirás uno tuyo (se marca con un aro amarillo y un cartel) y apretás **E**, o usás **1 a 6**. Esposas y mano larga: E en el ítem y después E mirando a alguien (E en el ítem otra vez cancela). Cada ítem tiene su animación, que ven todos (la mano izquierda lo agarra; el reloj se frena mientras dura):
  - Anteojos del abuelo: te los ponés y la próxima bala sale del tambor; vos la ves roja (de verdad) o gris (fogueo), los demás la ven negra.
  - Sifón: le tirás soda al revólver, la próxima bala sale volando y cae en la mesa con su color (todos la ven).
  - Fernet: te lo tomás, +1 vida. Los vasos (fernet, cerveza, sifón) se agarran de costado: palma contra el vaso y dedos rodeándolo (`personaje._pose_agarre`).
  - Esposas: vuelan a las muñecas del que mirás (o del que sigue) y pierde su turno.
  - Facón: serruchás el caño, se cae la punta y el próximo tiro saca 2 vidas (el caño queda corto hasta ese tiro).
  - Llamada anónima: suena el teléfono, te llevás el tubo a la oreja y te dicen qué es una bala de más adelante.
  - Moneda trucha: la tirás al aire, cae en el revólver, gira el tambor y la próxima bala se da vuelta.
  - Mano larga: el guante va hasta un ítem del que mirás, te lo trae y lo usás en el momento.
  - Empanada dudosa: dos mordiscos; 50% +2 vidas (sonrisa), 50% perdés una (cara de asco).
- Gana el último vivo (y el bartender le lleva la cerveza). Números para ajustar arriba de todo en `minijuegos/ruleta.gd`.

## Volumen de cada uno

- En la pausa (**ESC**) → "Volumen de cada uno": una barra para tu micrófono y una por cada jugador de la sala. Se guarda (por nombre) para la próxima.
- Mientras a alguien se le infla la cabeza, su voz se escucha cada vez más aguda hasta que explota. En ¿Quién soy? sale un cartel para todos con quién era.

## Premio del ganador: cerveza y maníes

- Cuando alguien gana (adivina en ¿Quién soy? o en el del número, o gana en el impostor), el bartender prepara el trago, sale de atrás del mostrador, rodea la mesa y le deja **una cerveza y un platito de maníes**. Si ganan varios, los atiende en orden, volviendo a la barra cada vez. Todos lo ven igual.
- **Cerveza:** cuando la mirás se marca con un borde amarillo y aparece "E: tomar". **E** = un sorbo (3 por vaso). Al terminarla quedás en pedo unos segundos. Al ratito (1 minuto) el bartender te trae otra; si hay un ganador nuevo sin atender, va primero.
- **Maníes:** **clic izquierdo** tira uno hacia donde mirás. Si mirás a alguien, le pega: le rebota la cabeza y se le sacude un poco la cámara. Son infinitos, pero de a 10: después hay que esperar 15 segundos a que se recarguen. Abajo a la derecha ves cuántos te quedan, y cuando se terminan el platito queda vacío hasta que se recargan.
- Los números se cambian arriba de todo en `scripts/premios.gd`. Para probar, el host puede apretar **F8** en partida y se gana el premio.

## Eventos random (jackpot)

- Durante la partida, cada 3 a 5 minutos (como mucho 3 por partida, nunca durante una explosión ni una votación) sale un jackpot en el medio de la pantalla de todos: baja la palanca, giran los rodillos, caen tres iguales y aparece el nombre del evento.
  - **Alvin y las ardillas** (30 s): todos con voz de ardilla.
  - **Tres atados por día** (30 s): todos con voz grave de fumador.
  - **La luz se hizo pichí** (25 s): queda casi a oscuras y no se leen los papeles.
  - **Teléfono descompuesto** (30 s): la voz de cada uno sale de la boca de otro.
  - **Se le fue la mano con el tinto** (40 s): a uno al azar se le mueve la cámara, la voz le sube y le baja, y los demás lo ven balanceándose con los cachetes colorados y burbujitas.
- Tiempos y duraciones: constantes arriba de todo en `scripts/eventos.gd`. Para probar, el host puede apretar **F9** en partida y sale uno ya.

## El bartender

Crazy Music atiende la barra: lava vasos, sirve tragos, camina, mira a la mesa y cuando a alguien le explota la cabeza se caga de risa.
Es decorado: cada PC lo anima por su cuenta.

## Cómo está armado el código

| Archivo | Qué hace |
|---|---|
| `scripts/menu.gd` | Menú principal: Jugar, Personajes (galería), Modos de juego, Opciones, Salir |
| `scripts/red.gd` (autoload `Red`) | Conexión: salas con código (Epic, plugin EOSG en `addons/`) o por IP (ENet); lista de jugadores y asientos |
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
| `scripts/panel_opciones.gd` | Opciones: sonido, micrófono y pantalla (menú y pausa) |
| `scripts/ajustes.gd` (autoload `Ajustes`) | Pantalla completa, resolución, VSync y dispositivos de audio |
| `scripts/ruleta_gestos.gd` | Ruleta de gestos (T); los gestos están en `personaje.gd` (`GESTOS`) |
| `scripts/bartender.gd` | Crazy Music, el bartender |
| `scripts/famosos.gd`, `datos/famosos.txt` | Lista de famosos y comparación de nombres |
| `minijuegos/quien_soy.gd`, `minijuegos/impostor.gd` | Minijuegos 2 y 3 |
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

## Alfa 0.1.42

- La rata vendedora habla, con las frases que grabó pelu y voz de ardilla (`scripts/voz_rata.gd`, audios en `datos/audio/rata/`).
- Al llegar a la mesa pregona, después ofrece, contesta distinto a cada "no" y se va con una de las cinco ofensas. Todos escuchan la misma frase a la vez: al que le toca, en la oreja; al resto, más bajito. Mueve la boca con la voz.
- Hasta que no termina de contestar un "no", el siguiente no cuenta.
- Para cambiar o sumar frases: `datos/audio/rata/procesar.py` (saca silencios, limpia, afina y arma `frases.json`).

## Alfa 0.1.43

- El bartender trae el maní en una mano y la cerveza en la otra, sale de atrás del mostrador y da la vuelta por afuera de las sillas (`scripts/bartender.gd`, `entregar`).
- No se mete en la mesa: se para en el hueco entre dos sillas y le alcanza cada cosa al que ganó, que la agarra y la apoya. El modelo del vaso y del plato es el mismo en las dos manos (`scripts/premio_modelos.gd`).
- La cerveza y el maní quedan un poco más adentro de la mesa, y las banquetas de la barra se corrieron para dejarle paso.
- Si la partida termina mientras está llevando un premio, el final se estira hasta que lo entrega (`ESPERA_PREMIO_SEG`, 10 s como mucho).
- Lista de famosos nueva (`datos/famosos.txt`).

## Alfa 0.1.44

Voces que petardeaban. Eran tres cosas, y cada una se midió con dos jugadores, micrófono y red simulados:
- El micrófono se lee directo del driver (`AudioServer.get_input_frames`). `AudioStreamMicrophone` lee siempre 50 ms atrás, y si el micrófono va apenas más lento que los parlantes lo alcanza y mezcla audio viejo.
- Un micrófono fuerte ya no satura: `Micro._comprimir` baja el volumen de a poco, y hay un limitador en las voces y otro en la salida general. Si ya viene roto de Windows, el lobby avisa "Entra muy fuerte: bajalo en Windows."
- La voz que llega pasa por una cola con colchón (`scripts/voz_cola.gd`): arranca en 60 ms y crece hasta 240 ms si la conexión o la PC de ese jugador son lentas. Los paquetes van numerados, así se tapan los perdidos y se tiran los que llegan tarde.

## Alfa 0.1.45

- **Mirar y volver a entrar**: el que entra con la partida empezada mira y juega en la próxima. Al que se le corta se le guarda el lugar 3 minutos: entra con el mismo nombre y sigue como estaba. Los turnos lo saltean y, si sin él no se puede seguir, la partida se frena hasta 1 minuto. El id de un jugador no cambia aunque vuelva con otra conexión: en las RPC usar `Red.remitente()`, `Red.mi_id()` y `Red.par(id)`, nunca el número de red. Un minijuego o evento nuevo tiene que saber mandar su estado (`_estado_extra` / `_al_restaurar`, `estado` / `restaurar`).
- **El impostor**: el botón rojo anda en todas las vueltas.
- **Voz de los muertos**: escuchan a todos, y a ellos los escuchan solo los muertos y los que miran.
- **Lobby**: volumen de cada jugador en Opciones, y los nombres ya no quedan tapados ni encimados.
- **Gestos**: fuck you, rock, joya y ¿qué querés? rehechos (la muñeca quedaba al revés).
- **Cámara del tiro y caída**: la cámara sigue a la cabeza cuando te disparan o morís, y al caerte de la silla el cuerpo queda tirado de verdad.
- **Se quema la parrilla**: el humo ahora es de la escena, no un dibujo en la pantalla (`scripts/humo_mesa.gd`, `shaders/humo_mesa.gdshader`). Sale de la cocina, en 4 segundos tapa todo y cada uno despeja solo su zona soplando al micrófono (o sacudiendo el mouse, más lento). El humo de los demás vuelve: se termina cuando está limpio para todos, o a los 40 segundos.
- **A lavar los platos** ya no traba el juego al empezar: los modelos de los eventos se cargan en segundo plano desde el menú (`Catalogo.precargar_eventos`) y se preparan durante el cartel de reglas (`Eventos.precalentar`).
- **La rata vendedora** se escucha más fuerte y las voces bajan unos 6 dB mientras habla (canal "Rata" en `scripts/voz_rata.gd`).
- **La silla coja** es más difícil: ráfagas más fuertes y seguidas. Se ajusta con un solo número, `SILLA_DIFICULTAD` en `scripts/eventos_uno.gd`.
- **Eventos más seguidos**: el primero a los 20 a 40 segundos de cada minijuego y después entre 30 y 60 segundos desde que termina el anterior. No se repite uno hasta que salieron otros 5, rara vez van dos parecidos seguidos y no le toca siempre al mismo.

## Alfa 0.1.46

- Tito, El Tano y Cacho Glamour rehechos: las expresiones mueven la cara entera y se sientan con las rodillas dobladas. Fotos de cara nuevas.
- El papel de Tito va sobre la gorra (se le ven las cejas) y la silla del Tano está 6 cm más atrás (`silla_atras`).
- Al tomar cerveza el vaso llega a la boca de cada uno: `beber` en `catalogo.gd` lo corre según el hocico. Antes quedaba a la altura del cuello, y al Tano y a Don Mario se les metía en el pecho.

## Alfa 0.1.47

- Tito: cara nueva, con la boca cerrada en reposo (la risa queda para `smile`). Foto de cara nueva.
- Los ocho personajes: al parpadear, el párpado ya no se mete adentro del ojo. El arreglo está en `blink_L` y `blink_R` de los modelos.

## Alfa 0.1.48

- **Voz de ardilla y tres atados por día** ya no traban el juego: todas las voces pasan juntas por un solo efecto (canal "VocesTono", `Micro.set_tono_evento`). Antes había un efecto por jugador y Godot lo repetía por cada par de canales, así que con auriculares 7.1 el audio no daba abasto.
- Ícono nuevo, con el Tano rehecho.

## Alfa 0.1.49

### A quién le toca cada evento

- A nadie le toca un evento individual de nuevo hasta que les tocó a todos los que pueden, y si hay otro disponible no le cae el mismo evento dos veces seguidas a la misma persona (`Eventos.elegir`). Sigue de un minijuego al otro.

### Supresión de ruido del micrófono

- **Opciones → Micrófono → "Sacar el ruido de fondo"**. Viene apagada y se guarda. Cada uno la prende para su propio micrófono; no hace falta que los demás la tengan.
- Usa RNNoise (licencia BSD) en `addons/filtro-ruido/`. Filtra una sola vez, en la PC del que habla, antes de mandar la voz, y no toca el hilo de audio. Agrega unos 20 ms de demora.
- Con el filtro prendido, la boca y "¿está hablando?" usan la voz limpia. Los soplidos (velitas, parrilla) miran el micrófono sin filtrar, con `Micro.soplando()`: para el filtro un soplido es ruido. Cualquier evento nuevo que use ruido tiene que usar eso y no `Micro.nivel`.
- Si falta la biblioteca (o en Mac), el juego anda igual y la opción sale deshabilitada. Se recompila con `addons/filtro-ruido/fuente/compilar.sh`.

## Alfa 0.1.50

- **Modorra**: los demás ven cómo se le van cerrando los ojos al que se duerme (`_ojos_de` en `scripts/eventos_uno.gd`; `parpado` y `lentes` por personaje en `catalogo.gd`). A Jonathan y a Cacho se les resbalan los anteojos.
- **Objetos de la mesa** rehechos y más fáciles de reconocer (`modelos/mesa/`, se cargan con `Catalogo.objeto_mesa`).
- **Ruleta**: hasta 4 objetos en una sola fila. Al recargar, el que no tiene lugar elige si cambia uno suyo por el nuevo (E cambia, Q no, 15 segundos).
- **Bartender** rehecho (`personajes/crazy_music.glb`), mismo personaje y mismas animaciones.
- **Exterior**: el bar se llama "Lo del Tano" (neón), con la vereda de enfrente y un colectivo desenfocado que pasa por la calle (`datos/bar/`, `shaders/calle.gdshader`, `shaders/neon.gdshader`).
- **Premios sorpresa**: el que gana recibe siempre la cerveza y los maníes, y además una cosa al azar de siete: pucho con cenicero, coima al mozo, láser, habano con anteojos negros, fajo de billetes, cámara descartable, o silbato con tarjetas. Se usa con C (el silbato: Z silba, X amarilla, C roja). Todo en `scripts/sorpresas.gd`, con las perillas arriba de todo; cada personaje nuevo necesita `boca`, `gafas` y `camara` en `catalogo.gd`.
