//go:build !windows

package instalar

import (
	"errors"
	"os"
	"syscall"
)

// Solo para desarrollar y probar: el launcher se publica para Windows.

func discoLleno(err error) bool  { return errors.Is(err, syscall.ENOSPC) }
func enUso(err error) bool       { return errors.Is(err, syscall.ETXTBSY) }
func soloLectura(err error) bool { return errors.Is(err, syscall.EROFS) }
func ocultar(string)             {}

func libres(dir string) (int64, error) {
	var s syscall.Statfs_t
	err := syscall.Statfs(dir, &s)
	return int64(s.Bavail) * int64(s.Bsize), err
}

func agarrado(ruta string) bool {
	f, err := os.OpenFile(ruta, os.O_RDWR, 0)
	if err == nil {
		f.Close()
	}
	return enUso(err)
}
