import os

from fastapi import FastAPI
from pydantic import BaseModel

from api.pricing import total

app = FastAPI()


class Order(BaseModel):
    item: str
    quantity: int


@app.post("/orders")
def create_order(order: Order):
    amount = total(order.quantity)
    return {"item": order.item, "total": amount, "currency": os.getenv("CURRENCY", "EUR")}
