import { Cart, computeTotal } from "./cart.js";
import { checkout } from "./checkout.js";

const cart = new Cart();
cart.add({ name: "pencil", price: 3 });

console.log(computeTotal(cart), checkout(cart));
