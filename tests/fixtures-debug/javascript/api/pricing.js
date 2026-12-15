function total(quantity) {
  const price = Number(process.env.PRICE ?? 10);
  return quantity * price;
}

module.exports = { total };
