import { describeShape, type Shape } from "./shapes";

export class ShapeRegistry {
  private readonly shapes: Shape[] = [];

  register(shape: Shape): void {
    this.shapes.push(shape);
  }

  report(): string[] {
    return this.shapes.map((shape) => describeShape(shape));
  }
}
