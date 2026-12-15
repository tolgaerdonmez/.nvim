from dataclasses import dataclass, field


@dataclass
class Warehouse:
    items: dict[str, int] = field(default_factory=dict)

    def restock(self, name: str, amount: int) -> None:
        self.items[name] = self.items.get(name, 0) + amount


def count_items(warehouse: Warehouse) -> int:
    return sum(warehouse.items.values())
