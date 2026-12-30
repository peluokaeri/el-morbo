package main

import (
	"bytes"
	"encoding/binary"
	"errors"
	"image"
	"image/png"
	"log"
	"os"
	"path/filepath"
	"strings"

	"github.com/hajimehoshi/ebiten/v2"

	"lacuenta/launcher/instalar"
)

// El ícono del .exe no se puede cambiar sin bajarlo de nuevo. Por eso cada versión del juego trae el
// suyo (icono-<huella>.ico, lo agrega publicar.sh) y de ahí lo toman la ventana y el acceso directo.
// El nombre cambia con el dibujo para que Windows no siga mostrando el que tenía guardado.

// iconoDelJuego devuelve el que trajo el juego instalado en dir, o "" si no trajo ninguno.
func iconoDelJuego(dir string) string {
	if dir == "" {
		return ""
	}
	v := instalar.Instalada(dir)
	if v == nil {
		return ""
	}
	for _, f := range v.Archivos {
		if strings.HasPrefix(f.Nombre, "icono-") && strings.HasSuffix(f.Nombre, ".ico") {
			p := filepath.Join(dir, f.Nombre)
			if _, err := os.Stat(p); err == nil {
				return p
			}
		}
	}
	return ""
}

// leerIco devuelve el dibujo más grande de un .ico cuyos tamaños están guardados en PNG.
func leerIco(d []byte) (image.Image, error) {
	malo := errors.New("ícono inválido")
	if len(d) < 6 || binary.LittleEndian.Uint16(d[2:]) != 1 {
		return nil, malo
	}
	var mejor image.Image
	for i := range int(binary.LittleEndian.Uint16(d[4:])) {
		e := 6 + 16*i
		if len(d) < e+16 {
			return nil, malo
		}
		largo, desde := uint64(binary.LittleEndian.Uint32(d[e+8:])), uint64(binary.LittleEndian.Uint32(d[e+12:]))
		if desde+largo > uint64(len(d)) {
			return nil, malo
		}
		if m, err := png.Decode(bytes.NewReader(d[desde : desde+largo])); err == nil && (mejor == nil || m.Bounds().Dx() > mejor.Bounds().Dx()) {
			mejor = m
		}
	}
	if mejor == nil {
		return nil, malo
	}
	return mejor, nil
}

// ponerIcono actualiza la ventana y, si hay un acceso directo en el escritorio, también ese. El
// acceso directo se escribe solo cuando cambió el ícono o el lugar de este programa.
func (a *app) ponerIcono() {
	ico := iconoDelJuego(a.cfg.Carpeta)
	if ico != "" {
		d, err := os.ReadFile(ico)
		if err == nil {
			var m image.Image
			if m, err = leerIco(d); err == nil {
				ebiten.SetWindowIcon([]image.Image{m})
			}
		}
		if err != nil {
			log.Println("ícono:", err)
		}
	}
	if a.cfg.Carpeta == "" || a.cfg.Atajo == yo()+"|"+ico || !existeAtajo() {
		return
	}
	if err := a.atajar(); err != nil {
		log.Println("acceso directo:", err)
	}
}

// atajar crea el acceso directo del escritorio, o lo pone al día.
func (a *app) atajar() error {
	ico := iconoDelJuego(a.cfg.Carpeta)
	if err := crearAtajo(yo(), ico); err != nil {
		return err
	}
	a.cfg.Atajo = yo() + "|" + ico
	a.guardar()
	return nil
}
