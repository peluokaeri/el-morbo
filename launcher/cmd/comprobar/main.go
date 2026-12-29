// Programa comprobar instala lo publicado en una carpeta temporal, igual que el launcher de un
// amigo, y lo compara con lo que se exportó.
package main

import (
	"bytes"
	"context"
	"log"
	"os"
	"path/filepath"

	"lacuenta/launcher/formato"
	"lacuenta/launcher/instalar"
)

func main() {
	log.SetFlags(0)
	servidor, version, juego := os.Args[1], os.Args[2], os.Args[3]
	in := &instalar.Instalador{Base: servidor + "download/"}
	d, err := in.Bajar(context.Background(), servidor+"latest/download/ultima.json")
	if err != nil {
		log.Fatal(err)
	}
	m, err := formato.Leer(d)
	if err != nil {
		log.Fatal(err)
	}
	if m.Version != version {
		log.Fatalf("figura como última la %s, no la %s", m.Version, version)
	}
	dir, err := os.MkdirTemp("", "comprobar")
	if err != nil {
		log.Fatal(err)
	}
	defer os.RemoveAll(dir)
	if err := in.Instalar(context.Background(), m, dir, nil, false); err != nil {
		os.RemoveAll(dir)
		log.Fatal(err)
	}
	for _, a := range m.Archivos {
		x, _ := os.ReadFile(filepath.Join(dir, a.Nombre))
		y, err := os.ReadFile(filepath.Join(juego, a.Nombre))
		if err != nil || !bytes.Equal(x, y) {
			os.RemoveAll(dir)
			log.Fatalf("%s no es igual al exportado", a.Nombre)
		}
	}
	log.Printf("bien: se baja, se instala y los %d archivos son idénticos a los exportados", len(m.Archivos))
}
