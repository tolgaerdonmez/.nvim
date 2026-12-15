package main

import (
	"encoding/json"
	"flag"
	"log"
	"net/http"
	"os"

	"example.com/shop/pricing"
)

type order struct {
	Item     string `json:"item"`
	Quantity int    `json:"quantity"`
}

type receipt struct {
	Item     string `json:"item"`
	Total    int    `json:"total"`
	Currency string `json:"currency"`
}

func createOrder(w http.ResponseWriter, r *http.Request) {
	var body order
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	amount := pricing.Total(body.Quantity)
	currency := os.Getenv("CURRENCY")
	if currency == "" {
		currency = "EUR"
	}
	json.NewEncoder(w).Encode(receipt{body.Item, amount, currency})
}

func main() {
	port := flag.String("port", "8000", "port to listen on")
	flag.Parse()
	http.HandleFunc("/orders", createOrder)
	log.Fatal(http.ListenAndServe("127.0.0.1:"+*port, nil))
}
