// Package empaquetar arma los archivos que se suben al servidor para una versión.
package empaquetar

import (
	"bufio"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"sort"
	"time"

	"lacuenta/launcher/formato"
)

type Pedido struct {
	Juego    string // carpeta con el juego exportado; vacía = el mismo juego de Previo, solo cambia el launcher
	Version  string // "0.1.41"
	Etiqueta string // versión de GitHub donde se sube, si no es "v" + Version
	Exe      string
	Launcher string // .exe del launcher, opcional
	VLaunch  int
	Previo   *formato.Manifiesto // lo publicado antes: esos trozos no se suben de nuevo
	Salida   string              // se crea <Salida>/v<version>/
}

type Resultado struct {
	Dir               string
	Manifiesto        *formato.Manifiesto
	Nuevos, Repetidos int
	Subida            int64
}

func Armar(p Pedido) (*Resultado, error) {
	etiqueta := p.Etiqueta
	if etiqueta == "" {
		etiqueta = "v" + p.Version
	}
	dir := filepath.Join(p.Salida, etiqueta)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return nil, err
	}
	m := &formato.Manifiesto{Version: p.Version, Exe: p.Exe, Fecha: time.Now().UTC().Format(time.RFC3339)}
	hay := map[string]formato.Trozo{}
	propio := etiqueta + "/datos.bin"
	if p.Previo != nil {
		m.Paquetes = append(m.Paquetes, p.Previo.Paquetes...)
		as := p.Previo.Archivos
		if p.Previo.Launcher != nil {
			as = append(as[:len(as):len(as)], p.Previo.Launcher.Archivo)
		}
		for _, a := range as {
			for _, t := range a.Trozos {
				hay[t.Hash] = t
			}
		}
	}
	for _, q := range m.Paquetes {
		if q == propio {
			return nil, fmt.Errorf("%s ya está publicada: subí el número", etiqueta)
		}
	}
	m.Paquetes = append(m.Paquetes, propio)
	f, err := os.Create(filepath.Join(dir, "datos.bin"))
	if err != nil {
		return nil, err
	}
	defer f.Close()
	w := bufio.NewWriterSize(f, 1<<20)
	r := &Resultado{Dir: dir, Manifiesto: m}

	agregar := func(ruta, nombre string) (formato.Archivo, error) {
		d, err := os.ReadFile(ruta)
		if err != nil {
			return formato.Archivo{}, err
		}
		a := formato.Archivo{Nombre: nombre, Tam: int64(len(d)), Hash: formato.Hash(d)}
		for _, c := range formato.Partir(d) {
			h := formato.Hash(c)
			t, ok := hay[h]
			if !ok {
				e := formato.Empacar(c)
				t = formato.Trozo{Hash: h, Tam: len(c), Paquete: len(m.Paquetes) - 1, Desde: r.Subida, Largo: len(e)}
				if _, err := w.Write(e); err != nil {
					return a, err
				}
				r.Subida += int64(len(e))
				r.Nuevos++
				hay[h] = t
			} else {
				r.Repetidos++
			}
			a.Trozos = append(a.Trozos, t)
		}
		return a, nil
	}

	var nombres []string
	if p.Juego == "" {
		m.Archivos = p.Previo.Archivos
	} else if err = filepath.WalkDir(p.Juego, func(q string, d fs.DirEntry, err error) error {
		if err == nil && d.Type().IsRegular() {
			n, _ := filepath.Rel(p.Juego, q)
			nombres = append(nombres, filepath.ToSlash(n))
		}
		return err
	}); err != nil {
		return nil, err
	}
	sort.Strings(nombres)
	for _, n := range nombres {
		a, err := agregar(filepath.Join(p.Juego, filepath.FromSlash(n)), n)
		if err != nil {
			return nil, err
		}
		m.Archivos = append(m.Archivos, a)
	}
	if p.Launcher != "" {
		a, err := agregar(p.Launcher, "Launcher.exe")
		if err != nil {
			return nil, err
		}
		m.Launcher = &formato.Launcher{Version: p.VLaunch, Archivo: a}
	}
	if err := w.Flush(); err != nil {
		return nil, err
	}
	if r.Subida == 0 { // GitHub no acepta archivos vacíos
		if _, err := f.Write([]byte{0}); err != nil {
			return nil, err
		}
	}
	d, err := formato.Escribir(m)
	if err != nil {
		return nil, err
	}
	return r, os.WriteFile(filepath.Join(dir, "ultima.json"), d, 0o644)
}
