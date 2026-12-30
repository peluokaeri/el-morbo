// Programa fotos guarda una imagen de cada pantalla del launcher, para revisar el diseño.
package main

import (
	"image/png"
	"os"
	"path/filepath"

	"github.com/hajimehoshi/ebiten/v2"

	"lacuenta/launcher/ui"
)

var nada = func() {}

func e(s ...string) (l []ui.Enlace) {
	for _, x := range s {
		l = append(l, ui.Enlace{Texto: x, Hacer: nada})
	}
	return
}

var casos = []struct {
	n string
	v ui.Vista
}{
	{"1-instalar", ui.Vista{Titulo: "¿Dónde guardo el juego?", Texto: "Baja 331 MB y ocupa 420 MB en el disco.", Carpeta: `C:\Users\Santiago\Juegos\La cuenta, por favor`,
		Casilla: &ui.Casilla{Texto: "Dejar un acceso directo en el escritorio", Marcada: true}, Boton: "Instalar", Accion: nada, Enlaces: e("Elegir otra carpeta"), Numero: "alfa 0.1.41"}},
	{"2-bajando", ui.Vista{Titulo: "Bajando el juego", Barra: true, Progreso: 0.38, Izq: "126 de 331 MB", Der: "8,4 MB por segundo, falta medio minuto", Numero: "alfa 0.1.41", Enlaces: e("Pausar")}},
	{"3-listo", ui.Vista{Titulo: "La mesa está servida", Texto: "Tenés la última versión.", Boton: "Jugar", Accion: nada, Numero: "alfa 0.1.41", Enlaces: e("Hay un launcher nuevo", "Cambiar de carpeta", "Abrir la carpeta", "Reparar", "Acceso directo", "Desinstalar")}},
	{"4-actualizar", ui.Vista{Titulo: "Salió una versión nueva", Texto: "Tenés la alfa 0.1.37 y ya está la 0.1.41. Son 45 MB. Para sentarse a la misma mesa, todos tienen que tener la misma.", Boton: "Actualizar", Accion: nada, Numero: "alfa 0.1.41", Enlaces: e("Jugar con la que tengo", "Hay un launcher nuevo", "Cambiar de carpeta", "Abrir la carpeta", "Desinstalar")}},
	{"6-desinstalar", ui.Vista{Titulo: "¿Desinstalar el juego?", Alerta: true, Texto: "Borro el juego y el acceso directo del escritorio. Si en la carpeta hay otras cosas, no las toco.", Carpeta: `C:\Users\Santiago\Juegos\La cuenta, por favor`,
		Boton: "Desinstalar", Accion: nada, Enlaces: e("Mejor no")}},
	{"7-desinstalado", ui.Vista{Titulo: "Listo, desinstalado", Texto: "Ya no está el juego. Dejé la carpeta porque tiene otros archivos. Este programa también lo podés borrar.", Boton: "Cerrar", Accion: nada, Enlaces: e("Instalar de nuevo")}},
	{"5-error", ui.Vista{Titulo: "No hay lugar en el disco", Texto: "Faltan 212 MB en C:. Liberá lugar o elegí una carpeta en otro disco. Lo que ya se bajó queda guardado.", Alerta: true, Boton: "Seguir", Accion: nada, Detalle: "faltan 222298112 bytes en el disco", Enlaces: e("Elegir otra carpeta")}},
}

type foto struct {
	*ui.Ventana
	i, espera int
	img       *ebiten.Image
	dir       string
}

func (f *foto) Update() error {
	if f.i >= len(casos) {
		return ebiten.Termination
	}
	return nil
}

func (f *foto) Draw(d *ebiten.Image) {
	if f.i >= len(casos) {
		return
	}
	f.Ventana.Draw(d)
	if f.espera++; f.espera%3 == 0 {
		w, err := os.Create(filepath.Join(f.dir, casos[f.i].n+".png"))
		if err != nil {
			panic(err)
		}
		png.Encode(w, d)
		w.Close()
		f.i++
	}
}

func main() {
	f := &foto{dir: os.Args[1]}
	f.Ventana = ui.Nueva(func() ui.Vista { return casos[min(f.i, len(casos)-1)].v }, nil)
	ebiten.SetWindowSize(ui.Ancho, ui.Alto)
	if err := ebiten.RunGame(f); err != nil {
		panic(err)
	}
}
