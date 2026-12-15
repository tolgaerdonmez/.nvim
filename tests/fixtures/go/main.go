package main

import (
	"fmt"

	"example.com/store/store"
)

func greet(s store.Store) string {
	value, err := s.Lookup("greeting")
	if err != nil {
		return "no greeting"
	}
	return value
}

func main() {
	fmt.Println(greet(store.OpenDefault()))
	fmt.Println(greet(store.FileStore{Dir: "."}))
}
