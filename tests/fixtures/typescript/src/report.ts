const sql = String.raw;

export const topCustomers = sql`
  SELECT email FROM customers WHERE total > 10
`;
