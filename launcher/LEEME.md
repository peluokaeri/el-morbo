# Launcher de "La cuenta, por favor"

Programa de Windows (Go + Ebitengine) que instala, actualiza y abre el juego. Baja todo de las
versiones de https://github.com/peluokaeri/la-cuenta-por-favor (dirección en `servidor.txt`).

- `formato/`: qué se publica. El juego se corta en trozos según su contenido; cada versión sube solo los que no estaban en las anteriores. **No borrar versiones viejas de GitHub: las nuevas usan sus trozos.**
- `instalar/`: baja, verifica y reemplaza. Lo nuevo se arma en `<carpeta>/.launcher/nuevo` y recién se pone cuando está entero; aguanta cortes en cualquier momento. Nunca toca archivos que no puso el launcher.
- `ui/`: la ventana. `cmd/launcher/`: pantallas y decisiones.
- `cmd/servidor/`: imita a GitHub en esta máquina para probar. `cmd/fotos/`: captura de cada pantalla.

## Publicar una versión (solo cuando pelu lo pide)

1. `launcher/herramientas/publicar.sh <rama o commit>` (con `--probar` hace todo menos subir). Tarda unos 5 minutos; necesita las credenciales de Epic en `/mnt/project-files/epic/`.
2. pelu aprieta **Run workflow** en https://github.com/peluokaeri/la-cuenta-por-favor/actions/workflows/publicar.yml
3. `launcher/herramientas/comprobar.sh 0.1.NN`

Para cambiar solo el launcher, sin tocar el juego: `publicar.sh --solo-launcher` y los mismos pasos 2 y 3.

Si cambia algo del launcher, subir el número de `VERSION`: el launcher 1 se cambia solo por el nuevo;
del 2 en adelante aparece "Hay un launcher nuevo", que lleva a la página. No se copia ni se reemplaza
a sí mismo a propósito: es lo que hacen muchos virus y Defender marcó al 1 (2026-12-30).

El ícono: el archivo .exe lleva el suyo adentro y solo cambia bajándolo de nuevo. El del acceso directo
y el de la ventana salen de `icono-<huella>.ico`, que `publicar.sh` hace con el `icon.ico` de esa versión del
juego: para cambiarlos alcanza con publicar el juego (desde el launcher 4).

Desinstalar borra solo los archivos que puso el launcher y el acceso directo. No se borra a sí mismo:
le avisa al jugador que ya puede tirar el .exe.

## Probar

`go test ./...`. En Windows (o con Wine) `GOOS=windows go test -c ./instalar` suma la prueba con el juego abierto.
Para usar el launcher contra `cmd/servidor`: `herramientas/compilar.sh salida.exe http://127.0.0.1:8377/`.
