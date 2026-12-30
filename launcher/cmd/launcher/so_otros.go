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
func crearAtajo(d string) error  { log.Println("atajo a", d); return nil }
