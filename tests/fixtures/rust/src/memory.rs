use std::collections::HashMap;

use crate::store::Store;

/// Keeps everything in a map.
pub struct MemoryStore {
    values: HashMap<String, String>,
}

impl MemoryStore {
    pub fn new(values: &[(&str, &str)]) -> Self {
        let values = values.iter().map(|(key, value)| (key.to_string(), value.to_string()));
        MemoryStore { values: values.collect() }
    }
}

impl Store for MemoryStore {
    fn lookup(&self, key: &str) -> Option<String> {
        self.values.get(key).cloned()
    }
}
