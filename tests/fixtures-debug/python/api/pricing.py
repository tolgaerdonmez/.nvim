import os


def total(quantity):
    price = int(os.getenv("PRICE", "10"))
    return quantity * price
