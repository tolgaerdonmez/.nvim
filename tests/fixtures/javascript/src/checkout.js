import { computeTotal } from "./cart.js";

export function checkout(cart) {
  const total = computeTotal(cart);
  return { total, paid: total === 0 };
}
