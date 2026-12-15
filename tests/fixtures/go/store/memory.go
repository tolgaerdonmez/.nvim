package store

// MemoryStore keeps everything in a map.
type MemoryStore struct {
	values map[string]string
}

// NewMemoryStore wraps an existing map.
func NewMemoryStore(values map[string]string) *MemoryStore {
	return &MemoryStore{values: values}
}

// Lookup implements Store.
func (m *MemoryStore) Lookup(key string) (string, error) {
	value, ok := m.values[key]
	if !ok {
		return "", ErrNotFound
	}
	return value, nil
}
