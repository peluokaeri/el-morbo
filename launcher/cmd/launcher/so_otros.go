//go:build !windows

package main

import (
	"log"
	"os"
)

// Solo para desarrollar: el launcher se publica para Windows.

func unico(bool) bool            { return true }
func avisar(s string)            { log.Println(s) }
func abrir(dir string)           { log.Println("abrir", dir) }
func pedirCarpeta(string) string { return os.Getenv("LAUNCHER_CARPETA") }
func existeAtajo() bool          { return false }
func borrarAtajo() error         { return nil }
func crearAtajo(d, i string) error {
	log.Println("atajo a", d, i)
	return nil
}
