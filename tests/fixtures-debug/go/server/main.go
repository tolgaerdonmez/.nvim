package main

import "time"

func main() {
	counter := 0
	for {
		counter++
		time.Sleep(200 * time.Millisecond)
	}
}
