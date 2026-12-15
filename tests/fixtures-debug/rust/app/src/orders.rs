pub struct Order {
    pub item: String,
    pub quantity: u32,
}

pub fn sample() -> Order {
    Order { item: String::from("lamp"), quantity: 3 }
}

#[cfg(test)]
mod tests {
    #[test]
    fn values() {
        let order = super::sample();
        let sizes = vec![7, 8, 9];
        let note = Some(String::from("fragile"));
        let missing: Option<u32> = None;
        let total = order.quantity + sizes[0];
        assert_eq!((order.item.len(), note.is_some(), missing, total), (4, true, None, 10));
    }

    #[test]
    #[should_panic]
    fn broken() {
        assert_eq!(super::sample().quantity, 4);
    }
}
