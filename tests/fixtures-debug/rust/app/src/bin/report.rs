use app::orders::sample;

fn main() {
    let order = sample();
    println!("{} x {}", order.quantity, order.item);
}
