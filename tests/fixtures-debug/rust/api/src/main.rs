mod pricing;

use serde::{Deserialize, Serialize};
use tiny_http::{Request, Response, Server};

#[derive(Deserialize)]
struct Order {
    item: String,
    quantity: u32,
}

#[derive(Serialize)]
struct Receipt {
    item: String,
    total: u32,
    currency: String,
}

fn create_order(request: &mut Request) -> serde_json::Result<String> {
    let order: Order = serde_json::from_reader(request.as_reader())?;
    let amount = pricing::total(order.quantity);
    let currency = std::env::var("CURRENCY").unwrap_or("EUR".into());
    serde_json::to_string(&Receipt { item: order.item, total: amount, currency })
}

fn main() {
    let port = std::env::args().skip_while(|arg| arg != "--port").nth(1);
    let address = format!("127.0.0.1:{}", port.unwrap_or("8000".into()));
    for mut request in Server::http(address).unwrap().incoming_requests() {
        let response = match create_order(&mut request) {
            Ok(body) => Response::from_string(body),
            Err(error) => Response::from_string(error.to_string()).with_status_code(400),
        };
        request.respond(response).unwrap();
    }
}
