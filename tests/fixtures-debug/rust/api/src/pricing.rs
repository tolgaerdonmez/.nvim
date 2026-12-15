pub fn total(quantity: u32) -> u32 {
    let price = std::env::var("PRICE").ok().and_then(|price| price.parse().ok());
    quantity * price.unwrap_or(10)
}
