from inventory.stock import Warehouse, count_items


def build_report(warehouse: Warehouse) -> str:
    total = count_items(warehouse)
    return f"{total} items in stock"
