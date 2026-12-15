import { ShapeRegistry } from "./registry";
import { Circle, describeShape, Square } from "./shapes";

const registry = new ShapeRegistry();
registry.register(new Circle(2));
registry.register(new Square(3));

console.log(registry.report().join("\n"));
console.log(describeShape(new Circle(1)));
