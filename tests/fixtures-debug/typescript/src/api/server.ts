import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { total } from "./pricing.js";

interface Order {
  item: string;
  quantity: number;
}

async function createOrder(request: IncomingMessage, response: ServerResponse): Promise<void> {
  const chunks: Buffer[] = await request.toArray();
  const order: Order = JSON.parse(Buffer.concat(chunks).toString());
  const amount = total(order.quantity);
  const currency = process.env.CURRENCY ?? "EUR";
  response.end(JSON.stringify({ item: order.item, total: amount, currency }));
}

const port = Number(process.argv[3] ?? 8000);
createServer(createOrder).listen(port, "127.0.0.1");
