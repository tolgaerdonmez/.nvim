package pricing

import (
	"os"
	"strconv"
)

func Total(quantity int) int {
	price, err := strconv.Atoi(os.Getenv("PRICE"))
	if err != nil {
		price = 10
	}
	return quantity * price
}
