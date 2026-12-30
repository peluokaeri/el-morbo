// Package formato define lo que se publica: una lista de la versión actual (ultima.json)
// y paquetes con trozos de archivo. Cada versión nueva sube solo los trozos que no estaban
// en las anteriores, y el launcher baja solo los que no tiene.
package formato

import (
	"bytes"
	"compress/flate"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"path"
	"path/filepath"
	"strings"
)

const (
	// Version del formato. Un launcher viejo que encuentre uno más nuevo avisa y no toca nada.
	Version = 1
	// Reservada es la carpeta de trabajo del launcher adentro de la del juego.
	Reservada = ".launcher"

	TrozoMin = 32 << 10
	TrozoMax = 512 << 10
	mascara  = uint64(1<<17-1) << (64 - 17) // 128 KB en promedio
)

var (
	ErrFormato = errors.New("formato más nuevo que este launcher")
	ErrDañado  = errors.New("datos dañados")
)

// Trozo es un pedazo de archivo guardado en un paquete.
type Trozo struct {
	Hash    string `json:"h"`
	Tam     int    `json:"n"`
	Paquete int    `json:"p"`
	Desde   int64  `json:"o"`
	Largo   int    `json:"l"`
}

type Archivo struct {
	Nombre string  `json:"nombre"`
	Tam    int64   `json:"tam"`
	Hash   string  `json:"hash"`
	Trozos []Trozo `json:"trozos"`
}

type Launcher struct {
	Version int     `json:"version"`
	Archivo Archivo `json:"archivo"`
}

type Manifiesto struct {
	Version  string    `json:"version"`
	Fecha    string    `json:"fecha"`
	Exe      string    `json:"exe"`
	Archivos []Archivo `json:"archivos"`
	Paquetes []string  `json:"paquetes"`
	Launcher *Launcher `json:"launcher,omitempty"`
}

// Igual dice si dos versiones tienen exactamente los mismos archivos.
func (m *Manifiesto) Igual(o *Manifiesto) bool {
	if o == nil || m.Version != o.Version || m.Exe != o.Exe || len(m.Archivos) != len(o.Archivos) {
		return false
	}
	h := map[string]string{}
	for _, a := range o.Archivos {
		h[a.Nombre] = a.Hash
	}
	for _, a := range m.Archivos {
		if h[a.Nombre] != a.Hash {
			return false
		}
	}
	return true
}

func nombreSeguro(n string) bool {
	if n == "" || strings.ContainsAny(n, "\\:*?\"<>|\x00") || path.Clean(n) != n || !filepath.IsLocal(filepath.FromSlash(n)) {
		return false
	}
	return !strings.EqualFold(strings.SplitN(n, "/", 2)[0], Reservada)
}

func (m *Manifiesto) validarArchivo(a Archivo) error {
	if !nombreSeguro(a.Nombre) {
		return fmt.Errorf("%w: nombre %q", ErrDañado, a.Nombre)
	}
	var total int64
	for _, t := range a.Trozos {
		if t.Tam <= 0 || t.Tam > TrozoMax || t.Largo <= 0 || t.Largo > TrozoMax+1024 || t.Desde < 0 || t.Paquete < 0 || t.Paquete >= len(m.Paquetes) {
			return fmt.Errorf("%w: trozo de %s", ErrDañado, a.Nombre)
		}
		total += int64(t.Tam)
	}
	if total != a.Tam {
		return fmt.Errorf("%w: tamaño de %s", ErrDañado, a.Nombre)
	}
	return nil
}

// Validar rechaza listas que escriban fuera de la carpeta del juego o que no cierren.
func (m *Manifiesto) Validar() error {
	vistos := map[string]bool{}
	for _, a := range m.Archivos {
		if err := m.validarArchivo(a); err != nil {
			return err
		}
		k := strings.ToLower(a.Nombre)
		if vistos[k] {
			return fmt.Errorf("%w: repetido %s", ErrDañado, a.Nombre)
		}
		vistos[k] = true
	}
	if !vistos[strings.ToLower(m.Exe)] {
		return fmt.Errorf("%w: falta el programa", ErrDañado)
	}
	for _, p := range m.Paquetes {
		if !nombreSeguro(p) {
			return fmt.Errorf("%w: paquete %q", ErrDañado, p)
		}
	}
	if m.Launcher != nil {
		return m.validarArchivo(m.Launcher.Archivo)
	}
	return nil
}

// --- ultima.json ---------------------------------------------------------------------

type sobre struct {
	Formato int `json:"formato"`
	Manifiesto
}

func Escribir(m *Manifiesto) ([]byte, error) {
	if err := m.Validar(); err != nil {
		return nil, err
	}
	return json.Marshal(sobre{Version, *m})
}

func Leer(d []byte) (*Manifiesto, error) {
	var s sobre
	if err := json.Unmarshal(d, &s); err != nil || s.Formato < 1 {
		return nil, fmt.Errorf("%w: ultima.json", ErrDañado)
	}
	if s.Formato > Version {
		return nil, ErrFormato
	}
	return &s.Manifiesto, s.Manifiesto.Validar()
}

// --- Trozos ----------------------------------------------------------------------------

var tabla = func() (t [256]uint64) {
	x := uint64(88172645463325252)
	for i := range t {
		x ^= x << 13
		x ^= x >> 7
		x ^= x << 17
		t[i] = x * 0x9E3779B97F4A7C15
	}
	return
}()

// Partir corta según el contenido: si se agrega algo al medio de un archivo, los trozos de
// antes y de después quedan iguales.
func Partir(d []byte) [][]byte {
	var out [][]byte
	for len(d) > 0 {
		n := min(len(d), TrozoMax)
		i := min(n, TrozoMin)
		var h uint64
		for i < n {
			h = h<<1 + tabla[d[i]]
			i++
			if h&mascara == 0 {
				break
			}
		}
		out = append(out, d[:i])
		d = d[i:]
	}
	return out
}

func Hash(d []byte) string {
	s := sha256.Sum256(d)
	return hex.EncodeToString(s[:])
}

func Empacar(d []byte) []byte {
	var b bytes.Buffer
	b.WriteByte(1)
	w, _ := flate.NewWriter(&b, flate.BestCompression)
	w.Write(d)
	w.Close()
	out := b.Bytes()
	if len(out) > len(d) {
		out = append([]byte{0}, d...)
	}
	return out
}

// Desempacar devuelve el contenido ya verificado contra el hash de la lista.
func Desempacar(d []byte, t Trozo) ([]byte, error) {
	if len(d) == 0 {
		return nil, ErrDañado
	}
	metodo, d := d[0], d[1:]
	if metodo == 1 {
		var err error
		d, err = io.ReadAll(io.LimitReader(flate.NewReader(bytes.NewReader(d)), int64(t.Tam)+1))
		if err != nil {
			return nil, ErrDañado
		}
	}
	if len(d) != t.Tam || Hash(d) != t.Hash {
		return nil, ErrDañado
	}
	return d, nil
}
