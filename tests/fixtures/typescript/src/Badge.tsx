import type { Shape } from "./shapes";

interface BadgeProps {
  shape: Shape;
}

export function Badge({ shape }: BadgeProps) {
  return <span className="badge">{shape.name}</span>;
}
