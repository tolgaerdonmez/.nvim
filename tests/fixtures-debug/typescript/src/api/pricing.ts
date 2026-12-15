export function total(quantity: number): number {
  const price = Number(process.env.PRICE ?? 10);
  return quantity * price;
}
