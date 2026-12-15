package main

import "testing"

func TestSmall(t *testing.T) {
	if double(1) != 2 {
		t.Fatal("wrong")
	}
}

func TestLarge(t *testing.T) {
	t.Run("one hundred", func(t *testing.T) {
		value := 100
		if double(value) != 200 {
			t.Fatal("wrong")
		}
	})
}
