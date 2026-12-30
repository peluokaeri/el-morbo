// Programa publicar arma en una carpeta lo que hay que subir para una versión del juego.
// Lo usa herramientas/publicar.sh.
package main

import (
	"flag"
	"fmt"
	"log"
	"os"
	"strconv"
	"strings"

	"lacuenta/launcher/empaquetar"
	"lacuenta/launcher/formato"
)

func main() {
	log.SetFlags(0)
	var p empaquetar.Pedido
	flag.StringVar(&p.Juego, "juego", "", "carpeta con el juego exportado")
	flag.StringVar(&p.Version, "version", "", "por ejemplo 0.1.41")
	flag.StringVar(&p.Exe, "exe", "LaCuentaPorFavor.exe", "programa que abre el botón Jugar")
	solo := flag.String("solo-launcher", "", "versión de GitHub donde subirlo: deja el juego publicado y cambia el launcher")
	flag.StringVar(&p.Launcher, "launcher", "", "launcher compilado")
	vl := flag.String("version-launcher", "", "número entero")
	previo := flag.String("previo", "", "ultima.json de la versión publicada antes")
	flag.StringVar(&p.Salida, "salida", "", "dónde armar todo")
	flag.Parse()
	if (*solo == "") != (p.Juego != "" && p.Version != "") || *solo != "" && (*previo == "" || p.Launcher == "") || p.Salida == "" {
		flag.Usage()
		os.Exit(2)
	}
	if p.Launcher != "" {
		n, err := strconv.Atoi(strings.TrimSpace(*vl))
		if err != nil {
			log.Fatal("version-launcher: ", err)
		}
		p.VLaunch = n
	}
	if *previo != "" {
		d, err := os.ReadFile(*previo)
		if err != nil {
			log.Fatal(err)
		}
		if p.Previo, err = formato.Leer(d); err != nil {
			log.Fatal(err)
		}
		if l := p.Previo.Launcher; l != nil && p.Launcher != "" && l.Version > p.VLaunch {
			log.Fatalf("ya hay publicado un launcher más nuevo (%d): subí launcher/VERSION", l.Version)
		}
	}
	if *solo != "" {
		if p.Previo.Launcher != nil && p.Previo.Launcher.Version == p.VLaunch {
			log.Fatal("ese launcher ya está publicado: subí launcher/VERSION")
		}
		p.Version, p.Exe, p.Etiqueta = p.Previo.Version, p.Previo.Exe, *solo
	}
	r, err := empaquetar.Armar(p)
	if err != nil {
		log.Fatal(err)
	}
	if l := p.Launcher; l != "" && p.Previo != nil && p.Previo.Launcher != nil &&
		p.Previo.Launcher.Version == p.VLaunch && p.Previo.Launcher.Archivo.Hash != r.Manifiesto.Launcher.Archivo.Hash {
		log.Fatal("el launcher cambió pero launcher/VERSION es el mismo: subilo, si no nadie lo recibe")
	}
	fmt.Printf("%s: %d archivos, se suben %.1f MB (%d trozos nuevos, %d repetidos)\n", r.Dir, len(r.Manifiesto.Archivos), float64(r.Subida)/(1<<20), r.Nuevos, r.Repetidos)
}
