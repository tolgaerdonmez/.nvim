// Package store keeps values by key.
package store

import "errors"

// ErrNotFound is returned when a key has no value.
var ErrNotFound = errors.New("key not found")

// Store is anything that can look up a value.
type Store interface {
	Lookup(key string) (string, error)
}

// OpenDefault returns the store used when nothing is configured.
func OpenDefault() Store {
	return NewMemoryStore(map[string]string{"greeting": "hello"})
}
