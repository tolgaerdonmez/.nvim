-- Customers ranked by what they spent.
SELECT c.email, SUM(o.total) AS spent
FROM customers AS c
JOIN orders AS o ON o.customer_id = c.id
WHERE o.total > 10
GROUP BY c.email
ORDER BY spent DESC;
