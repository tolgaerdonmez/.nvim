use std::path::PathBuf;

use crate::store::Store;

/// Reads every value from its own file.
pub struct FileStore {
    pub dir: PathBuf,
}

impl Store for FileStore {
    fn lookup(&self, key: &str) -> Option<String> {
        std::fs::read_to_string(self.dir.join(key)).ok()
    }
}
