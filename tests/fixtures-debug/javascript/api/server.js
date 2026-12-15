const http = require("node:http");
const { total } = require("./pricing");

async function createOrder(request, response) {
  const chunks = await request.toArray();
  const order = JSON.parse(Buffer.concat(chunks).toString());
  const amount = total(order.quantity);
  const currency = process.env.CURRENCY ?? "EUR";
  response.end(JSON.stringify({ item: order.item, total: amount, currency }));
}

const port = Number(process.argv[3] ?? 8000);
http.createServer(createOrder).listen(port, "127.0.0.1");
