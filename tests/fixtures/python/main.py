from inventory.report import build_report
from inventory.stock import Warehouse, count_items

warehouse = Warehouse()
warehouse.restock("pencil", 12)

print(build_report(warehouse))
print(count_items(warehouse))
