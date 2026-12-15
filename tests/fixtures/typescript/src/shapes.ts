export interface Shape {
  readonly name: string;
  area(): number;
}

export class Circle implements Shape {
  readonly name = "circle";

  constructor(private readonly radius: number) {}

  area(): number {
    return Math.PI * this.radius ** 2;
  }
}

export class Square implements Shape {
  readonly name = "square";

  constructor(private readonly side: number) {}

  area(): number {
    return this.side * this.side;
  }
}

export function describeShape(shape: Shape): string {
  return `${shape.name} with area ${shape.area().toFixed(2)}`;
}
