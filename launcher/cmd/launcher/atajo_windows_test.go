package main

import (
	"bytes"
	"os"
	"path/filepath"
	"testing"
	"unicode/utf16"
)

// Pisa el acceso directo del escritorio: pensado para Wine.
func TestAtajo(t *testing.T) {
	if os.Getenv("PROBAR_ATAJO") == "" {
		t.Skip("solo con PROBAR_ATAJO=1")
	}
	ancho := func(s string) (b []byte) {
		for _, c := range utf16.Encode([]rune(s)) {
			b = append(b, byte(c), byte(c>>8))
		}
		return
	}
	dir := t.TempDir()
	exe, ico := filepath.Join(dir, "Launcher.exe"), filepath.Join(dir, "icono-12345678.ico")
	os.WriteFile(exe, []byte("x"), 0o644)
	os.WriteFile(ico, []byte("x"), 0o644)
	p, _ := rutaAtajo()
	for _, i := range []string{"", ico, ""} {
		if err := crearAtajo(exe, i); err != nil || !existeAtajo() {
			t.Fatal(err)
		}
		d, _ := os.ReadFile(p)
		if got := bytes.Contains(d, ancho("icono-12345678.ico")); got != (i != "") {
			t.Fatalf("ícono %q: %v", i, got)
		}
	}
	for range 2 {
		if err := borrarAtajo(); err != nil || existeAtajo() {
			t.Fatal(err)
		}
	}
}
