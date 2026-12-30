package instalar_test

import (
	"context"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"time"

	"lacuenta/launcher/empaquetar"
	"lacuenta/launcher/instalar"
)

// Con el juego corriendo baja igual, espera a que lo cierren y recién ahí reemplaza.
func TestJuegoAbierto(t *testing.T) {
	if os.Getenv("SOY_EL_JUEGO") != "" {
		time.Sleep(time.Minute)
		return
	}
	m := nuevo(t)
	yo, _ := os.ReadFile(os.Args[0])
	guardar(t, m.j1, map[string][]byte{"Juego.exe": yo})
	r, err := empaquetar.Armar(empaquetar.Pedido{Juego: m.j1, Version: "0.0.9", Exe: "Juego.exe", Salida: m.servidor})
	if err != nil {
		t.Fatal(err)
	}
	dir := t.TempDir()
	m.instalar(r.Manifiesto, dir, false)
	c := exec.Command(filepath.Join(dir, "Juego.exe"), "-test.run", "TestJuegoAbierto")
	c.Env = append(os.Environ(), "SOY_EL_JUEGO=1")
	if err := c.Start(); err != nil {
		t.Fatal(err)
	}
	time.Sleep(500 * time.Millisecond)
	if _, err := instalar.Desinstalar(dir); !errors.Is(err, instalar.ErrAbierto) {
		t.Fatal("desinstaló con el juego abierto:", err)
	}
	m.igual(dir, m.j1, r.Manifiesto)
	espero := false
	in := m.in()
	in.Avisar = func(a instalar.Avance) {
		if a.Fase == instalar.Esperando && !espero {
			espero = true
			if v := instalar.Instalada(dir); v.Version != "0.0.9" {
				t.Error("reemplazó con el juego abierto")
			}
			c.Process.Kill()
			c.Wait()
		}
	}
	if err := in.Instalar(context.Background(), m.v2, dir, nil, false); err != nil {
		t.Fatal(err)
	}
	if !espero {
		t.Fatal("no se dio cuenta de que estaba abierto")
	}
	m.igual(dir, m.j2, m.v2)
}
