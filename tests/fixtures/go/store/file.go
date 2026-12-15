package store

import (
	"os"
	"path/filepath"
)

// FileStore reads every value from its own file.
type FileStore struct {
	Dir string
}

// Lookup implements Store.
func (f FileStore) Lookup(key string) (string, error) {
	data, err := os.ReadFile(filepath.Join(f.Dir, key))
	if err != nil {
		return "", ErrNotFound
	}
	return string(data), nil
}
