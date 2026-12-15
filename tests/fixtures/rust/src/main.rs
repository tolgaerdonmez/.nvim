mod file;
mod memory;
mod store;

use file::FileStore;
use store::{open_default, Store};

fn greet(store: &dyn Store) -> String {
    match store.lookup("greeting") {
        Some(value) => value,
        None => String::from("no greeting"),
    }
}

fn main() {
    println!("{}", greet(open_default().as_ref()));
    println!("{}", greet(&FileStore { dir: ".".into() }));
}
