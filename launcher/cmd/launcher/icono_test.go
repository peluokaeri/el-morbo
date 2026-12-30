package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"testing"

	"lacuenta/launcher/formato"
)

func TestIcono(t *testing.T) {
	d, err := os.ReadFile("../../../icon.ico")
	if err != nil {
		t.Fatal(err)
	}
	m, err := leerIco(d)
	if err != nil || m.Bounds().Dx() != 256 {
		t.Fatal(err, m)
	}
	for _, n := range []int{0, 5, 20, 100, len(d) - 1} {
		if _, err := leerIco(d[:n]); err == nil {
			t.Error("aceptó un ícono cortado en", n)
		}
	}
}

func TestIconoDelJuego(t *testing.T) {
	dir := t.TempDir()
	if iconoDelJuego("") != "" || iconoDelJuego(dir) != "" {
		t.Fatal("inventó un ícono")
	}
	h := formato.Hash([]byte("x"))
	m := formato.Manifiesto{Version: "0.1.48", Exe: "a.exe", Paquetes: []string{"v0.1.48"}}
	for _, n := range []string{"a.exe", "icono-12345678.ico"} {
		m.Archivos = append(m.Archivos, formato.Archivo{Nombre: n, Tam: 1, Hash: h, Trozos: []formato.Trozo{{Hash: h, Tam: 1, Largo: 1}}})
	}
	d, _ := json.Marshal(m)
	os.MkdirAll(filepath.Join(dir, ".launcher"), 0o755)
	os.WriteFile(filepath.Join(dir, ".launcher", "instalado.json"), d, 0o644)
	if iconoDelJuego(dir) != "" {
		t.Fatal("dio un ícono que no está en el disco")
	}
	p := filepath.Join(dir, "icono-12345678.ico")
	os.WriteFile(p, []byte("x"), 0o644)
	if g := iconoDelJuego(dir); g != p {
		t.Fatalf("%q", g)
	}
}
