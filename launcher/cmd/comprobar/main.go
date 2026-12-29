// Programa comprobar instala lo publicado en una carpeta temporal, igual que el launcher de un
// amigo. Cada archivo se verifica con el hash que se calculó al exportar.
package main

import (
	"context"
	"log"
	"os"

	"lacuenta/launcher/formato"
	"lacuenta/launcher/instalar"
)

func main() {
	log.SetFlags(0)
	servidor, version := os.Args[1], os.Args[2]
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
	log.Printf("bien: la alfa %s se baja, se instala y sus %d archivos coinciden con los exportados", m.Version, len(m.Archivos))
}
