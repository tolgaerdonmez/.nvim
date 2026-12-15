use crate::memory::MemoryStore;

/// Anything that can look up a value.
pub trait Store {
    fn lookup(&self, key: &str) -> Option<String>;
}

/// The store used when nothing is configured.
pub fn open_default() -> Box<dyn Store> {
    Box::new(MemoryStore::new(&[("greeting", "hello")]))
}
