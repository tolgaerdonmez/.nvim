export class Cart {
  constructor() {
    this.items = [];
  }

  add(item) {
    this.items.push(item);
  }
}

export function computeTotal(cart) {
  return cart.items.reduce((sum, item) => sum + item.price, 0);
}
