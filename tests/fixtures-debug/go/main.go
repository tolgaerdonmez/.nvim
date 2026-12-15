package main

import "fmt"

func double(value int) int {
	result := value * 2
	return result
}

func main() {
	start := 21
	answer := double(start)
	fmt.Println("answer", answer)
}
